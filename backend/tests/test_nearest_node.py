import unittest
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

from app.services.nearest_node_service import find_nearest_node


class TestNearestNode(unittest.TestCase):

    def setUp(self):
        self.db = MagicMock()
        self.db.get.return_value = SimpleNamespace(is_active=True)

        self.nodes = [
            SimpleNamespace(
                id=i,
                area_id=1,
                name=f"Node {i}",
                latitude=35.33 + i * 0.0001,
                longitude=33.36
            )
            for i in range(1, 4)
        ]

        self.db.scalars.return_value.all.return_value = self.nodes

        self.graph = {
            1: [{"neighbor": 2}],
            2: [{"neighbor": 3}],
            3: []
        }

    def request(self, node):
        return SimpleNamespace(
            area_id=1,
            latitude=node.latitude,
            longitude=node.longitude,
            profile="standard",
            max_distance=100
        )

    @patch("app.services.nearest_node_service.build_graph")
    def test_start_requires_outgoing_edge(self, mock_graph):
        mock_graph.return_value = self.graph

        result = find_nearest_node(
            self.db,
            self.request(self.nodes[2]),
            destination=False
        )

        self.assertEqual(result.node_id, 2)

    @patch("app.services.nearest_node_service.build_graph")
    def test_destination_accepts_incoming_edge(self, mock_graph):
        mock_graph.return_value = self.graph

        result = find_nearest_node(
            self.db,
            self.request(self.nodes[2]),
            destination=True
        )

        self.assertEqual(result.node_id, 3)

    @patch("app.services.nearest_node_service.build_graph")
    def test_destination_rejects_source_only_node(self, mock_graph):
        mock_graph.return_value = self.graph

        result = find_nearest_node(
            self.db,
            self.request(self.nodes[0]),
            destination=True
        )

        self.assertEqual(result.node_id, 2)