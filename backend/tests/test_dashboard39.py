"""Offline admin tests. No real database, credentials or external requests."""
from datetime import datetime, timedelta, timezone
from unittest import TestCase
from unittest.mock import patch
import os

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

with patch.dict(os.environ, {
    "POSTGRES_PASSWORD": "unit-tests-only",
    "JWT_SECRET_KEY": "temporary-key-only-for-isolated-local-test-fixtures-39",
}):
    from app.api.admin import router
    from app.core.security import create_access_token
    from app.db.session import get_db
    from app.db.base import Base
    from app.models import Area, Report, User


class DashboardTests(TestCase):
    url = "/admin/dashboard?area_id=1"
    directory = "/admin/dashboard/accounts"

    def setUp(self):
        self.engine = create_engine("sqlite://", poolclass=StaticPool,
                                    connect_args={"check_same_thread": False})
        self.addCleanup(self.engine.dispose)
        Base.metadata.create_all(self.engine)
        self.now = datetime.now(timezone.utc)
        with Session(self.engine) as db:
            for uid in range(1, 5):
                db.add(User(id=uid, full_name=f"Person {uid}", email=f"test{uid}@example.org",
                            password_hash="private-hash", role="admin" if uid in (1, 3) else "user",
                            is_active=uid != 3, mobility_profile="wheelchair",
                            created_at=self.now - timedelta(days=uid * 2)))
            for i in range(1, 4):
                db.add(Area(id=i, name=f"Campus {i}", area_type="campus", is_active=i != 3))
            db.commit()

        def local_database():
            with Session(self.engine) as db:
                yield db

        app = FastAPI()
        app.include_router(router)
        app.dependency_overrides[get_db] = local_database
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        self.admin = self.headers(1)

    def headers(self, user):
        return {"Authorization": "Bearer " + create_access_token(user)}

    def reports(self, values):
        with Session(self.engine) as db:
            for area, status, days, expires in values:
                db.add(Report(user_id=2, area_id=area, report_type="blocked_road",
                              status=status, latitude=35.0, longitude=33.0, description="PRIVATE",
                              created_at=self.now - timedelta(days=days),
                              expires_at=None if expires is None else self.now + timedelta(days=expires)))
            db.commit()

    def test_both_routes_require_an_enabled_admin(self):
        for path in (self.url, self.directory):
            self.assertEqual(self.client.get(path).status_code, 401)
            for uid in (2, 3):
                self.assertEqual(self.client.get(path, headers=self.headers(uid)).status_code, 403)

    def test_empty_reports_and_system_accounts(self):
        result = self.client.get(self.url, headers=self.admin)
        self.assertEqual(result.status_code, 200, result.text)
        d = result.json()
        self.assertEqual((d["accounts"], d["enabled"], d["admins"], d["new_accounts"]), (4, 3, 2, 3))
        self.assertEqual((d["reports"], d["new_reports"], d["pending"]), (0, 0, 0))
        self.assertIn("no-store", result.headers["cache-control"])
        self.assertNotIn("Person", result.text)

    def test_totals_ignore_list_limit_and_other_areas(self):
        self.reports([(1, "pending", 1, None)] * 105 + [
            (1, "approved", 9, -1), (1, "approved", 2, None), (1, "approved", 1, 2),
            (1, "resolved", 10, None), (1, "rejected", 4, None), (2, "pending", 2, None)])
        r = self.client.get(self.url, headers=self.admin)
        d = r.json()
        self.assertEqual([d[k] for k in ("reports", "pending", "approved", "rejected", "resolved",
                                         "expired_approved", "new_reports")], [110, 105, 3, 1, 1, 1, 108])
        self.assertNotIn("PRIVATE", r.text)

    def test_disabled_unknown_and_invalid_area(self):
        for area, code in [(0, 422), (3, 404), (99, 404)]:
            r = self.client.get(f"/admin/dashboard?area_id={area}", headers=self.admin)
            self.assertEqual(r.status_code, code)

    def test_directory_paging_and_field_allowlist(self):
        r = self.client.get(self.directory + "?limit=2", headers=self.admin)
        self.assertIn("no-store", r.headers["cache-control"])
        d = r.json()
        self.assertEqual([u["id"] for u in d["items"]], [4, 3])
        self.assertEqual(d["next_before"], 3)
        self.assertEqual(set(d["items"][0]), {"id", "full_name", "role", "is_active"})
        b = self.client.get(self.directory + "?limit=2&before=3", headers=self.admin).json()
        self.assertEqual([u["id"] for u in b["items"]], [2, 1])
        self.assertIsNone(b["next_before"])

    def test_filters_and_request_limits(self):
        for state, ids in [("enabled", [4, 2, 1]), ("admin", [3, 1]), ("disabled", [3])]:
            d = self.client.get(self.directory + "?state=" + state, headers=self.admin).json()
            self.assertEqual([u["id"] for u in d["items"]], ids)
        for query in ("?state=bad", "?limit=51", "?before=-1"):
            self.assertEqual(self.client.get(self.directory + query, headers=self.admin).status_code, 422)
