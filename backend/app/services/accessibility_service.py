
from app.schemas.accessibility import (
    AccessibilityPreferences,
    MobilityProfile
)


DEFAULT_PREFERENCES = {
    "standard": {
        "avoid_stairs": False,
        "max_slope": None,
        "min_width": None,
        "avoid_rough_surfaces": False,
        "avoid_steep_slopes": False
    },

    "wheelchair": {
        "avoid_stairs": True,
        "max_slope": 8.0,
        "min_width": 0.90,
        "avoid_rough_surfaces": True,
        "avoid_steep_slopes": True
    },

    "crutches": {
        "avoid_stairs": True,
        "max_slope": 10.0,
        "min_width": 0.80,
        "avoid_rough_surfaces": True,
        "avoid_steep_slopes": True
    },

    "limited_mobility": {
        "avoid_stairs": True,
        "max_slope": 8.0,
        "min_width": 0.80,
        "avoid_rough_surfaces": True,
        "avoid_steep_slopes": True
    }
}


def get_accessibility_preferences(
    profile: MobilityProfile,
    custom_preferences: AccessibilityPreferences | None = None
) -> AccessibilityPreferences:

    preferences = DEFAULT_PREFERENCES[profile].copy()

    if custom_preferences is not None:
        preferences.update(
            custom_preferences.model_dump(
                exclude_none=True
            )
        )

    if profile == "wheelchair":
        preferences["avoid_stairs"] = True

    return AccessibilityPreferences(**preferences)
