
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.schemas.route import RouteRequest, RouteResponse
from app.services.route_service import calculate_route


router = APIRouter(
    prefix="/routes",
    tags=["Routes"]
)


@router.post(
    "/calculate",
    response_model=RouteResponse
)
def get_route(
    data: RouteRequest,
    db: Session = Depends(get_db)
):
    return calculate_route(db, data)
