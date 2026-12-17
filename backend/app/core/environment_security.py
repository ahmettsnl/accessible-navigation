"""Validate environment settings and configure explicit browser CORS origins."""
from urllib.parse import urlsplit

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware


def parse_cors_origins(raw: str, environment: str) -> list[str]:
    if environment not in {"development", "production"}:
        raise ValueError("APP_ENVIRONMENT must be development or production")
    origins = []
    for value in raw.split(","):
        origin = value.strip()
        if not origin:
            continue
        try:
            parsed = urlsplit(origin)
            port = parsed.port
            valid = (
                parsed.scheme in {"http", "https"}
                and bool(parsed.hostname)
                and parsed.username is None
                and parsed.password is None
                and not parsed.path
                and not parsed.query
                and not parsed.fragment
                and not any(c in origin for c in "*?#\\")
                and not any(c.isspace() or ord(c) < 32 or ord(c) == 127 for c in origin)
                and port != 0
            )
        except ValueError:
            valid = False
        if not valid:
            raise ValueError("CORS origins must be explicit HTTP(S) origins without paths")
        if environment == "production" and parsed.scheme != "https":
            raise ValueError("Production CORS origins must use HTTPS")
        if origin not in origins:
            origins.append(origin)
    if not origins:
        raise ValueError("At least one explicit CORS origin is required")
    return origins


def validate_jwt_settings(secret: str, algorithm: str) -> None:
    # Also accept Pydantic SecretStr without exposing its contents.
    if hasattr(secret, "get_secret_value"):
        secret = secret.get_secret_value()
    if algorithm != "HS256":
        raise ValueError("JWT_ALGORITHM must be HS256 for this application")
    if (
        not isinstance(secret, str)
        or len(secret.encode("utf-8")) < 32
        or len(set(secret)) < 8
        or secret.strip() != secret
        or any(marker in secret.lower() for marker in (
            "change_me", "changeme", "change-me", "your_secret", "your-secret",
            "replace_me", "replace-me", "placeholder", "your-super-secret",
        ))
    ):
        raise ValueError("JWT_SECRET_KEY must be a strong random secret of at least 32 bytes")


def configure_cors(app: FastAPI, raw_origins: str, environment: str) -> None:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=parse_cors_origins(raw_origins, environment),
        allow_credentials=False,
        allow_methods=["GET", "POST", "PATCH", "PUT", "DELETE", "OPTIONS"],
        allow_headers=["Authorization", "Content-Type"],
        max_age=600,
    )
