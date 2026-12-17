"""Fast deterministic rate-limit tests; no live server or credentials needed."""

import unittest
from concurrent.futures import ThreadPoolExecutor
from unittest.mock import patch

from fastapi import Depends, FastAPI
from fastapi.routing import APIRoute
from fastapi.testclient import TestClient

from app.core import rate_limit as rl


class FakeClock:
    def __init__(self):
        self.now = 0.0

    def __call__(self):
        return self.now

    def advance(self, seconds):
        self.now += seconds


class RateLimiterTests(unittest.TestCase):
    def setUp(self):
        self.clock = FakeClock()
        self.limiter = rl.SlidingWindowLimiter(clock=self.clock)

    def test_01_limit_and_retry_after(self):
        for _ in range(3):
            self.assertIsNone(self.limiter.check("login", "a", 3))
        self.assertEqual(self.limiter.check("login", "a", 3), 60)
        self.clock.advance(15.2)
        self.assertEqual(self.limiter.check("login", "a", 3), 45)

    def test_02_window_expiration(self):
        self.assertIsNone(self.limiter.check("login", "a", 1))
        self.clock.advance(59)
        self.assertEqual(self.limiter.check("login", "a", 1), 1)
        self.clock.advance(1)
        self.assertIsNone(self.limiter.check("login", "a", 1))

    def test_03_independent_clients(self):
        self.assertIsNone(self.limiter.check("login", "a", 1))
        self.assertIsNotNone(self.limiter.check("login", "a", 1))
        self.assertIsNone(self.limiter.check("login", "b", 1))

    def test_04_independent_scopes(self):
        self.assertIsNone(self.limiter.check("login", "a", 1))
        self.assertIsNotNone(self.limiter.check("login", "a", 1))
        self.assertIsNone(self.limiter.check("route", "a", 1))

    def test_05_sliding_window(self):
        self.assertIsNone(self.limiter.check("login", "a", 2))
        self.clock.advance(30)
        self.assertIsNone(self.limiter.check("login", "a", 2))
        self.clock.advance(30)
        self.assertIsNone(self.limiter.check("login", "a", 2))
        self.assertEqual(self.limiter.check("login", "a", 2), 30)

    def test_06_capacity_and_expired_cleanup(self):
        limiter = rl.SlidingWindowLimiter(max_keys=2, clock=self.clock)
        self.assertIsNone(limiter.check("login", "a", 1))
        self.assertIsNone(limiter.check("login", "b", 1))
        self.assertIsNotNone(limiter.check("login", "c", 1))
        self.assertIsNotNone(limiter.check("login", "a", 1))
        self.clock.advance(60)
        self.assertIsNone(limiter.check("login", "c", 1))

    def test_07_concurrent_requests(self):
        with ThreadPoolExecutor(max_workers=8) as executor:
            results = list(executor.map(
                lambda _: self.limiter.check("route", "a", 5), range(30)
            ))
        self.assertEqual(results.count(None), 5)


class RateLimitHTTPTests(unittest.TestCase):
    def test_08_http_429_and_recovery(self):
        clock = FakeClock()
        limiter = rl.SlidingWindowLimiter(clock=clock)
        app = FastAPI()
        dependency = rl.rate_limit("demo", 2)

        @app.get("/demo", dependencies=[Depends(dependency)])
        def demo():
            return {"ok": True}

        with patch.object(rl, "limiter", limiter), TestClient(app) as client:
            self.assertEqual(client.get("/demo").status_code, 200)
            self.assertEqual(client.get("/demo").status_code, 200)
            response = client.get("/demo")
            self.assertEqual(response.status_code, 429)
            self.assertEqual(response.headers["Retry-After"], "60")
            clock.advance(60)
            self.assertEqual(client.get("/demo").status_code, 200)

    def test_09_backend_route_wiring(self):
        # FastAPI >= 0.137 uses a route tree, not a flat app.routes list.
        # Check effective registered POST paths through OpenAPI and inspect
        # the concrete routes on their original routers.
        from app.main import app
        from app.api.auth import router as auth_router
        from app.api.reports import router as reports_router
        from app.api.routes import router as routes_router
        from app.api.navigation import router as navigation_router

        expected = {
            "/auth/login": (auth_router, rl.limit_login),
            "/auth/register": (auth_router, rl.limit_register),
            "/reports": (reports_router, rl.limit_report),
            "/routes/calculate": (routes_router, rl.limit_route),
            "/navigation/calculate-route": (navigation_router, rl.limit_route),
            "/navigation/nearest-node": (navigation_router, rl.limit_nearest_node),
        }
        registered_paths = {
            path.rstrip("/"): operations
            for path, operations in app.openapi()["paths"].items()
        }
        for path, (router, dependency) in expected.items():
            with self.subTest(path=path):
                self.assertIn("post", registered_paths.get(path, {}),
                              f"POST {path} is not registered in the app")
                matches = [
                    route for route in router.routes
                    if isinstance(route, APIRoute)
                    and route.path.rstrip("/") == path
                    and "POST" in route.methods
                ]
                self.assertEqual(len(matches), 1,
                                 f"Expected one POST {path} in its router")
                self.assertIn(
                    dependency,
                    [dep.call for dep in matches[0].dependant.dependencies],
                    f"Add Depends({dependency.__name__}) for {path}",
                )


if __name__ == "__main__":
    unittest.main(verbosity=2)
