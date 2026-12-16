
from sqlalchemy import select
from sqlalchemy.orm import Session
from fastapi import HTTPException

from app.models.area import Area
from app.models.node import Node
from app.models.edge import Edge
from app.services.geo_service import calculate_distance
from app.services.osm_mapping_service import map_osm_tags


def import_osm_nodes(
    db: Session,
    area_id: int,
    nodes: dict
):

    area = db.get(Area, area_id)

    if not area or not area.is_active:
        raise HTTPException(
            status_code=400,
            detail="Area is unavailable"
        )

    existing_nodes = db.scalars(
        select(Node).where(
            Node.area_id == area_id,
            Node.osm_node_id.is_not(None)
        )
    ).all()

    node_mapping = {
        node.osm_node_id: node.id
        for node in existing_nodes
    }

    created_count = 0
    skipped_count = 0

    for osm_id, data in nodes.items():

        if osm_id in node_mapping:
            skipped_count += 1
            continue

        tags = data.get("tags", {})

        node = Node(
            area_id=area_id,
            floor_id=None,
            name=tags.get("name", f"OSM Node {osm_id}")[:150],
            node_type="outdoor",
            latitude=data["latitude"],
            longitude=data["longitude"],
            osm_node_id=osm_id,
            source="osm",
            is_active=True
        )

        db.add(node)
        db.flush()

        node_mapping[osm_id] = node.id
        created_count += 1

    return {
        "created_nodes": created_count,
        "skipped_nodes": skipped_count,
        "node_mapping": node_mapping
    }


def import_osm_edges(
    db: Session,
    nodes: dict,
    ways: list,
    node_mapping: dict
):

    created_count = 0
    skipped_count = 0

    for way in ways:

        osm_way_id = way["osm_way_id"]
        node_ids = way["node_ids"]
        tags = way.get("tags", {})

        if tags.get("foot") in ("no", "private"):
            continue

        if (
            tags.get("access") in ("no", "private")
            and tags.get("foot") not in (
                "yes", "designated", "permissive"
            )
        ):
            continue

        attributes = map_osm_tags(tags)

        for index in range(len(node_ids) - 1):

            start_osm_id = node_ids[index]
            end_osm_id = node_ids[index + 1]

            if (
                start_osm_id not in node_mapping
                or end_osm_id not in node_mapping
                or start_osm_id not in nodes
                or end_osm_id not in nodes
                or start_osm_id == end_osm_id
            ):
                skipped_count += 1
                continue

            start_id = node_mapping[start_osm_id]
            end_id = node_mapping[end_osm_id]

            start_node = nodes[start_osm_id]
            end_node = nodes[end_osm_id]

            distance = calculate_distance(
                start_node["latitude"],
                start_node["longitude"],
                end_node["latitude"],
                end_node["longitude"]
            )

            if distance <= 0:
                skipped_count += 1
                continue

            oneway = tags.get("oneway:foot")

            if oneway == "-1":
                start_id, end_id = end_id, start_id

            existing_edge = db.scalar(
                select(Edge).where(
                    Edge.osm_way_id == osm_way_id,
                    Edge.osm_segment_index == index,
                    Edge.start_node_id == start_id,
                    Edge.end_node_id == end_id
                )
            )

            if existing_edge:
                skipped_count += 1
                continue

            edge = Edge(
                start_node_id=start_id,
                end_node_id=end_id,
                distance=distance,
                edge_type=attributes["edge_type"],
                slope=attributes["slope"],
                width=attributes["width"],
                surface_type=attributes["surface_type"],
                wheelchair_accessible=attributes[
                    "wheelchair_accessible"
                ],
                is_bidirectional=oneway not in (
                    "yes", "1", "true", "-1"
                ),
                is_active=True,
                osm_way_id=osm_way_id,
                osm_segment_index=index,
                source="osm"
            )

            db.add(edge)
            db.flush()

            created_count += 1

    return {
        "created_edges": created_count,
        "skipped_edges": skipped_count
    }
