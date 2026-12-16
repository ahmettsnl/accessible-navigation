
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.schemas.node import NodeCreate, NodeResponse
from app.services.node_service import (
    get_nodes,
    get_node,
    create_node
)

from app.core.dependencies import require_admin

from app.schemas.node import NodeUpdate

from app.services.node_service import (
    update_node,
    deactivate_node
)

router = APIRouter(
    prefix="/nodes",
    tags=["Nodes"]
)


@router.get("", response_model=list[NodeResponse])
def list_nodes(
    area_id: int | None = None,
    floor_id: int | None = None,
    db: Session = Depends(get_db)
):
    return get_nodes(db, area_id, floor_id)


@router.post(
    "",
    response_model=NodeResponse,
    status_code=201,
    dependencies=[Depends(require_admin)]
)
def add_node(
    data: NodeCreate,
    db: Session = Depends(get_db)
):
    return create_node(db, data)


@router.get("/{node_id}", response_model=NodeResponse)
def read_node(
    node_id: int,
    db: Session = Depends(get_db)
):
    node = get_node(db, node_id)

    if node is None:
        raise HTTPException(
            status_code=404,
            detail="Node not found"
        )

    return node


@router.patch(
    "/{node_id}",
    response_model=NodeResponse,
    dependencies=[Depends(require_admin)]
)
def update_node_endpoint(
    node_id: int,
    data: NodeUpdate,
    db: Session = Depends(get_db)
):

    return update_node(db, node_id, data)


@router.delete(
    "/{node_id}",
    response_model=NodeResponse,
    dependencies=[Depends(require_admin)]
)
def deactivate_node_endpoint(
    node_id: int,
    db: Session = Depends(get_db)
):

    return deactivate_node(db, node_id)
