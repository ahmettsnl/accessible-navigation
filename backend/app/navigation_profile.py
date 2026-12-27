"""Owner-only details, kept out of public account and route responses."""
import re
from fastapi import Depends, HTTPException, Response
from sqlalchemy import text

FIELDS = {"phone": 28, "address": 200, "disability_type": 80,
          "emergency_name": 100, "emergency_phone": 28}
COLUMNS = ", ".join([*FIELDS, "favorite_node_id", "favorite_area_id"])


def validate(payload):
    if set(payload) != set(FIELDS) | {"favorite_node_id", "favorite_area_id"}:
        raise HTTPException(422, "Unexpected or missing profile fields.")
    values = {}
    for key, limit in FIELDS.items():
        value = payload[key]
        if key == "disability_type" and isinstance(value, str) and not value.strip():
            values[key] = ""
            continue
        if not isinstance(value, str) or not 2 <= len(value.strip()) <= limit or not value.strip().isprintable():
            raise HTTPException(422, "Check " + key.replace("_", " ") + ".")
        value = value.strip()
        if key in ("phone", "emergency_phone"):
            compact = re.sub(r"[ ()-]", "", value)
            if not re.fullmatch(r"[+]?[0-9]{7,15}", compact):
                raise HTTPException(422, "Check the phone numbers.")
        values[key] = value
    node, area = payload["favorite_node_id"], payload["favorite_area_id"]
    if node is not None or area is not None:
        if not all(type(i) is int and 0 < i <= 2147483647 for i in (node, area)):
            raise HTTPException(422, "Choose a campus point and area.")
    return dict(values, favorite_node_id=node, favorite_area_id=area)


def register_navigation_profile(router, current_account, session_provider):
    def owner(user, response):
        response.headers["Cache-Control"] = "private, no-store"
        key = getattr(user, "id", None)
        if type(key) is not int or key <= 0 or not getattr(user, "is_active", True):
            raise HTTPException(403, "Active account required.")
        return key

    @router.get("/me/navigation")
    def read_navigation_profile(response: Response, summary: bool = False, user=Depends(current_account),
                                db=Depends(session_provider)):
        uid = owner(user, response)
        columns = "favorite_node_id, favorite_area_id" if summary else COLUMNS
        result = db.execute(text(
            f"SELECT {columns} FROM navigation_profiles WHERE user_id = :uid"
        ), {"uid": uid}).mappings().first()
        return {"profile": dict(result) if result else None}

    @router.patch("/me/navigation")
    def save_navigation_profile(payload: dict, response: Response, user=Depends(current_account),
                                db=Depends(session_provider)):
        uid = owner(user, response)
        if set(payload) == {"clear"} and payload["clear"] is True:
            db.execute(text("DELETE FROM navigation_profiles WHERE user_id = :uid"), {"uid": uid})
            db.commit()
            return {"profile": None}
        values = validate(payload)
        if values["favorite_node_id"] is not None:
            result = db.execute(text(
                "SELECT id FROM navigation_nodes WHERE id = :favorite_node_id "
                "AND area_id = :favorite_area_id AND is_active IS TRUE AND floor_id IS NULL"
            ), {"favorite_node_id": values["favorite_node_id"],
                "favorite_area_id": values["favorite_area_id"]}).first()
            if result is None:
                raise HTTPException(422, "Choose an active outdoor point.")
        # Only the fixed column names above enter the SQL. All values are bound.
        bindings = ", ".join(":" + name for name in values)
        update = ", ".join(name + " = excluded." + name for name in values)
        db.execute(text(
            f"INSERT INTO navigation_profiles (user_id, {COLUMNS}) VALUES (:uid, {bindings}) "
            f"ON CONFLICT (user_id) DO UPDATE SET {update}"
        ), dict(values, uid=uid))
        db.commit()
        return {"profile": values}
