
from datetime import datetime
from decimal import Decimal

from sqlalchemy import (
    BigInteger,
    Boolean,
    SmallInteger,
    Integer,
    String,
    Text,
    Numeric,
    DateTime,
    ForeignKey,
    CheckConstraint,
    text
)
from sqlalchemy.orm import Mapped, mapped_column

from database import Base


class Bill(Base):
    __tablename__ = "bills"

    __table_args__ = (
        CheckConstraint(
            "status IN ('open', 'paid', 'cancelled')",
            name="bills_status_check"
        ),
        CheckConstraint(
            "discount_percent >= 0 AND discount_percent <= 100",
            name="bills_discount_percent_check"
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        primary_key=True,
        autoincrement=True
    )

    table_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey(
            "restaurant_tables.id",
            ondelete="RESTRICT"
        ),
        nullable=False
    )

    created_by: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False
    )

    status: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
        server_default=text("'open'")
    )

    discount_percent: Mapped[Decimal] = mapped_column(
        Numeric(5, 2),
        nullable=False,
        server_default=text("0")
    )

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now()")
    )

    sent_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True
    )

    paid_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True
    )

    paid_by: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=True
    )


class BillItem(Base):
    __tablename__ = "bill_items"

    is_deleted: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("false")
    )

    __table_args__ = (
        CheckConstraint(
            "unit_price >= 0",
            name="bill_items_unit_price_check"
        ),
        CheckConstraint(
            "quantity > 0",
            name="bill_items_quantity_check"
        ),
        CheckConstraint(
            "course_number IS NULL OR course_number > 0",
            name="bill_items_course_number_check"
        ),
        CheckConstraint(
            "wait_minutes IS NULL OR wait_minutes >= 0",
            name="bill_items_wait_minutes_check"
        ),
        CheckConstraint(
            "target_station IN ('kitchen', 'bar')",
            name="bill_items_target_station_check"
        ),
        CheckConstraint(
            "menu_item_id IS NOT NULL OR variant_id IS NULL",
            name="bill_items_variant_check"
        ),
        CheckConstraint(
            "pricing_mode IN ('fixed', 'per_50ml')",
            name="bill_items_pricing_mode_check"
        ),
        CheckConstraint(
            "(pricing_mode = 'fixed' AND volume_ml IS NULL AND price_per_50ml IS NULL) "
            "OR (pricing_mode = 'per_50ml' AND volume_ml IS NOT NULL AND volume_ml > 0 "
            "AND price_per_50ml IS NOT NULL AND price_per_50ml >= 0)",
            name="bill_items_volume_price_check"
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        primary_key=True,
        autoincrement=True
    )

    bill_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("bills.id", ondelete="RESTRICT"),
        nullable=False
    )

    menu_item_id: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("menu_items.id", ondelete="SET NULL"),
        nullable=True
    )

    variant_id: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("menu_variants.id", ondelete="SET NULL"),
        nullable=True
    )

    added_by: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False
    )

    item_name: Mapped[str] = mapped_column(
        String(150),
        nullable=False
    )

    variant_name: Mapped[str | None] = mapped_column(
        String(100),
        nullable=True
    )

    unit_price: Mapped[Decimal] = mapped_column(
        Numeric(10, 2),
        nullable=False
    )

    pricing_mode: Mapped[str] = mapped_column(
        String(20), nullable=False, server_default=text("'fixed'")
    )

    volume_ml: Mapped[int | None] = mapped_column(Integer, nullable=True)

    price_per_50ml: Mapped[Decimal | None] = mapped_column(
        Numeric(10, 2), nullable=True
    )

    quantity: Mapped[int] = mapped_column(
        Integer,
        nullable=False
    )

    course_number: Mapped[int | None] = mapped_column(
        SmallInteger,
        nullable=True
    )

    wait_minutes: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True
    )

    waiter_comment: Mapped[str | None] = mapped_column(
        Text,
        nullable=True
    )

    target_station: Mapped[str] = mapped_column(
        String(20),
        nullable=False
    )

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now()")
    )
