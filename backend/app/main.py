
from fastapi import FastAPI, HTTPException
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError
from app.db.session import engine
from app.api.areas import router as areas_router

app = FastAPI(
    title="Accessible Navigation API",
    description="Backend API for accessible navigation and route planning.",
    version="0.1.0"
)

app.include_router(areas_router)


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
