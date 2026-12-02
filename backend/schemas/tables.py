from datetime import datetime

from pydantic import BaseModel


class TableResponse(BaseModel):
    id: int
    table_number: int
    status: str
    updated_at: datetime