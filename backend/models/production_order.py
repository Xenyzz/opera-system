
from datetime import datetime

from sqlalchemy import (
    BigInteger,
    SmallInteger,
    Integer,
    String,
    Text,
    Boolean,
    DateTime,
    ForeignKey,
    CheckConstraint,
    UniqueConstraint,
    text
)
from sqlalchemy.orm import Mapped, mapped_column

from database import Base


class ProductionOrder(Base):
    __tablename__ = "production_orders"

    __table_args__ = (
        CheckConstraint(
            "order_type IN ('kitchen', 'bar')",
            name="production_orders_order_type_check"
        ),
        UniqueConstraint(
            "bill_id",
            "order_type",
            name="production_orders_bill_station_key"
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

    order_type: Mapped[str] = mapped_column(
        String(20),
        nullable=False
    )

    created_by: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False
    )

    # Подразделение может скрыть весь заказ только у себя.
    is_hidden: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("false")
    )

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now()")
    )

    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now()")
    )


class OrderItem(Base):
    __tablename__ = "order_items"

    __table_args__ = (
        CheckConstraint(
            "quantity > 0",
            name="order_items_quantity_check"
        ),
        CheckConstraint(
            "course_number IS NULL OR course_number > 0",
            name="order_items_course_number_check"
        ),
        CheckConstraint(
            "wait_minutes IS NULL OR wait_minutes >= 0",
            name="order_items_wait_minutes_check"
        ),
        UniqueConstraint(
            "bill_item_id",
            name="order_items_bill_item_id_key"
        ),
        CheckConstraint(
            "pricing_mode IN ('fixed', 'per_50ml')",
            name="order_items_pricing_mode_check"
        ),
        CheckConstraint(
            "(pricing_mode = 'fixed' AND volume_ml IS NULL) "
            "OR (pricing_mode = 'per_50ml' AND volume_ml IS NOT NULL AND volume_ml > 0)",
            name="order_items_volume_check"
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        primary_key=True,
        autoincrement=True
    )

    production_order_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("production_orders.id", ondelete="RESTRICT"),
        nullable=False
    )

    bill_item_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("bill_items.id", ondelete="RESTRICT"),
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

    quantity: Mapped[int] = mapped_column(
        Integer,
        nullable=False
    )

    pricing_mode: Mapped[str] = mapped_column(
        String(20), nullable=False, server_default=text("'fixed'")
    )

    volume_ml: Mapped[int | None] = mapped_column(Integer, nullable=True)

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

    # Локальное скрытие позиции кухней или баром.
    is_hidden: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("false")
    )

    # Отмена позиции официантом при повторной отправке.
    # Это не статус приготовления.
    is_cancelled: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("false")
    )

    is_ready: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("false")
    )

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now()")
    )
