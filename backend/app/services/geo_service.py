
from geopy.distance import geodesic
import math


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

def calculate_point_to_edge_distance(
    latitude: float,
    longitude: float,
    start_latitude: float,
    start_longitude: float,
    end_latitude: float,
    end_longitude: float
):

    earth_radius = 6371000

    def to_xy(lat, lon):

        longitude_difference = (
            (lon - longitude + 180) % 360
        ) - 180

        x = (
            math.radians(longitude_difference)
            * earth_radius
            * math.cos(math.radians(latitude))
        )

        y = (
            math.radians(lat - latitude)
            * earth_radius
        )

        return x, y

    ax, ay = to_xy(
        start_latitude,
        start_longitude
    )

    bx, by = to_xy(
        end_latitude,
        end_longitude
    )

    dx = bx - ax
    dy = by - ay

    length_squared = dx ** 2 + dy ** 2

    if length_squared == 0:
        return round(math.hypot(ax, ay), 2)

    t = -(ax * dx + ay * dy) / length_squared

    t = max(0, min(1, t))

    closest_x = ax + t * dx
    closest_y = ay + t * dy

    return round(
        math.hypot(closest_x, closest_y),
        2
    )

