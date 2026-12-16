
from geopy.distance import geodesic


def calculate_distance(
    start_latitude: float,
    start_longitude: float,
    end_latitude: float,
    end_longitude: float
) -> float:

    start = (
        start_latitude,
        start_longitude
    )

    end = (
        end_latitude,
        end_longitude
    )

    distance = geodesic(start, end).meters

    return round(distance, 2)
