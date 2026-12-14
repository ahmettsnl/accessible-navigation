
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

    distances = {
        node_id: float("inf")
        for node_id in graph
    }

    previous = {}

    distances[start_node_id] = 0

    queue = [(0, start_node_id)]

    while queue:
        current_distance, current_node = heapq.heappop(queue)

        if current_distance > distances[current_node]:
            continue

        if current_node == end_node_id:
            break

        for connection in graph[current_node]:
            neighbor = connection["neighbor"]

            new_distance = (
                current_distance + connection["distance"]
            )

            if new_distance < distances[neighbor]:
                distances[neighbor] = new_distance

                previous[neighbor] = {
                    "node": current_node,
                    "edge": connection["edge"]
                }

                heapq.heappush(
                    queue,
                    (new_distance, neighbor)
                )

    if distances[end_node_id] == float("inf"):
        return None

    node_ids = [end_node_id]
    steps = []

    current_node = end_node_id

    while current_node != start_node_id:
        connection = previous[current_node]

        edge = connection["edge"]
        previous_node = connection["node"]

        steps.append({
            "edge_id": edge.id,
            "start_node_id": previous_node,
            "end_node_id": current_node,
            "distance": edge.distance,
            "edge_type": edge.edge_type,
            "wheelchair_accessible": edge.wheelchair_accessible
        })

        current_node = previous_node
        node_ids.append(current_node)

    node_ids.reverse()
    steps.reverse()

    return {
        "total_distance": distances[end_node_id],
        "node_ids": node_ids,
        "steps": steps
    }
