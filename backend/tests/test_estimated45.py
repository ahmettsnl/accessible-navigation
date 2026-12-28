"""FIU pilot topology with remapped IDs. No network, real users or database."""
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
    "JWT_SECRET_KEY": "temporary-key-only-for-isolated-local-test-fixtures-45",
}):
    from app.api import routes
    from app.core import rate_limit
    from app.db.base import Base
    from app.db.session import get_db
    from app.models import Area, Edge, Node, Report
    from app.services.fiu45_snapshot import POINTS, LINKS


class EstimateTests(TestCase):
    def setUp(self):
        self.engine = create_engine("sqlite://", poolclass=StaticPool,
                                    connect_args={"check_same_thread": False})
        self.addCleanup(self.engine.dispose)
        Base.metadata.create_all(self.engine)
        with Session(self.engine) as db:
            db.add(Area(id=3, name="FIU test", area_type="campus", is_active=True))
            for i, (lat, lon, _) in POINTS.items():
                db.add(Node(id=i+100, area_id=3, name=f"Point {i}", node_type="outdoor",
                            latitude=lat, longitude=lon, is_active=True))
            for i, (a,b,length) in enumerate(LINKS,1):
                db.add(Edge(id=i+200, start_node_id=a+100, end_node_id=b+100,
                            edge_type="walkway", distance=length, is_bidirectional=True,
                            surface_type="asphalt" if i in (1,2,3,4,5,14,15,20) else None))
            db.commit()

        def local_db():
            with Session(self.engine) as db:
                yield db
        self.limiter_patch = patch.object(rate_limit, "limiter", rate_limit.SlidingWindowLimiter())
        self.limiter_patch.start()
        self.addCleanup(self.limiter_patch.stop)
        app = FastAPI()
        app.include_router(routes.router)
        app.dependency_overrides[get_db] = local_db
        self.client = TestClient(app)
        self.addCleanup(self.client.close)

    def fetch(self, a=12, b=9, profile="wheelchair", status=200, **extra):
        data = dict(start_node_id=a+100, end_node_id=b+100, profile=profile,
                    acknowledge_unverified=True)
        data.update(extra)
        res = self.client.post("/routes/estimated", json=data)
        self.assertEqual(res.status_code, status, res.text[:250])
        if status == 200:
            value = res.json()
            self.assertEqual(value["mode"], "estimated")
            self.assertIs(value["access_verified"], False)
            self.assertEqual(value["profile"], profile)
            return value["options"]

    def modify(self, model, key, **changes):
        with Session(self.engine) as db:
            obj = db.get(model, key)
            for name, value in changes.items():
                setattr(obj, name, value)
            db.commit()

    def report(self, edge, impact=None):
        with Session(self.engine) as db:
            db.add(Report(id=edge, user_id=1, area_id=3, edge_id=200+edge,
                          report_type="temporary_obstacle", description="Private notes",
                          status="approved", reviewed_at=datetime.now(timezone.utc),
                          routing_impact=impact))
            db.commit()

    def test_explicit_opt_in_and_validation(self):
        data = dict(start_node_id=112, end_node_id=109, profile="wheelchair")
        self.assertEqual(self.client.post("/routes/estimated", json=data).status_code,422)
        self.fetch(acknowledge_unverified=False, status=400)
        self.fetch(acknowledge_unverified="true", status=422)
        self.fetch(12,12,status=400)
        self.fetch(profile="invalid", status=422)

    def test_preview_does_not_change_strict_filters_or_persist(self):
        best, other = self.fetch()
        self.assertEqual(best["node_ids"], [112,111,110,109])
        self.assertEqual([best["total_distance"],other["total_distance"]],[94.72,152.94])
        self.assertEqual((best["widths_unknown"],best["wheelchair_unknown"]),(3,3))
        self.assertAlmostEqual(best["max_section_grade"],2.05,places=2)
        for path in ["calculate","alternatives"]:
            response=self.client.post("/routes/"+path,json=dict(
                start_node_id=112,end_node_id=109,profile="wheelchair"))
            self.assertEqual(response.status_code,404)
        with Session(self.engine) as db:
            self.assertTrue(all(e.width is e.slope is e.wheelchair_accessible is None
                                for e in db.query(Edge)))

    def test_profile_can_change_winner_and_reverse(self):
        self.assertEqual(self.fetch(8,16,"standard")[0]["total_distance"],63.98)
        best, second=self.fetch(8,16)
        self.assertEqual(best["total_distance"],66.52)
        self.assertEqual(second["kind"],"shortest")
        self.assertGreater(second["score"],best["score"])
        self.assertGreater(second["grade_cost"],best["grade_cost"])
        self.assertEqual(self.fetch(16,8)[0]["node_ids"],best["node_ids"][::-1])
        self.assertGreater(self.fetch(8,16,"crutches")[0]["grade_cost"],0)
        self.assertGreater(self.fetch(8,16,"limited_mobility")[0]["grade_cost"],0)

    def test_grade_alone_can_change_the_choice(self):
        for i in range(201,221):
            self.modify(Edge, i, surface_type="asphalt")
        self.assertEqual(self.fetch(8,16,"standard")[0]["total_distance"],63.98)
        self.assertEqual(self.fetch(8,16)[0]["total_distance"],66.52)

    def test_measured_conflicts_and_explicit_limits(self):
        self.fetch(preferences={"min_width":0.8},status=404)
        self.fetch(preferences={"max_slope":1.5},status=404)
        for changes in [dict(width=0.7),dict(width=None,slope=9),
                        dict(slope=None,wheelchair_accessible=False),
                        dict(wheelchair_accessible=None,edge_type="stairs")]:
            self.modify(Edge,214,**changes)
            self.fetch(status=404)
        self.modify(Edge,214,edge_type="walkway",slope=0.9)
        self.assertGreater(self.fetch()[0]["grade_cost"],0)

    def test_hard_blocks_profile_closures_and_expiry(self):
        self.report(13,dict(impact_type="profile_block",affected_profiles=["wheelchair"]))
        self.assertEqual(self.fetch()[0]["total_distance"],152.94)
        self.assertEqual(self.fetch(profile="crutches")[0]["total_distance"],94.72)
        self.report(20)
        self.fetch(status=404)
        self.modify(Report,13,expires_at=datetime.now(timezone.utc)-timedelta(minutes=1))
        self.assertEqual(self.fetch()[0]["total_distance"],94.72)

    def test_penalty_changes_order_without_leaking_private_fields(self):
        self.report(13,dict(impact_type="cost_penalty",affected_profiles=["wheelchair"],
                            cost_multiplier=5))
        best, other = self.fetch()
        self.assertEqual(best["total_distance"],152.94)
        self.assertGreater(other["report_cost"],0)
        self.assertTrue(other["warnings"])
        self.assertNotIn("Private notes",str(other))
        self.modify(Report,13,status="resolved")
        self.assertEqual(self.fetch()[0]["total_distance"],94.72)

    def test_changed_geometry_one_way_and_inactive_nodes(self):
        self.modify(Edge,214,is_bidirectional=False)
        self.fetch()
        self.fetch(9,12,status=404)
        self.modify(Edge,214,distance=50)
        self.fetch(status=404)
        self.modify(Node,112,latitude=0.0)
        self.fetch(status=404)
        self.modify(Node,109,is_active=False)
        self.fetch(9,8,status=404)

    def test_duplicate_edge_cannot_bypass_a_closure(self):
        self.report(14)
        with Session(self.engine) as db:
            db.add(Edge(id=500, start_node_id=112,end_node_id=111,distance=27.33,
                        edge_type="walkway",is_bidirectional=True))
            db.commit()
        self.fetch(status=404)

    # FIU 46. The strict endpoint can explain a failure but never return a preview.
    def strict46(self, *, path="calculate", profile="wheelchair", a=10, b=19, **extra):
        return self.client.post("/routes/" + path, json=dict(
            start_node_id=a+100, end_node_id=b+100, profile=profile, **extra))

    def test_46_no_estimate_computed_or_sent_before_consent(self):
        with patch("app.services.estimated_route._score", side_effect=AssertionError):
            for profile in ("wheelchair", "crutches", "limited_mobility"):
                res = self.strict46(profile=profile)
                self.assertEqual(res.status_code, 404)
                self.assertEqual(res.json(), {"detail": "No suitable route found",
                                               "reason": "incomplete_access_data"})
        self.assertNotIn("reason", self.strict46(path="alternatives").json())
        normal = self.strict46(profile="standard")
        self.assertEqual(normal.status_code, 200)
        self.assertEqual(normal.json()["total_distance"], 64.31)
        self.assertNotIn("reason", normal.json())

    def test_46_known_conflicts_and_explicit_filters_do_not_offer(self):
        for prefs in (dict(min_width=0.8), dict(max_slope=0.1)):
            self.assertNotIn("reason", self.strict46(preferences=prefs).json())
        for changes in (dict(wheelchair_accessible=False), dict(wheelchair_accessible=None,
                        edge_type="stairs"), dict(edge_type="walkway", width=0.4)):
            self.modify(Edge, 214, **changes)
            self.assertEqual(self.strict46(a=12, b=9).json(), {"detail": "No suitable route found"})

    def test_46_closures_respected_when_asking_and_after_consent(self):
        self.report(13,dict(impact_type="profile_block",affected_profiles=["wheelchair"]))
        self.assertEqual(self.strict46().json()["reason"], "incomplete_access_data")
        self.report(20)
        self.assertEqual(self.strict46().json(), {"detail": "No suitable route found"})
        self.fetch(10, 19, status=404)
        self.assertEqual(self.strict46(profile="crutches").json()["reason"], "incomplete_access_data")

    def test_46_model_mismatch_and_one_way(self):
        self.modify(Edge,214,is_bidirectional=False)
        self.assertNotIn("reason", self.strict46(a=9,b=12).json())
        self.assertEqual(self.strict46(a=12,b=9).json()["reason"], "incomplete_access_data")
        self.modify(Node,112,latitude=0.0)
        self.assertEqual(self.strict46(a=12,b=9).json(), {"detail": "No suitable route found"})
        self.assertEqual(self.strict46(a=500).json()["detail"], "Start node not found")

    def test_46_measurements_restore_normal_route(self):
        for i in (220,216,211,210):
            self.modify(Edge, i, width=1.5, slope=2, wheelchair_accessible=True)
        res = self.strict46()
        self.assertEqual(res.status_code,200)
        self.assertEqual(res.json()["total_distance"],66.19)
        self.assertNotIn("reason", res.json())
