from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from sqlalchemy import func

from database import get_db
from models.restaurant_table import RestaurantTable
from models.bill import Bill
from routers.auth import require_roles
from schemas.tables import TableResponse


router = APIRouter(
    prefix="/tables",
    tags=["Tables"]
)


# ==========================================
# ПОЛУЧЕНИЕ ВСЕХ СТОЛОВ
# ==========================================

@router.get(
    "",
    response_model=list[TableResponse]
)
def get_tables(
    db: Session = Depends(get_db),
    current_user=Depends(
        require_roles("admin", "waiter", "kitchen", "bar")
    )
):
    tables = (
        db.query(RestaurantTable)
        .order_by(RestaurantTable.table_number)
        .all()
    )

    return [
        {
            "id": table.id,
            "table_number": table.table_number,
            "status": table.status,
            "updated_at": table.updated_at
        }
        for table in tables
    ]


# ==========================================
# ОСВОБОЖДЕНИЕ СТОЛА
# ==========================================

@router.patch(
    "/{table_id}/release",
    response_model=TableResponse
)
def release_table(
    table_id: int,
    db: Session = Depends(get_db),
    current_user=Depends(
        require_roles("admin", "waiter")
    )
):
    table = (
        db.query(RestaurantTable)
        .filter(
            RestaurantTable.id == table_id
        )
        .with_for_update()
        .first()
    )

    if table is None:
        raise HTTPException(
            status_code=404,
            detail="Table not found"
        )

    # Нельзя освободить стол, пока на нём есть
    # хотя бы один неоплаченный чек.
    unpaid_bill = (
        db.query(Bill)
        .filter(
            Bill.table_id == table_id,
            Bill.status.notin_(("paid", "cancelled"))
        )
        .first()
    )

    if unpaid_bill is not None:
        raise HTTPException(
            status_code=400,
            detail="Cannot release a table until all bills are paid"
        )

    try:
        # Не трогаем updated_at, если стол уже свободен.
        if table.status != "free":
            table.status = "free"
            table.updated_at = func.now()
            table.released_at = func.now()

        db.commit()
        db.refresh(table)

    except Exception:
        db.rollback()

        raise HTTPException(
            status_code=500,
            detail="Could not release table"
        )

    return {
        "id": table.id,
        "table_number": table.table_number,
        "status": table.status,
        "updated_at": table.updated_at
    }
