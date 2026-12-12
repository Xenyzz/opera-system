
from datetime import datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator


class MenuItemCreate(BaseModel):
    name: str = Field(min_length=1, max_length=150)
    description: str | None = None

    price: Decimal = Field(
        ge=0,
        decimal_places=2
    )

    item_type: Literal["kitchen", "bar"]
    category_id: int | None = Field(default=None, gt=0)
    pricing_mode: Literal["fixed", "per_50ml"] = "fixed"
    sort_order: int = Field(default=0, ge=0)

    wait_minutes: int | None = Field(
        default=None,
        ge=0
    )


class MenuItemUpdate(BaseModel):
    name: str | None = Field(
        default=None,
        min_length=1,
        max_length=150
    )

    description: str | None = None

    price: Decimal | None = Field(
        default=None,
        ge=0,
        decimal_places=2
    )

    item_type: Literal["kitchen", "bar"] | None = None
    category_id: int | None = Field(default=None, gt=0)
    pricing_mode: Literal["fixed", "per_50ml"] | None = None
    sort_order: int | None = Field(default=None, ge=0)

    wait_minutes: int | None = Field(
        default=None,
        ge=0
    )

    is_active: bool | None = None

    @model_validator(mode="after")
    def validate_update(self):
        if not self.model_fields_set:
            raise ValueError("At least one field must be provided")

        for field in (
            "name", "price", "item_type", "pricing_mode", "sort_order", "is_active"
        ):
            if field in self.model_fields_set and getattr(self, field) is None:
                raise ValueError(f"{field} cannot be null")

        return self


class MenuVariantCreate(BaseModel):
    name: str = Field(min_length=1, max_length=100)

    price_override: Decimal | None = Field(
        default=None,
        ge=0,
        decimal_places=2
    )


class MenuVariantUpdate(BaseModel):
    name: str | None = Field(
        default=None,
        min_length=1,
        max_length=100
    )

    price_override: Decimal | None = Field(
        default=None,
        ge=0,
        decimal_places=2
    )

    is_active: bool | None = None

    @model_validator(mode="after")
    def validate_update(self):
        if not self.model_fields_set:
            raise ValueError("At least one field must be provided")

        for field in ("name", "is_active"):
            if field in self.model_fields_set and getattr(self, field) is None:
                raise ValueError(f"{field} cannot be null")

        return self


class MenuVariantResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    menu_item_id: int
    name: str
    price_override: Decimal | None
    is_active: bool
    created_at: datetime


class MenuItemResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    description: str | None
    price: Decimal
    item_type: str
    category_id: int | None
    pricing_mode: str
    sort_order: int
    wait_minutes: int | None
    is_active: bool
    created_at: datetime
    updated_at: datetime
    variants: list[MenuVariantResponse] = []


class MenuCategoryResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    slug: str
    name: str
    parent_id: int | None
    sort_order: int
    is_active: bool
    created_at: datetime
