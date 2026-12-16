
import time
import logging
import httpx

from fastapi import HTTPException


logger = logging.getLogger(__name__)

OVERPASS_URL = (
    "https://overpass.private.coffee/api/interpreter"
)

HEADERS = {
    "User-Agent": "AccessibleNavigation-FIU/1.0",
    "Accept": "application/json"
}

MAX_RETRIES = 3


def fetch_osm_data(
    south: float,
    west: float,
    north: float,
    east: float
):

    if not (
        -90 <= south < north <= 90
        and -180 <= west < east <= 180
    ):
        raise HTTPException(
            status_code=400,
            detail="Invalid bounding box"
        )

    query = f"""
    [out:json][timeout:60];

    way["highway"~"^(footway|path|pedestrian|steps|living_street|residential|service|cycleway|track)$"]
    ({south},{west},{north},{east});

    (._;>;);

    out body;
    """

    for attempt in range(MAX_RETRIES):

        try:

            response = httpx.post(
                OVERPASS_URL,
                data={"data": query},
                headers=HEADERS,
                timeout=90,
                follow_redirects=True
            )

            response.raise_for_status()

            data = response.json()

            if (
                not isinstance(data, dict)
                or not isinstance(data.get("elements"), list)
                or data.get("remark")
            ):
                raise ValueError("Incomplete OSM response")

            return data

        except httpx.HTTPStatusError as error:

            status = error.response.status_code

            logger.warning(
                "Overpass HTTP error: %s", status
            )

            if status not in (429, 502, 503, 504):
                break

        except (httpx.RequestError, ValueError) as error:

            logger.warning(
                "Overpass request failed: %s", error
            )

        if attempt < MAX_RETRIES - 1:

            wait_time = 30 * (2 ** attempt)

            logger.warning(
                "Retrying in %s seconds", wait_time
            )

            time.sleep(wait_time)

    raise HTTPException(
        status_code=503,
        detail="OpenStreetMap service temporarily unavailable"
    )
