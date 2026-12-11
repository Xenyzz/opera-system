
from datetime import datetime

from pydantic import BaseModel, ConfigDict


class ProductionOrderItemResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    bill_item_id: int
    is_ready: bool
    item_name: str
    variant_name: str | None
    quantity: int
    pricing_mode: str
    volume_ml: int | None
    course_number: int | None
    wait_minutes: int | None
    waiter_comment: str | None


class ProductionOrderResponse(BaseModel):
    id: int
    bill_id: int
    table_number: int
    order_type: str
    created_at: datetime
    updated_at: datetime
    items: list[ProductionOrderItemResponse]


class ProductionStationResult(BaseModel):
    order_type: str
    created: int
    updated: int
    cancelled: int


class ProductionSyncResponse(BaseModel):
    bill_id: int
    message: str
    stations: list[ProductionStationResult]


class ProductionItemReadyUpdate(BaseModel):
    is_ready: bool
