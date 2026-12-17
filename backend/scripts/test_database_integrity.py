"""Local PostgreSQL integration tests. Run from backend:
    python -m scripts.test_database_integrity
All fixture writes are rolled back; PostgreSQL sequences may advance.
Never run against production. No passwords or tokens are required.
"""
import unittest
from uuid import uuid4

from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.core.config import settings
from app.db.session import engine, SessionLocal
from app.models.area import Area
from app.models.building import Building
from app.models.floor import Floor
from app.models.node import Node
from app.models.edge import Edge
from app.models.user import User
from app.models.report import Report


class DatabaseIntegrityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        environment = str(getattr(settings, "app_environment", "development")).lower()
        if environment not in {"development", "test", "testing", "local"}:
            raise RuntimeError("Refusing database tests outside a local development/test environment.")
        if engine.dialect.name != "postgresql" or engine.url.host not in {
            "localhost", "127.0.0.1", "::1"
        }:
            raise RuntimeError("These tests require a local PostgreSQL database.")
        with engine.connect() as conn:
            conn.execute(text("SELECT PostGIS_Version()"))

    def setUp(self):
        self.db = SessionLocal()
        self.addCleanup(self.db.close)
        self.addCleanup(self.db.rollback)
        tag = uuid4().hex
        osm_base = 10**15 + uuid4().int % 10**15
        self.area = self.add(Area(name=f"Integrity test {tag}", area_type="campus", is_active=True))
        self.building = self.add(Building(area_id=self.area.id, name="Test building", is_active=True))
        self.floor1 = self.add(Floor(building_id=self.building.id, name="Ground floor", level=0, is_active=True))
        self.floor2 = self.add(Floor(building_id=self.building.id, name="First floor", level=1, is_active=True))
        self.nodes = []
        for i in range(3):
            self.nodes.append(self.add(Node(
                area_id=self.area.id, floor_id=None, name=f"Integrity node {i}",
                node_type="outdoor", latitude=35.32 + i * 0.0002,
                longitude=33.30, is_active=True, source="osm", osm_node_id=osm_base+i,
            )))
        self.edges = []
        for i in range(2):
            self.edges.append(self.add(Edge(
                start_node_id=self.nodes[i].id, end_node_id=self.nodes[i+1].id,
                distance=22.19, edge_type="walkway", slope=0, width=1.5,
                surface_type="concrete", wheelchair_accessible=True,
                is_bidirectional=True, is_active=True, source="osm",
                osm_way_id=osm_base, osm_segment_index=i,
            )))
        self.users = []
        for i in range(2):
            self.users.append(self.add(User(
                full_name=f"Integrity test user {i}", email=f"integrity-{tag}-{i}@example.com",
                password_hash="not-a-login-capable-test-placeholder", role="user",
                mobility_profile="standard", is_active=True,
            )))
        self.report = self.add(Report(
            user_id=self.users[0].id, area_id=self.area.id, edge_id=self.edges[0].id,
            report_type="road_construction", description="Synthetic database integrity test.",
            latitude=None, longitude=None, status="pending",
        ))

    def add(self, obj):
        self.db.add(obj)
        self.db.flush()
        return obj

    def reject(self, sql, params, expected_state):
        """Use a savepoint so a rejected statement does not poison the outer transaction."""
        with self.assertRaises(IntegrityError) as caught:
            with self.db.begin_nested():
                self.db.execute(text(sql), params)
        original = caught.exception.orig
        state = getattr(original, "sqlstate", None) or getattr(original, "pgcode", None)
        self.assertEqual(state, expected_state, f"Unexpected PostgreSQL error: {state}")

    def test_01_valid_fixture_and_postgis(self):
        self.assertTrue(self.db.scalar(text("SELECT PostGIS_Version()")))
        self.assertEqual(self.db.scalar(text("SELECT count(*) FROM navigation_edges WHERE id IN (:a, :b)"),
                                        {"a": self.edges[0].id, "b": self.edges[1].id}), 2)
        self.assertEqual(self.db.scalar(text("SELECT status FROM reports WHERE id=:id"),
                                        {"id": self.report.id}), "pending")

    def test_02_duplicate_email(self):
        self.reject("UPDATE users SET email=:email WHERE id=:id",
                    {"email": self.users[0].email, "id": self.users[1].id}, "23505")

    def test_03_duplicate_floor_level(self):
        self.reject("UPDATE floors SET level=:level WHERE id=:id",
                    {"level": self.floor1.level, "id": self.floor2.id}, "23505")

    def test_04_missing_area_foreign_key(self):
        self.reject("UPDATE buildings SET area_id=-1 WHERE id=:id", {"id": self.building.id}, "23503")
        self.reject("UPDATE navigation_nodes SET area_id=-1 WHERE id=:id", {"id": self.nodes[0].id}, "23503")

    def test_05_duplicate_osm_node(self):
        self.reject("UPDATE navigation_nodes SET osm_node_id=:osm WHERE id=:id",
                    {"osm": self.nodes[0].osm_node_id, "id": self.nodes[1].id}, "23505")

    def test_06_nonpositive_edge_distance(self):
        for value in (0, -1):
            with self.subTest(distance=value):
                self.reject("UPDATE navigation_edges SET distance=:value WHERE id=:id",
                            {"value": value, "id": self.edges[0].id}, "23514")

    def test_07_nonpositive_edge_width(self):
        for value in (0, -1):
            with self.subTest(width=value):
                self.reject("UPDATE navigation_edges SET width=:value WHERE id=:id",
                            {"value": value, "id": self.edges[0].id}, "23514")

    def test_08_self_loop_and_missing_node(self):
        self.reject("UPDATE navigation_edges SET end_node_id=start_node_id WHERE id=:id",
                    {"id": self.edges[0].id}, "23514")
        self.reject("UPDATE navigation_edges SET end_node_id=-1 WHERE id=:id",
                    {"id": self.edges[0].id}, "23503")

    def test_09_duplicate_osm_edge_segment(self):
        edge = self.edges[0]
        self.reject("""UPDATE navigation_edges SET osm_way_id=:way, osm_segment_index=:segment,
                      start_node_id=:start, end_node_id=:end WHERE id=:id""",
                    {"way": edge.osm_way_id, "segment": edge.osm_segment_index,
                     "start": edge.start_node_id, "end": edge.end_node_id, "id": self.edges[1].id}, "23505")

    def test_10_report_location_constraints(self):
        for assignment in (
            "edge_id=NULL, latitude=NULL, longitude=NULL",
            "latitude=35.32, longitude=NULL",
            "latitude=NULL, longitude=33.30",
            "latitude=91, longitude=33.30",
            "latitude=35.32, longitude=181",
        ):
            with self.subTest(assignment=assignment):
                self.reject(f"UPDATE reports SET {assignment} WHERE id=:id",
                            {"id": self.report.id}, "23514")

    def test_11_report_status_and_type_constraints(self):
        self.reject("UPDATE reports SET status='invalid_status' WHERE id=:id", {"id": self.report.id}, "23514")
        self.reject("UPDATE reports SET report_type='invalid_type' WHERE id=:id", {"id": self.report.id}, "23514")

    def test_12_report_foreign_keys(self):
        for column in ("user_id", "area_id", "edge_id", "reviewed_by"):
            with self.subTest(column=column):
                self.reject(f"UPDATE reports SET {column}=-1 WHERE id=:id",
                            {"id": self.report.id}, "23503")


if __name__ == "__main__":
    unittest.main(verbosity=2)
