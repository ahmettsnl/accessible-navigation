"""Run from backend with python -m unittest discover -s tests -p test_navigation36.py -v."""
from types import SimpleNamespace
import unittest
from fastapi import APIRouter, FastAPI, Header, HTTPException
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool
from app.navigation_profile import register_navigation_profile


class NavigationProfiles(unittest.TestCase):
    def setUp(self):
        engine = create_engine("sqlite://", poolclass=StaticPool,
                               connect_args={"check_same_thread": False})
        self.addCleanup(engine.dispose)
        with engine.begin() as db:
            db.execute(text("CREATE TABLE navigation_nodes (id INTEGER, area_id INTEGER, is_active BOOLEAN, floor_id INTEGER)"))
            db.execute(text("INSERT INTO navigation_nodes VALUES (8,1,1,NULL),(9,1,0,NULL),(10,1,1,2)"))
            db.execute(text("CREATE TABLE navigation_profiles (user_id INTEGER PRIMARY KEY, phone TEXT, "
                            "address TEXT, disability_type TEXT, emergency_name TEXT, emergency_phone TEXT, "
                            "favorite_node_id INTEGER, favorite_area_id INTEGER)"))

        def database():
            with Session(engine) as db:
                yield db

        def account(authorization: str = Header(default="")):
            if authorization not in ("Bearer a", "Bearer b"):
                raise HTTPException(401)
            return SimpleNamespace(id=1 if authorization == "Bearer a" else 2)

        app = FastAPI()
        router = APIRouter()
        register_navigation_profile(router, account, database)
        app.include_router(router)
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        self.url = "/me/navigation"
        self.a = {"Authorization": "Bearer a"}
        self.b = {"Authorization": "Bearer b"}
        self.details = dict(phone="+90 555 000 0000", address="Demo street 5",
                            disability_type="Prefer not to say", emergency_name="Test contact",
                            emergency_phone="0123456789", favorite_node_id=8, favorite_area_id=1)

    def test_guest_and_ownership(self):
        self.assertEqual(self.client.get(self.url).status_code, 401)
        self.assertEqual(self.client.patch(self.url, json=self.details).status_code, 401)
        self.assertEqual(self.client.patch(self.url, headers=self.a, json=self.details).status_code, 200)
        self.assertIsNone(self.client.get(self.url, headers=self.b).json()["profile"])
        r = self.client.get(self.url, headers=self.a)
        self.assertIn("no-store", r.headers["cache-control"])
        self.assertEqual(r.json()["profile"], self.details)

    def test_replace_and_clear(self):
        for name in ("First", "Second"):
            self.details.update(emergency_name=name)
            self.assertEqual(self.client.patch(self.url, headers=self.a, json=self.details).status_code, 200)
        self.assertEqual(self.client.get(self.url, headers=self.a).json()["profile"], self.details)
        self.client.patch(self.url, headers=self.a, json={"clear": True})
        self.assertIsNone(self.client.get(self.url, headers=self.a).json()["profile"])

    def test_invalid_or_unavailable(self):
        for invalid in (dict(user_id=2), dict(phone="letters"), dict(address="  "),
                        dict(favorite_node_id=True), dict(favorite_area_id=2),
                        dict(favorite_node_id=9), dict(favorite_node_id=10), dict(favorite_node_id=99)):
            resp = self.client.patch(self.url, headers=self.a, json={**self.details, **invalid})
            self.assertEqual(resp.status_code, 422)
            self.assertNotIn(self.details["phone"], resp.text)
        self.assertIsNone(self.client.get(self.url, headers=self.a).json()["profile"])

    def test_blank_disability_and_pin(self):
        data = dict(self.details, disability_type="", address="FIU [pin: 35.329921, 33.361406]")
        self.assertEqual(self.client.patch(self.url, headers=self.a, json=data).status_code, 200)
        self.assertEqual(self.client.get(self.url, headers=self.a).json()["profile"], data)
        for value in (True, None, "a" * 81):
            response = self.client.patch(self.url, headers=self.a, json=dict(data,disability_type=value))
            self.assertEqual(response.status_code, 422)

    def test_picker_summary_excludes_contact_data(self):
        url = self.url + "?summary=true"
        self.assertEqual(self.client.get(url).status_code, 401)
        self.assertEqual(self.client.patch(self.url, headers=self.a, json=self.details).status_code, 200)
        self.assertIsNone(self.client.get(url, headers=self.b).json()["profile"])
        response = self.client.get(url, headers=self.a)
        self.assertEqual(response.json()["profile"], {"favorite_node_id":8,"favorite_area_id":1})
        self.assertIn("no-store", response.headers["cache-control"])
