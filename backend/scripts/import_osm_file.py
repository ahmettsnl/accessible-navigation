"""Import a locally exported OSM XML or Overpass JSON file.
Preview is read-only. --apply creates/uses a separate OSM area.
Initial import only: no synchronization or accessibility verification.
"""
import argparse
import json
import math
from pathlib import Path
import xml.etree.ElementTree as ET

MAX_BYTES = 25 * 1024 * 1024
PATH_TYPES = {"footway", "path", "pedestrian", "steps"}
OTHER_TYPES = {"living_street", "residential", "service", "cycleway", "track", "unclassified"}
FOOT_ALLOWED = {"yes", "designated", "permissive"}


def load_elements(path):
    if path.stat().st_size > MAX_BYTES:
        raise ValueError("File too large; export a smaller area (max 25 MiB).")
    raw = path.read_bytes()
    if raw.lstrip().startswith(b"{"):
        obj = json.loads(raw)
        if obj.get("remark") or not isinstance(obj.get("elements"), list):
            raise ValueError("Incomplete or invalid Overpass JSON")
        return obj["elements"]
    if b"<!DOCTYPE" in raw.upper() or b"<!ENTITY" in raw.upper():
        raise ValueError("XML declarations with entities are not accepted")
    root = ET.fromstring(raw)
    if root.tag != "osm":
        raise ValueError("Expected an OSM XML export, not an HTML error page")
    elements = []
    for element in root:
        if element.tag not in {"node", "way"}:
            continue
        record = {"type": element.tag, "id": int(element.attrib["id"]),
                  "tags": {t.attrib["k"]: t.attrib["v"] for t in element.findall("tag")}}
        if element.tag == "node":
            record.update(lat=float(element.attrib["lat"]), lon=float(element.attrib["lon"]))
        else:
            record["nodes"] = [int(n.attrib["ref"]) for n in element.findall("nd")]
        elements.append(record)
    return elements


def eligible(tags, allow_unverified_service=False):
    highway = tags.get("highway")
    foot = tags.get("foot")
    if foot is not None and foot not in FOOT_ALLOWED:
        return False
    if tags.get("access") not in (None, "yes", "designated", "permissive") and foot not in FOOT_ALLOWED:
        return False
    if any(k in tags for k in ("foot:conditional", "access:conditional", "oneway:foot:conditional")):
        return False
    if tags.get("construction") or tags.get("indoor") == "yes":
        return False
    return (
        highway in PATH_TYPES
        or (highway in OTHER_TYPES and foot in FOOT_ALLOWED)
        or (allow_unverified_service and highway == "service"
            and foot is None
            and tags.get("access") in (None, "yes", "designated", "permissive"))
    )


def prepare(elements, allow_unverified_service=False):
    nodes = {}
    for e in elements:
        if e.get("type") != "node":
            continue
        lat, lon = float(e["lat"]), float(e["lon"])
        if not (math.isfinite(lat) and math.isfinite(lon) and -90 <= lat <= 90 and -180 <= lon <= 180):
            raise ValueError("Invalid node coordinates")
        if int(e["id"]) <= 0:
            raise ValueError("Expected positive real OSM IDs")
        nodes[int(e["id"])] = {**e, "id": int(e["id"]), "lat": lat, "lon": lon}
    ways = []
    used = set()
    incomplete = 0
    unverified_service_count = 0
    for e in elements:
        if e.get("type") != "way" or not eligible(e.get("tags", {}), allow_unverified_service):
            continue
        refs = [int(n) for n in e.get("nodes", [])]
        if len(refs) < 2 or any(n not in nodes for n in refs):
            incomplete += 1
            continue
        # Avoid importing through known barriers or explicit denied access at nodes.
        if any(nodes[n].get("tags", {}).get("barrier") not in (None, "no")
               or nodes[n].get("tags", {}).get("foot") in {"no", "private"}
               or nodes[n].get("tags", {}).get("access") in {"no", "private"}
               for n in refs):
            continue
        if int(e["id"]) <= 0:
            raise ValueError("Expected positive real OSM IDs")
        tags = dict(e.get("tags", {}))
        if tags.get("highway") == "service" and tags.get("foot") is None:
            unverified_service_count += 1
            # The original export remains unchanged. Do not mark an
            # unverified pedestrian connection wheelchair-accessible.
            if tags.get("wheelchair") != "no":
                tags.pop("wheelchair", None)
        ways.append({**e, "id": int(e["id"]), "nodes": refs, "tags": tags})
        used.update(refs)
    if not ways:
        raise ValueError("No eligible complete pedestrian ways in this export")
    selected = [nodes[n] for n in sorted(used)]
    print(f"Candidate nodes: {len(selected)}")
    print(f"Candidate ways: {len(ways)}")
    print(f"Unverified service ways: {unverified_service_count}")
    if unverified_service_count:
        print("WARNING: Pilot only. Pedestrian access is not verified; do not use for live guidance.")
    print(f"Incomplete eligible ways skipped: {incomplete}")
    print(f"Candidate segments: {sum(len(w['nodes']) - 1 for w in ways)}")
    print(f"Latitude range: {min(n['lat'] for n in selected):.6f} .. {max(n['lat'] for n in selected):.6f}")
    print(f"Longitude range: {min(n['lon'] for n in selected):.6f} .. {max(n['lon'] for n in selected):.6f}")
    print(f"Ways explicitly tagged wheelchair=yes: {sum(w.get('tags', {}).get('wheelchair') == 'yes' for w in ways)}")
    print("Source: OpenStreetMap contributors | https://www.openstreetmap.org/copyright")
    return {"elements": selected + ways}


def apply(data, area_name):
    from sqlalchemy import select
    from app.db.session import SessionLocal
    from app.models.area import Area
    from app.models.node import Node
    from app.services.osm_parser_service import parse_osm_data
    from app.services.osm_import_service import import_osm_nodes, import_osm_edges
    nodes, ways = parse_osm_data(data)
    with SessionLocal() as db:
        try:
            matches = db.scalars(select(Area).where(Area.name == area_name)).all()
            if len(matches) > 1:
                raise ValueError("Multiple areas with this name; choose a unique name")
            if matches:
                area = matches[0]
                if not area.is_active:
                    raise ValueError("Existing area is inactive")
                existing = db.scalars(select(Node).where(Node.area_id == area.id)).all()
                if any(n.source != "osm" or n.osm_node_id is None for n in existing):
                    raise ValueError("Refusing to mix imported data with manual/test nodes")
                if existing:
                    raise ValueError("Area already has nodes. Initial import only; choose a new area name for another snapshot.")
            else:
                area = Area(name=area_name, area_type="campus", is_active=True,
                            description="OSM pilot snapshot; accessibility not field verified. OpenStreetMap contributors.")
                db.add(area)
                db.flush()
            node_result = import_osm_nodes(db=db, area_id=area.id, nodes=nodes)
            edge_result = import_osm_edges(db=db, nodes=nodes, ways=ways, node_mapping=node_result["node_mapping"])
            if edge_result["created_edges"] == 0:
                raise ValueError("No usable edges created; rolling back")
            area_id = area.id
            db.commit()
            print(f"Area ID: {area_id}")
            print(f"Created nodes: {node_result['created_nodes']}")
            print(f"Created edges: {edge_result['created_edges']}")
            print(f"Skipped edges: {edge_result['skipped_edges']}")
            print("IMPORT SUCCESS")
        except Exception:
            db.rollback()
            raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--file", required=True, type=Path)
    parser.add_argument("--area-name", default="FIU OSM Pilot", help="Separate initial import area")
    parser.add_argument("--allow-unverified-service", action="store_true",
                        help="Include service roads without explicit foot access for pilot testing only")
    parser.add_argument("--apply", action="store_true", help="Write to configured database; default previews only")
    args = parser.parse_args()
    if not args.area_name.strip() or len(args.area_name) > 150:
        parser.error("Area name must have 1–150 characters")
    data = prepare(load_elements(args.file), args.allow_unverified_service)
    if args.apply:
        apply(data, args.area_name.strip())
    else:
        print("PREVIEW SUCCESS — no database writes")


if __name__ == "__main__":
    main()
