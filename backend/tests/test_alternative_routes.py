"""Small deterministic fixtures. No server, credentials or database needed."""
from copy import deepcopy
from random import Random
import unittest

from app.services.alternative_route_service import route_options


def network(*links):
    graph = {}
    for edge_id, (a, b, distance, cost) in enumerate(links, 1):
        graph.setdefault(a, []).append(dict(neighbor=b, edge_id=edge_id,
                                             distance=distance, cost=cost))
        graph.setdefault(b, [])
    return graph


def paths(graph, start, end):
    """Exhaustive oracle only for tiny test graphs."""
    def visit(nodes, steps):
        a = nodes[-1]
        if a == end:
            yield dict(node_ids=nodes, steps=steps,
                       total_distance=sum(s["distance"] for s in steps),
                       total_cost=sum(s["cost"] for s in steps))
            return
        for edge in graph.get(a, []):
            b = edge["neighbor"]
            if b not in nodes:
                step = dict(start_node_id=a, end_node_id=b, edge_id=edge["edge_id"],
                            distance=edge.get("distance", edge.get("length")),
                            cost=edge["cost"])
                yield from visit(nodes + [b], steps + [step])
    return visit([start], [])


def cheapest(graph, start, end):
    return min(paths(graph, start, end), key=lambda r: r["total_cost"], default=None)


class RouteOptionTests(unittest.TestCase):
    def test_three_distinct_choices(self):
        graph = network((1, 2, 10, 10), (2, 5, 10, 10),
                        (1, 3, 5, 25), (3, 5, 5, 25),
                        (1, 4, 12, 12), (4, 5, 12, 12))
        before = deepcopy(graph)
        options = route_options(graph, 1, 5, cheapest)
        self.assertEqual([(k, r["node_ids"][1]) for k, r in options],
                         [("recommended", 2), ("shortest", 3), ("alternative", 4)])
        self.assertEqual(options[1][1]["total_cost"], 50)
        self.assertEqual(options[1][1]["total_distance"], 10)
        self.assertEqual(graph, before)

    def test_shared_prefix_and_second_departure(self):
        graph = network((1, 2, 1, 1), (2, 3, 9, 9), (3, 6, 1, 1),
                        (2, 4, 1, 2), (4, 6, 1, 10), (4, 5, 5, 10), (5, 6, 3, 3))
        options = route_options(graph, 1, 6, cheapest)
        self.assertEqual([r["node_ids"] for _, r in options],
                         [[1, 2, 3, 6], [1, 2, 4, 6], [1, 2, 4, 5, 6]])

    def test_unreachable_and_one_way(self):
        graph = network((1, 2, 1, 1))
        self.assertEqual(route_options(graph, 2, 1, cheapest), [])
        self.assertEqual(route_options({}, 1, 2, cheapest), [])

    def test_filtered_network_has_no_extra_routes(self):
        graph = network((1, 2, 5, 5), (2, 3, 6, 6))
        self.assertEqual(route_options(graph, 1, 3, cheapest),
                         [("recommended", cheapest(graph, 1, 3))])

    def test_duplicates_and_cycles(self):
        graph = network((1, 2, 1, 1), (1, 2, 1, 3), (2, 1, 1, 1),
                        (2, 4, 1, 1), (1, 3, 3, 3), (3, 4, 1, 1))
        options = route_options(graph, 1, 4, cheapest)
        self.assertEqual([k for k, _ in options], ["recommended", "alternative"])
        self.assertEqual(options[1][1]["node_ids"], [1, 3, 4])

    def test_distance_on_underlying_edge(self):
        graph = network((1, 2, 9, 9), (1, 3, 1, 8), (3, 2, 1, 8))
        for links in graph.values():
            for link in links:
                link["length"] = link.pop("distance")
        options = route_options(graph, 1, 2, cheapest)
        self.assertEqual(options[1][1]["node_ids"], [1, 3, 2])

    def test_invalid_length(self):
        for length in (-1, float("nan"), float("inf")):
            with self.assertRaises(ValueError):
                route_options(network((1, 2, length, 1)), 1, 2, cheapest)

    def test_same_endpoint_keeps_solver_behaviour(self):
        self.assertEqual(len(route_options({1: []}, 1, 1, cheapest)), 1)

    def test_generated_directed_graphs(self):
        rng = Random(112)
        for _ in range(250):
            graph = network(*[(a, b, rng.randint(1, 30), rng.randint(1, 50))
                              for a in range(6) for b in range(6)
                              if a != b and rng.random() < 0.36])
            all_paths = list(paths(graph, 0, 5))
            options = route_options(graph, 0, 5, cheapest)
            if not all_paths:
                self.assertEqual(options, [])
                continue
            self.assertEqual(options[0], ("recommended", cheapest(graph, 0, 5)))
            self.assertEqual(min(r["total_distance"] for _, r in options),
                             min(r["total_distance"] for r in all_paths))
            selected = set()
            for kind, route in options:
                nodes = tuple(route["node_ids"])
                self.assertNotIn(nodes, selected)
                self.assertEqual(len(nodes), len(set(nodes)))
                self.assertIn(route, all_paths)
                if kind == "alternative":
                    self.assertEqual(route["total_cost"], min(
                        p["total_cost"] for p in all_paths
                        if tuple(p["node_ids"]) not in selected))
                selected.add(nodes)
            self.assertEqual(len(options), min(len(all_paths),
                             3 if "shortest" in dict(options) else 2))
