"""Find up to three distinct, loop-free routes on one filtered graph.

The existing cost solver supplies every route result, including step metadata.
Two paths with identical node sequences draw the same line on the campus map.
"""
from heapq import heappop, heappush
from itertools import pairwise
from math import inf, isfinite


def _shortest(graph, start, end, solve):
    """Minimise metres, retaining the original costs on the returned route."""
    best = {start: 0.0}
    previous = {}
    queue = [(0.0, start)]
    while queue:
        distance, node = heappop(queue)
        if distance != best[node]:
            continue
        if node == end:
            break
        for link in graph.get(node, ()):
            target = link["neighbor"]
            if target == node:
                continue
            # Some graph builders store distance on the underlying Edge.
            # In that case read it through the existing single-step solver.
            length = link.get("distance")
            if length is None:
                single = solve({node: [link], target: []}, node, target)
                if single is None:
                    continue
                length = single["steps"][0]["distance"]
            length = float(length)
            if not isfinite(length) or length < 0:
                raise ValueError("Invalid graph distance")
            candidate = distance + length
            if candidate < best.get(target, inf):
                best[target] = candidate
                previous[target] = (node, link)
                heappush(queue, (candidate, target))

    if end not in best:
        return None
    # Limit the original solver to the selected directed edges. No cost or
    # warning metadata is overwritten with the physical distance.
    chain = {end: []}
    node = end
    while node != start:
        node, link = previous[node]
        chain[node] = [link]
    return solve(chain, start, end)


def _other(graph, start, end, excluded, solve):
    """Find the cheapest path that differs from every excluded node sequence.

    Any other simple route has a first departure from the prefix tree of
    the excluded paths. Force each prefix and forbid its used continuations.
    The existing Dijkstra solver minimises the *full* cost for that departure.
    """
    best = None
    # Compare prefixes in order without storing a quadratic-size prefix tree.
    paths = sorted(excluded)
    common = 0
    if len(paths) == 2:
        for a, b in zip(*paths):
            if a != b:
                break
            common += 1
    for index, path in enumerate(paths):
        begin = common if index else 0
        visited = set(path[:begin])
        for i in range(begin, len(path) - 1):
            branch = path[i]
            visited.add(branch)
            skipped = {path[i + 1]}
            if i + 1 == common:
                skipped.add(paths[1][common])
            choices = [
                edge for edge in graph.get(branch, ())
                if edge["neighbor"] not in skipped and edge["neighbor"] not in visited
            ]
            if not choices:
                continue
            restricted = dict(graph)
            for node, target in pairwise(path[:i + 1]):
                restricted[node] = [
                    edge for edge in graph[node] if edge["neighbor"] == target
                ]
            restricted[branch] = choices
            result = solve(restricted, start, end)
            if result is None:
                continue
            nodes = tuple(result["node_ids"])
            if nodes in excluded or len(set(nodes)) != len(nodes):
                continue
            key = (result["total_cost"], result["total_distance"], nodes)
            if best is None or key < best[0]:
                best = (key, result)
    return best[1] if best else None


def route_options(graph, start, end, solve):
    """Return (kind, result) pairs. Never relax restrictions to find a route."""
    recommended = solve(graph, start, end)
    if recommended is None:
        return []
    options = [("recommended", recommended)]
    if start == end:
        return options
    paths = {tuple(recommended["node_ids"])}
    shortest = _shortest(graph, start, end, solve)
    if shortest is not None:
        nodes = tuple(shortest["node_ids"])
        if nodes not in paths:
            options.append(("shortest", shortest))
            paths.add(nodes)
    other = _other(graph, start, end, paths, solve)
    if other is not None:
        options.append(("alternative", other))
    return options
