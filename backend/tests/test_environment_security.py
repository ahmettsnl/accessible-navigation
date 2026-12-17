"""Unit and app-wiring tests; no database requests or credentials required."""
import secrets
import unittest

from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.core.environment_security import (
    configure_cors,
    parse_cors_origins,
    validate_jwt_settings,
)


class EnvironmentSecurityTests(unittest.TestCase):
    def test_01_parse_explicit_origins(self):
        self.assertEqual(
            parse_cors_origins(
                "http://localhost:8080, https://example.com, http://localhost:8080",
                "development",
            ),
            ["http://localhost:8080", "https://example.com"],
        )

    def test_02_invalid_origins_rejected(self):
        for origin in ("", "*", "null", "ftp://example.com", "https://*.example.com",
                       "https://example.com/path", "https://user@example.com",
                       "https://example.com?x=1", "https://example.com:99999"):
            with self.subTest(origin=origin), self.assertRaises(ValueError):
                parse_cors_origins(origin, "development")

    def test_03_production_https_only(self):
        self.assertEqual(parse_cors_origins("https://example.com", "production"),
                         ["https://example.com"])
        with self.assertRaises(ValueError):
            parse_cors_origins("http://example.com", "production")
        with self.assertRaises(ValueError):
            parse_cors_origins("https://example.com", "typo")

    def test_04_valid_jwt_configuration(self):
        validate_jwt_settings(secrets.token_hex(32), "HS256")

    def test_05_invalid_jwt_configuration(self):
        for secret, algorithm in (("short", "HS256"), ("a" * 64, "HS256"),
                                  ("change_me_" * 8, "HS256"),
                                  (secrets.token_hex(32), "none")):
            with self.subTest(algorithm=algorithm), self.assertRaises(ValueError):
                validate_jwt_settings(secret, algorithm)


class CorsHTTPTests(unittest.TestCase):
    def setUp(self):
        app = FastAPI()
        configure_cors(app, "http://localhost:8080", "development")

        @app.get("/")
        def root():
            return {"ok": True}

        self.client = TestClient(app)
        self.addCleanup(self.client.close)

    def preflight(self, origin, headers="authorization,content-type", method="POST"):
        return self.client.options("/", headers={
            "Origin": origin,
            "Access-Control-Request-Method": method,
            "Access-Control-Request-Headers": headers,
        })

    def test_06_allowed_origin_and_bearer_preflight(self):
        response = self.preflight("http://localhost:8080")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers.get("access-control-allow-origin"),
                         "http://localhost:8080")
        self.assertIn("authorization", response.headers["access-control-allow-headers"].lower())
        self.assertNotIn("access-control-allow-credentials", response.headers)

    def test_07_denied_origin_and_headers(self):
        response = self.preflight("https://untrusted.invalid")
        self.assertEqual(response.status_code, 400)
        self.assertNotIn("access-control-allow-origin", response.headers)
        self.assertEqual(self.preflight("http://localhost:8080", "x-unapproved").status_code, 400)
        self.assertEqual(self.preflight("http://localhost:8080", method="TRACE").status_code, 400)

    def test_08_direct_and_browser_requests(self):
        self.assertEqual(self.client.get("/").status_code, 200)
        allowed = self.client.get("/", headers={"Origin": "http://localhost:8080"})
        self.assertEqual(allowed.headers.get("access-control-allow-origin"), "http://localhost:8080")
        denied = self.client.get("/", headers={"Origin": "https://untrusted.invalid"})
        self.assertNotIn("access-control-allow-origin", denied.headers)

    def test_09_backend_cors_and_jwt_wiring(self):
        from app.main import app
        from app.core.config import settings

        origins = parse_cors_origins(settings.cors_allowed_origins, settings.app_environment)
        validate_jwt_settings(settings.jwt_secret_key, settings.jwt_algorithm)
        untrusted = "https://cors-test-denied.invalid"
        while untrusted in origins:
            untrusted = untrusted.replace("denied", "not-denied", 1)
        client = TestClient(app)
        self.addCleanup(client.close)
        for origin in origins + [untrusted]:
            with self.subTest(origin=origin):
                response = client.options("/auth/login", headers={
                    "Origin": origin,
                    "Access-Control-Request-Method": "POST",
                    "Access-Control-Request-Headers": "authorization,content-type",
                })
                if origin in origins:
                    self.assertEqual(response.status_code, 200)
                    self.assertEqual(response.headers.get("access-control-allow-origin"), origin)
                    self.assertNotIn("access-control-allow-credentials", response.headers)
                else:
                    self.assertEqual(response.status_code, 400)
                    self.assertNotIn("access-control-allow-origin", response.headers)


if __name__ == "__main__":
    unittest.main()
