
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.schemas.edge import EdgeCreate, EdgeResponse
from app.services.edge_service import (
    get_edges,
    get_edge,
    create_edge
)

from app.core.dependencies import require_admin
from app.schemas.edge import EdgeUpdate

from app.services.edge_service import (
    update_edge,
    deactivate_edge
)

router = APIRouter(
    prefix="/edges",
    tags=["Edges"]
)


@router.get("", response_model=list[EdgeResponse])
def list_edges(
    node_id: int | None = None,
    db: Session = Depends(get_db)
):
    return get_edges(db, node_id)


@router.post(
    "",
    response_model=EdgeResponse,
    status_code=201,
    dependencies=[Depends(require_admin)]
)

def add_edge(
    data: EdgeCreate,
    db: Session = Depends(get_db)
):
    return create_edge(db, data)


@router.get("/{edge_id}", response_model=EdgeResponse)
def read_edge(
    edge_id: int,
    db: Session = Depends(get_db)
):
    edge = get_edge(db, edge_id)

    if edge is None:
        raise HTTPException(
            status_code=404,
            detail="Edge not found"
        )

    return edge


@router.patch(
    "/{edge_id}",
    response_model=EdgeResponse,
    dependencies=[Depends(require_admin)]
)
def update_edge_endpoint(
    edge_id: int,
    data: EdgeUpdate,
    db: Session = Depends(get_db)
):

    return update_edge(db, edge_id, data)


@router.delete(
    "/{edge_id}",
    response_model=EdgeResponse,
    dependencies=[Depends(require_admin)]
)
def deactivate_edge_endpoint(
    edge_id: int,
    db: Session = Depends(get_db)
):

    return deactivate_edge(db, edge_id)
