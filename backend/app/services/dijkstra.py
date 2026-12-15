
import heapq


def dijkstra(
    graph: dict,
    start_node_id: int,
    end_node_id: int
):

    if start_node_id not in graph:
        return None

    if end_node_id not in graph:
        return None

    costs = {
        node_id: float("inf")
        for node_id in graph
    }

    previous = {}

    costs[start_node_id] = 0

    queue = [(0, start_node_id)]

    while queue:

        current_cost, current_node = heapq.heappop(queue)

        if current_cost > costs[current_node]:
            continue

        if current_node == end_node_id:
            break

        for connection in graph[current_node]:

            neighbor = connection["neighbor"]

            new_cost = (
                current_cost + connection["cost"]
            )

            if new_cost < costs[neighbor]:

                costs[neighbor] = new_cost

                previous[neighbor] = {
                    "node": current_node,
                    "edge": connection["edge"],
                    "cost": connection["cost"]
                }

                heapq.heappush(
                    queue,
                    (new_cost, neighbor)
                )

    if costs[end_node_id] == float("inf"):
        return None

    node_ids = [end_node_id]
    steps = []

    total_distance = 0.0

    current_node = end_node_id

    while current_node != start_node_id:

        connection = previous[current_node]

        edge = connection["edge"]

        previous_node = connection["node"]

        total_distance += edge.distance

        steps.append({
            "edge_id": edge.id,
            "start_node_id": previous_node,
            "end_node_id": current_node,
            "distance": edge.distance,
            "cost": connection["cost"],
            "edge_type": edge.edge_type,
            "wheelchair_accessible": edge.wheelchair_accessible
        })

        current_node = previous_node

        node_ids.append(current_node)

    node_ids.reverse()
    steps.reverse()

    return {
        "total_distance": round(total_distance, 4),
        "total_cost": round(costs[end_node_id], 4),
        "node_ids": node_ids,
        "steps": steps
    }
