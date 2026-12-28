"""FIU 43. Exercise the FastAPI routers against an isolated SQLite graph.

Every test starts with a direct path (40 m) and two legs of 35 m each.
These invented measurements do not describe FIU. No external API or GPS.
"""
import os
from datetime import datetime, timedelta, timezone
from unittest import TestCase
from unittest.mock import patch

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

with patch.dict(os.environ, {
    "POSTGRES_PASSWORD": "local-unit-test",
    "JWT_SECRET_KEY": "temporary-key-only-for-isolated-local-test-fixtures-43",
}):
    from app.api import admin, auth, reports, routes
    from app.core import rate_limit
    from app.core.security import create_access_token
    from app.db.base import Base
    from app.db.session import get_db
    from app.models import Area, Edge, Node, Report, User

PROFILES = ("standard", "wheelchair", "crutches", "limited_mobility")
DIRECT = [1, 2]
DETOUR = [1, 3, 2]


class System43(TestCase):
    def setUp(self):
        self.engine = create_engine("sqlite://", poolclass=StaticPool,
                                    connect_args={"check_same_thread": False})
        self.addCleanup(self.engine.dispose)
        Base.metadata.create_all(self.engine)
        with Session(self.engine) as db:
            db.add(Area(id=1, name="Fictional campus", area_type="campus", is_active=True))
            for idx, role in enumerate(("user", "admin"), 1):
                db.add(User(id=idx, full_name=f"Fixture {idx}", role=role,
                            email=f"fixture{idx}@example.org", password_hash="unused",
                            is_active=True, mobility_profile="standard"))
            for idx, (lat, lon) in enumerate(((0, 0), (0, .00036), (.00026, .00018)), 1):
                db.add(Node(id=idx, name=f"Sample {idx}", area_id=1, node_type="outdoor",
                            latitude=lat, longitude=lon, is_active=True))
            for idx, start, end, length in [(1, 1, 2, 40), (2, 1, 3, 35), (3, 3, 2, 35)]:
                db.add(Edge(id=idx, start_node_id=start, end_node_id=end, distance=length,
                            edge_type="walkway", width=1.5, slope=0, surface_type="asphalt",
                            wheelchair_accessible=True, is_bidirectional=True, is_active=True))
            db.commit()

        def local_database():
            with Session(self.engine) as session:
                yield session

        # Keep the actual rate limit dependency, with a new bucket per test.
        limiter = patch.object(rate_limit, "limiter", rate_limit.SlidingWindowLimiter())
        limiter.start()
        self.addCleanup(limiter.stop)
        app = FastAPI()
        for module in (auth, reports, routes, admin):
            app.include_router(module.router)
        app.dependency_overrides[get_db] = local_database
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        self.user = self.bearer(create_access_token(1))
        self.admin = self.bearer(create_access_token(2))

    @staticmethod
    def bearer(token):
        return {"Authorization": "Bearer " + token}

    def request(self, method, path, expected=200, **kwargs):
        response = self.client.request(method, path, **kwargs)
        self.assertEqual(response.status_code, expected, f"{method} {path}: {response.status_code}")
        return response.json()

    def route(self, profile, path, *, reverse=False):
        payload = dict(profile=profile, start_node_id=2 if reverse else 1,
                       end_node_id=1 if reverse else 2)
        result = self.request("POST", "/routes/calculate", 404 if path is None else 200, json=payload)
        if path is None:
            self.assertEqual(result["detail"], "No suitable route found")
            return
        self.assertEqual(result["profile"], profile)
        self.assertEqual(result["node_ids"], path[::-1] if reverse else path)
        self.assertEqual(result["total_distance"], 40 if path == DIRECT else 70)
        return result

    def submit(self, *, edge=1, author=None):
        result = self.request("POST", "/reports", 201, headers=author or self.user, json={
            "area_id": 1, "edge_id": edge, "report_type": "temporary_obstacle",
            "description": "Private fixture description",
        })
        self.assertEqual(result["status"], "pending")
        return result["id"]

    def review(self, rid, status="approved", expected=200, **options):
        return self.request("PATCH", f"/admin/reports/{rid}", expected, headers=self.admin,
                            json={"status": status, "review_note": "Private fixture note", **options})

    def public(self):
        return self.request("GET", "/reports/public?area_id=1")

    def dashboard(self):
        return self.request("GET", "/admin/dashboard?area_id=1", headers=self.admin)

    def test_registration_login_and_private_saved_profile(self):
        login = {"username": "student43@example.org", "password": "Local-Fixture-Only-43!"}
        self.request("POST", "/auth/register", 201, json={
            "full_name": "Fixture Student", "email": login["username"],
            "password": login["password"], "mobility_profile": "wheelchair",
        })
        owner = self.bearer(self.request("POST", "/auth/login", data=login)["access_token"])
        self.assertEqual(self.request("GET", "/auth/me", headers=owner)["mobility_profile"], "wheelchair")
        details = dict(phone="05000000000", address="Fictional gate", disability_type="",
                       emergency_name="Sample Contact", emergency_phone="05000000001",
                       favorite_area_id=1, favorite_node_id=2)
        url = "/auth/me/navigation"
        self.request("PATCH", url, headers=owner, json=details)
        second = self.bearer(self.request("POST", "/auth/login", data=login)["access_token"])
        self.assertEqual(self.request("GET", url, headers=second)["profile"], details)
        self.assertEqual(self.request("GET", url+"?summary=true", headers=second)["profile"],
                         {"favorite_area_id": 1, "favorite_node_id": 2})
        self.assertIsNone(self.request("GET", url, headers=self.user)["profile"])
        self.request("PATCH", url, headers=owner, json={"clear": True})
        self.assertIsNone(self.request("GET", url, headers=second)["profile"])

    def test_pending_approval_public_visibility_and_resolution(self):
        rid = self.submit()
        self.assertEqual(self.dashboard()["pending"], 1)
        self.assertEqual(self.public(), [])
        for profile in PROFILES:
            self.route(profile, DIRECT)
        impact = {"impact_type": "profile_block", "affected_profiles": ["wheelchair"]}
        self.review(rid, routing_impact=impact)
        self.assertEqual(self.dashboard()["approved"], 1)
        public = self.public()
        self.assertEqual([item["id"] for item in public], [rid])
        self.assertTrue({"user_id", "description", "review_note", "reviewed_by"}.isdisjoint(public[0]))
        self.assertEqual(public[0]["routing_impact"]["affected_profiles"], ["wheelchair"])
        for profile in PROFILES:
            expected = DETOUR if profile == "wheelchair" else DIRECT
            self.route(profile, expected)
            self.route(profile, expected, reverse=True)
        self.review(rid, "resolved")
        self.assertEqual(self.public(), [])
        self.assertEqual(self.dashboard()["resolved"], 1)
        self.route("wheelchair", DIRECT)

    def test_tripled_cost_preserves_distance_and_warns_on_shortest(self):
        rid = self.submit()
        self.review(rid, routing_impact={"impact_type": "cost_penalty",
                    "affected_profiles": ["wheelchair"], "cost_multiplier": 3})
        self.assertEqual(self.route("wheelchair", DETOUR)["total_cost"], 70)
        self.assertEqual(self.route("standard", DIRECT)["total_cost"], 40)
        options = self.request("POST", "/routes/alternatives",
                               json=dict(start_node_id=1, end_node_id=2, profile="wheelchair"))
        self.assertEqual(options[0]["kind"], "recommended")
        self.assertEqual(options[0]["route"]["node_ids"], DETOUR)
        self.assertEqual(options[0]["route"]["warnings"], [])
        shortest = next(item["route"] for item in options if item["kind"] == "shortest")
        self.assertEqual(shortest["node_ids"], DIRECT)
        self.assertEqual((shortest["total_distance"], shortest["total_cost"]), (40, 120))
        self.assertEqual([w["report_id"] for w in shortest["warnings"]], [rid])

    def test_small_penalty_keeps_the_route_and_warns_only_affected_users(self):
        self.review(self.submit(), routing_impact={"impact_type": "cost_penalty",
                    "affected_profiles": ["crutches"], "cost_multiplier": 1.5})
        result = self.route("crutches", DIRECT)
        self.assertEqual(result["total_cost"], 60)
        self.assertEqual(result["warnings"][0]["cost_multiplier"], 1.5)
        self.assertEqual(self.route("wheelchair", DIRECT)["warnings"], [])

    def test_rejection_preserves_direct_route_and_cannot_be_approved(self):
        rid = self.submit()
        self.review(rid, "rejected")
        self.review(rid, expected=409)
        self.assertEqual(self.dashboard()["rejected"], 1)
        self.assertEqual(self.public(), [])
        self.route("wheelchair", DIRECT)

    def test_expiry_restores_route_without_deleting_history(self):
        rid = self.submit()
        self.review(rid)
        self.route("standard", DETOUR)
        with Session(self.engine) as db:
            db.get(Report, rid).expires_at = datetime.now(timezone.utc) - timedelta(minutes=1)
            db.commit()
        self.assertEqual(self.public(), [])
        self.assertEqual(self.dashboard()["expired_approved"], 1)
        self.route("standard", DIRECT)

    def test_full_closure_no_path_and_reopening(self):
        self.review(self.submit())
        for profile in PROFILES:
            self.route(profile, DETOUR)
        second = self.submit(edge=2)
        self.review(second)
        self.route("wheelchair", None)
        self.route("standard", None)
        self.review(second, "resolved")
        self.route("wheelchair", DETOUR)

    def test_unknown_width_and_slope_do_not_imply_access(self):
        with Session(self.engine) as db:
            for edge in db.query(Edge):
                edge.width = edge.slope = edge.wheelchair_accessible = None
            db.commit()
        self.route("standard", DIRECT)
        for profile in PROFILES[1:]:
            self.route(profile, None)

    def test_guest_user_and_self_review_boundaries(self):
        self.request("GET", "/reports/me", 401)
        payload = {"status": "approved"}
        rid = self.submit()
        self.request("PATCH", f"/admin/reports/{rid}", 403, headers=self.user, json=payload)
        own = self.submit(author=self.admin)
        self.review(own, expected=403)
        self.assertEqual(self.dashboard()["pending"], 2)
        self.assertEqual(self.public(), [])
        self.route("standard", DIRECT)
