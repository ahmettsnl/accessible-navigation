
from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.schemas.route import RouteRequest, RouteResponse
from app.services.route_service import calculate_route
from app.services.route_service import RouteOption, calculate_alternatives
from app.core.rate_limit import limit_route
from app.services.estimated_route import EstimateRequest, EstimateResponse, estimate_routes, missing_access_data


router = APIRouter(
    prefix="/routes",
    tags=["Routes"]
)


@router.post(
    "/calculate",
    response_model=RouteResponse,
    dependencies=[Depends(limit_route)]
)
def get_route(
    data: RouteRequest,
    db: Session = Depends(get_db)
):
    try:
        return calculate_route(db, data)
    except HTTPException as exc:
        if (exc.status_code == 404 and exc.detail == "No suitable route found"
                and missing_access_data(db, data)):
            return JSONResponse(status_code=404, content={
                "detail": exc.detail,
                "reason": "incomplete_access_data",
            })
        raise


@router.post('/alternatives', dependencies=[Depends(limit_route)], response_model=list[RouteOption])
def get_route_alternatives(data: RouteRequest, db: Session=Depends(get_db)) -> list[RouteOption]:
    return calculate_alternatives(db, data)


@router.post("/estimated", dependencies=[Depends(limit_route)], response_model=EstimateResponse)
def estimated_preview(data: EstimateRequest, db: Session = Depends(get_db)):
    """Model-based FIU comparison only. Unverified, never for live navigation."""
    return estimate_routes(db, data)
