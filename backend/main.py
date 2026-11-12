
from fastapi import FastAPI

app = FastAPI(
    title="Accessible Navigation API",
    version="0.1.0"
)

@app.get("/health")
def health_check():
    return {
        "status": "ok",
        "message": "Accessible Navigation API is running"
    }
