from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from database import get_db
from models.restaurant_table import RestaurantTable
from routers.auth import require_roles
from schemas.tables import TableResponse


router = APIRouter(
    prefix="/tables",
    tags=["Tables"]
)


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