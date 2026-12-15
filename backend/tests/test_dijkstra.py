
import unittest
from types import SimpleNamespace

from app.services.dijkstra import dijkstra


class TestDijkstra(unittest.TestCase):

    def test_lower_cost_route(self):

        edge_a = SimpleNamespace(
            id=1,
            distance=100.0,
            edge_type="walkway",
            wheelchair_accessible=True
        )

        edge_b = SimpleNamespace(
            id=2,
            distance=130.0,
            edge_type="walkway",
            wheelchair_accessible=True
        )

        graph = {
            1: [
                {
                    "neighbor": 2,
                    "distance": 100.0,
                    "cost": 187.5,
                    "edge": edge_a
                },
                {
                    "neighbor": 2,
                    "distance": 130.0,
                    "cost": 130.0,
                    "edge": edge_b
                }
            ],
            2: []
        }

        result = dijkstra(graph, 1, 2)

        self.assertEqual(result["total_distance"], 130.0)
        self.assertEqual(result["total_cost"], 130.0)
        self.assertEqual(result["steps"][0]["edge_id"], 2)


if __name__ == "__main__":
    unittest.main()
