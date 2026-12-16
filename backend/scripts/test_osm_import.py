
import json
from pathlib import Path

from app.db.session import SessionLocal
from app.services.osm_parser_service import parse_osm_data
from app.services.osm_import_service import (
    import_osm_nodes,
    import_osm_edges
)


def main():

    file_path = (
        Path(__file__).resolve().parents[1]
        / "test_data"
        / "osm_sample.json"
    )

    with open(file_path, encoding="utf-8") as file:
        data = json.load(file)

    nodes, ways = parse_osm_data(data)

    db = SessionLocal()

    try:

        node_result = import_osm_nodes(
            db=db,
            area_id=3,
            nodes=nodes
        )

        edge_result = import_osm_edges(
            db=db,
            nodes=nodes,
            ways=ways,
            node_mapping=node_result["node_mapping"]
        )

        db.commit()

        print("Created nodes:", node_result["created_nodes"])
        print("Skipped nodes:", node_result["skipped_nodes"])

        print("Created edges:", edge_result["created_edges"])
        print("Skipped edges:", edge_result["skipped_edges"])

        print("Node mapping:", node_result["node_mapping"])

    except Exception:
        db.rollback()
        raise

    finally:
        db.close()


if __name__ == "__main__":
    main()
