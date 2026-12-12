
from datetime import datetime

from sqlalchemy import (
    BigInteger,
    SmallInteger,
    String,
    DateTime,
    CheckConstraint,
    text
)
from sqlalchemy.orm import Mapped, mapped_column

from database import Base


class RestaurantTable(Base):
    __tablename__ = "restaurant_tables"

    __table_args__ = (
        CheckConstraint(
            "table_number BETWEEN 1 AND 21",
            name="restaurant_tables_table_number_check"
        ),
        CheckConstraint(
            "status IN ('free', 'occupied', 'paid')",
            name="restaurant_tables_status_check"
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        primary_key=True,
        autoincrement=True
    )

    table_number: Mapped[int] = mapped_column(
        SmallInteger,
        unique=True,
        nullable=False
    )

    status: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
        server_default=text("'free'")
    )

    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now()")
    )

    released_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
    )
