
def parse_osm_data(data: dict):

    nodes = {}
    ways = []

    for element in data.get("elements", []):

        element_type = element.get("type")

        if element_type == "node":

            nodes[element["id"]] = {
                "osm_node_id": element["id"],
                "latitude": element["lat"],
                "longitude": element["lon"],
                "tags": element.get("tags", {})
            }

        elif element_type == "way":

            ways.append({
                "osm_way_id": element["id"],
                "node_ids": element.get("nodes", []),
                "tags": element.get("tags", {})
            })

    return nodes, ways
