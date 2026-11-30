
from datetime import datetime

from sqlalchemy import (
    BigInteger,
    SmallInteger,
    Integer,
    String,
    Text,
    DateTime,
    ForeignKey,
    CheckConstraint,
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
        CheckConstraint(
            "status IN ('new', 'accepted', 'preparing', "
            "'ready', 'completed', 'cancelled')",
            name="production_orders_status_check"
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

    status: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
        server_default=text("'new'")
    )

    created_by: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False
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

    accepted_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True
    )

    ready_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True
    )

    completed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True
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
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        primary_key=True,
        autoincrement=True
    )

    production_order_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey(
            "production_orders.id",
            ondelete="RESTRICT"
        ),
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

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now()")
    )
