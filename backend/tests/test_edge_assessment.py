import unittest

from app.services.accessibility_service import get_accessibility_preferences
from app.services.cost_service import assess_edge, calculate_edge_cost
from scripts.mobility_preview import OTHER, STEPS, edge_from, example, group, pilot


class MobilityAssessmentTests(unittest.TestCase):
    def setUp(self):
        self.wheel = get_accessibility_preferences("wheelchair", None)

    def test_stairs_excluded_even_with_missing_measurements(self):
        result = group(STEPS, "wheelchair", self.wheel)
        self.assertEqual(result.status, "blocked")
        self.assertEqual(result.conflicts, ("stairs",))
        self.assertEqual(result.missing, ("slope", "width"))

    def test_unmeasured_is_not_a_physical_barrier(self):
        for ways in (pilot(), OTHER):
            result = group(ways, "wheelchair", self.wheel)
            self.assertEqual(result.status, "insufficient_data")
            self.assertEqual(result.missing, ("wheelchair_access", "slope", "width"))
            for tags in ways.values():
                edge = edge_from(tags, 10)
                self.assertIsNone(calculate_edge_cost(edge, "wheelchair", self.wheel))

    def test_standard_allows_steps_but_does_not_validate_access(self):
        prefs = get_accessibility_preferences("standard", None)
        self.assertEqual(group(STEPS, "standard", prefs).status, "passes_filters")

    def test_mobility_profiles_require_numeric_measurements(self):
        for profile in ("crutches", "limited_mobility"):
            prefs = get_accessibility_preferences(profile, None)
            self.assertEqual(group(OTHER, profile, prefs).missing, ("slope", "width"))
            self.assertEqual(group(STEPS, profile, prefs).conflicts, ("stairs",))

    def test_inactive_and_explicit_refusal(self):
        edge = edge_from(dict(wheelchair="no"), 10)
        self.assertEqual(assess_edge(edge, "wheelchair", self.wheel).conflicts,
                         ("wheelchair_excluded",))
        edge.is_active = False
        self.assertEqual(assess_edge(edge, "wheelchair", self.wheel).conflicts,
                         ("inactive",))

    def test_limits_and_surface_penalties(self):
        edge = edge_from(dict(wheelchair="yes", incline="8%", width="0.90",
                              surface="gravel"), 10)
        self.assertEqual(calculate_edge_cost(edge, "wheelchair", self.wheel), 21)
        edge.surface_type = None
        self.assertEqual(calculate_edge_cost(edge, "wheelchair", self.wheel), 16.8)
        edge.width, edge.slope = 0.89, 8.1
        self.assertEqual(assess_edge(edge, "wheelchair", self.wheel).conflicts,
                         ("too_steep", "too_narrow"))
        self.assertIsNone(calculate_edge_cost(edge, "wheelchair", self.wheel))

    def test_same_endpoints_different_winners(self):
        for profile, metres, cost in [
            ("standard", 50, 50), ("crutches", 70, 101.5),
            ("limited_mobility", 120, 120), ("wheelchair", 150, 150),
        ]:
            with self.subTest(profile=profile):
                prefs = get_accessibility_preferences(profile, None)
                self.assertEqual(example(profile, prefs)[1:], (metres, cost))
