"""Start the backend; initialize the database on the production demo service."""
import os
import subprocess
import sys


def main():
    port = int(os.environ.get("PORT", "8000"))
    if not 1 <= port <= 65535:
        raise ValueError("Invalid PORT")

    if os.environ.get("APP_ENVIRONMENT", "development").strip().lower() == "production":
        from sqlalchemy import text
        from app.db.session import engine

        print("[startup] Enabling PostGIS", flush=True)
        with engine.begin() as connection:
            connection.execute(text("CREATE EXTENSION IF NOT EXISTS postgis"))
        engine.dispose()
        print("[startup] Applying Alembic migrations", flush=True)
        subprocess.run([sys.executable, "-m", "alembic", "upgrade", "head"], check=True)

    print(f"[startup] Starting Uvicorn on port {port}", flush=True)
    os.execv(sys.executable, [sys.executable, "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", str(port)])


if __name__ == "__main__":
    main()
