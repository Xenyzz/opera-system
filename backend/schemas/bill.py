
from datetime import datetime
from decimal import Decimal
from typing import Literal

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    model_validator
)


class BillCreate(BaseModel):
    table_id: int = Field(gt=0)

    discount_percent: Decimal = Field(
        default=Decimal("0"),
        ge=0,
        le=100,
        decimal_places=2
    )


class BillDiscountUpdate(BaseModel):
    discount_percent: Decimal = Field(
        ge=0,
        le=100,
        decimal_places=2
    )


class BillItemCreate(BaseModel):
    menu_item_id: int | None = Field(
        default=None,
        gt=0
    )

    variant_id: int | None = Field(
        default=None,
        gt=0
    )

    custom_name: str | None = Field(
        default=None,
        min_length=1,
        max_length=150
    )

    custom_price: Decimal | None = Field(
        default=None,
        ge=0,
        decimal_places=2
    )

    quantity: int = Field(
        default=1,
        gt=0
    )

    volume_ml: int | None = Field(default=None, gt=0)

    course_number: int | None = Field(
        default=None,
        gt=0
    )

    waiter_comment: str | None = None

    target_station: Literal["kitchen", "bar"] | None = None

    @model_validator(mode="after")
    def validate_item_source(self):
        menu_item_selected = self.menu_item_id is not None
        custom_item_selected = self.custom_name is not None

        if menu_item_selected == custom_item_selected:
            raise ValueError(
                "Specify either menu_item_id or custom_name"
            )

        if menu_item_selected and self.custom_price is not None:
            raise ValueError(
                "custom_price cannot be used with a menu item"
            )

        if custom_item_selected and self.custom_price is None:
            raise ValueError(
                "custom_price is required for a custom item"
            )

        if self.variant_id is not None and not menu_item_selected:
            raise ValueError(
                "A custom item cannot have a menu variant"
            )

        if custom_item_selected and self.target_station is None:
            raise ValueError(
                "target_station is required for a custom item"
            )

        if custom_item_selected and self.volume_ml is not None:
            raise ValueError("Custom items cannot use volume pricing")

        return self


class BillItemResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    menu_item_id: int | None
    variant_id: int | None

    item_name: str
    variant_name: str | None

    unit_price: Decimal
    pricing_mode: str
    volume_ml: int | None
    price_per_50ml: Decimal | None
    quantity: int
    line_total: Decimal

    course_number: int | None
    wait_minutes: int | None

    waiter_comment: str | None
    target_station: str

    created_at: datetime


class BillResponse(BaseModel):
    id: int
    table_id: int
    created_by: int

    status: str
    discount_percent: Decimal
    created_at: datetime

    sent_at: datetime | None = None

    paid_at: datetime | None = None
    paid_by: int | None = None

    items: list[BillItemResponse]

    subtotal: Decimal
    discount_amount: Decimal
    total: Decimal


class BillHistoryResponse(BillResponse):
    table_number: int


class BillItemUpdate(BaseModel):
    quantity: int | None = Field(
        default=None,
        gt=0
    )

    volume_ml: int | None = Field(default=None, gt=0)

    course_number: int | None = Field(
        default=None,
        gt=0
    )

    waiter_comment: str | None = None

    variant_id: int | None = Field(
        default=None,
        gt=0
    )

    @model_validator(mode="after")
    def validate_update(self):
        if not self.model_fields_set:
            raise ValueError(
                "At least one field must be provided"
            )

        for field in ("quantity", "volume_ml"):
            if field in self.model_fields_set and getattr(self, field) is None:
                raise ValueError(f"{field} cannot be null")

        return self
