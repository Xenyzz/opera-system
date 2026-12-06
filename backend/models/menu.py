
from datetime import datetime
from decimal import Decimal

from sqlalchemy import (
    BigInteger,
    Integer,
    String,
    Text,
    Boolean,
    Numeric,
    DateTime,
    ForeignKey,
    CheckConstraint,
    UniqueConstraint,
    text
)
from sqlalchemy.orm import Mapped, mapped_column

from database import Base


class MenuItem(Base):
    __tablename__ = "menu_items"

    __table_args__ = (
        CheckConstraint(
            "price >= 0",
            name="menu_items_price_check"
        ),
        CheckConstraint(
            "item_type IN ('kitchen', 'bar')",
            name="menu_items_item_type_check"
        ),
        CheckConstraint(
            "wait_minutes IS NULL OR wait_minutes >= 0",
            name="menu_items_wait_minutes_check"
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        primary_key=True,
        autoincrement=True
    )

    name: Mapped[str] = mapped_column(
        String(150),
        nullable=False
    )

    description: Mapped[str | None] = mapped_column(
        Text,
        nullable=True
    )

    price: Mapped[Decimal] = mapped_column(
        Numeric(10, 2),
        nullable=False
    )

    item_type: Mapped[str] = mapped_column(
        String(20),
        nullable=False
    )

    wait_minutes: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True
    )

    is_active: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("true")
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


class MenuVariant(Base):
    __tablename__ = "menu_variants"

    __table_args__ = (
        UniqueConstraint(
            "menu_item_id",
            "name",
            name="menu_variants_menu_item_id_name_key"
        ),
        CheckConstraint(
            "price_override IS NULL OR price_override >= 0",
            name="menu_variants_price_override_check"
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        primary_key=True,
        autoincrement=True
    )

    menu_item_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("menu_items.id", ondelete="CASCADE"),
        nullable=False
    )

    name: Mapped[str] = mapped_column(
        String(100),
        nullable=False
    )

    price_override: Mapped[Decimal | None] = mapped_column(
        Numeric(10, 2),
        nullable=True
    )

    is_active: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("true")
    )

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now()")
    )
