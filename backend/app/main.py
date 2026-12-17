
from fastapi import FastAPI, HTTPException
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError
from app.db.session import engine
from app.api.areas import router as areas_router
from app.api.buildings import router as buildings_router
from app.api.floors import router as floors_router
from app.api.nodes import router as nodes_router
from app.api.edges import router as edges_router
from app.api.routes import router as routes_router
from app.api.auth import router as auth_router
from app.api.admin import router as admin_router
from app.api.navigation import router as navigation_router
from app.api.reports import router as reports_router
from app.core.config import settings

from app.core.environment_security import (
    configure_cors,
    validate_jwt_settings
)

app = FastAPI(
    title="Accessible Navigation API",
    description="Backend API for accessible navigation and route planning.",
    version="0.1.0"
)

validate_jwt_settings(
    settings.jwt_secret_key,
    settings.jwt_algorithm
)

configure_cors(
    app,
    settings.cors_allowed_origins,
    settings.app_environment
)

app.include_router(areas_router)
app.include_router(buildings_router)
app.include_router(floors_router)
app.include_router(nodes_router)
app.include_router(edges_router)
app.include_router(routes_router)
app.include_router(auth_router)
app.include_router(admin_router)
app.include_router(navigation_router)
app.include_router(reports_router)

@app.get("/")
def root():
    return {"message": "Accessible Navigation API"}


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/health/db")
def database_health():
    try:
        with engine.connect() as connection:
            version = connection.execute(
                text("SELECT PostGIS_Version()")
            ).scalar()

        return {
            "status": "ok",
            "database": "connected",
            "postgis": version
        }

    except SQLAlchemyError:
        raise HTTPException(
            status_code=503,
            detail="Database connection failed"
        )
