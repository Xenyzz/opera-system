from datetime import datetime, timezone
from decimal import Decimal, ROUND_HALF_UP

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy.orm import Session
from sqlalchemy import func, or_

from database import get_db

from models.bill import Bill, BillItem
from models.production_order import OrderItem, ProductionOrder
from models.restaurant_table import RestaurantTable
from models.menu import MenuItem, MenuVariant
from models.user import User

from routers.auth import require_roles

from schemas.bill import (
    BillCreate,
    BillItemCreate,
    BillResponse,
    BillHistoryResponse,
    BillItemResponse,
    BillItemUpdate,
    BillDiscountUpdate
)


router = APIRouter(
    prefix="/bills",
    tags=["Bills"]
)


CENT = Decimal("0.01")
WHOLE_CURRENCY_UNIT = Decimal("1")


def calculate_item_total(item: BillItem) -> Decimal:
    if item.pricing_mode == "per_50ml":
        unit_rate = item.price_per_50ml * Decimal(item.volume_ml) / Decimal("50")
        total = unit_rate * item.quantity
    else:
        total = item.unit_price * item.quantity
    return total.quantize(CENT, rounding=ROUND_HALF_UP)


def price_for_volume(price_per_50ml: Decimal, volume_ml: int) -> Decimal:
    return (
        price_per_50ml * Decimal(volume_ml) / Decimal("50")
    ).quantize(CENT, rounding=ROUND_HALF_UP)


# ==========================================
# РАСЧЁТ СУММЫ ЧЕКА
# ==========================================

def calculate_bill(
    bill: Bill,
    items: list[BillItem]
):
    subtotal = sum(
        (
            calculate_item_total(item)
            for item in items
        ),
        Decimal("0.00")
    ).quantize(
        CENT,
        rounding=ROUND_HALF_UP
    )

    discount_amount = (
        subtotal
        * bill.discount_percent
        / Decimal("100")
    ).quantize(
        WHOLE_CURRENCY_UNIT,
        rounding=ROUND_HALF_UP
    )

    total = (
        subtotal - discount_amount
    ).quantize(
        CENT,
        rounding=ROUND_HALF_UP
    )

    return subtotal, discount_amount, total


# ==========================================
# ПОДГОТОВКА ЧЕКА ДЛЯ ОТВЕТА API
# ==========================================

def serialize_bill(
    db: Session,
    bill: Bill
):
    items = (
        db.query(BillItem)
        .filter(
            BillItem.bill_id == bill.id,
            BillItem.is_deleted.is_(False)
        )
        .order_by(BillItem.id)
        .all()
    )

    subtotal, discount_amount, total = calculate_bill(
        bill,
        items
    )

    return {
        "id": bill.id,
        "table_id": bill.table_id,
        "created_by": bill.created_by,
        "status": bill.status,
        "discount_percent": bill.discount_percent,
        "created_at": bill.created_at,
        "sent_at": bill.sent_at,
        "paid_at": bill.paid_at,
        "paid_by": bill.paid_by,
        "items": [
            {
                **{
                    column.name: getattr(item, column.name)
                    for column in BillItem.__table__.columns
                },
                "line_total": calculate_item_total(item),
            }
            for item in items
        ],
        "subtotal": subtotal,
        "discount_amount": discount_amount,
        "total": total
    }


# ==========================================
# ОБНОВЛЕНИЕ СТАТУСА СТОЛА
# ==========================================

def refresh_table_status(
    db: Session,
    table_id: int
):
    table = (
        db.query(RestaurantTable)
        .filter(
            RestaurantTable.id == table_id
        )
        .with_for_update()
        .first()
    )

    if table is None:
        raise HTTPException(
            status_code=404,
            detail="Table not found"
        )

    bill_statuses = (
        db.query(Bill.status)
        .filter(
            Bill.table_id == table_id
        )
        .all()
    )

    statuses = {
        row[0]
        for row in bill_statuses
    }

    if "open" in statuses:
        new_status = "occupied"
    elif "paid" in statuses:
        new_status = "paid"
    else:
        new_status = "free"

    if table.status != new_status:
        table.status = new_status
        table.updated_at = func.now()


# ==========================================
# СОЗДАНИЕ ЧЕКА
# ==========================================

@router.post(
    "",
    response_model=BillResponse,
    status_code=status.HTTP_201_CREATED
)
def create_bill(
    data: BillCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("waiter")
    )
):
    table = (
        db.query(RestaurantTable)
        .filter(
            RestaurantTable.id == data.table_id
        )
        .first()
    )

    if table is None:
        raise HTTPException(
            status_code=404,
            detail="Table not found"
        )

    bill = Bill(
        table_id=table.id,
        created_by=current_user.id,
        discount_percent=data.discount_percent,
        status="open"
    )

    try:
        db.add(bill)

        if table.status != "occupied":
            table.status = "occupied"
            table.updated_at = func.now()

        db.commit()
        db.refresh(bill)

    except Exception:
        db.rollback()

        raise HTTPException(
            status_code=500,
            detail="Could not create bill"
        )

    return serialize_bill(db, bill)


# ==========================================
# ПОЛУЧЕНИЕ ВСЕХ ЧЕКОВ СТОЛА
# ==========================================

@router.get(
    "/table/{table_id}",
    response_model=list[BillResponse]
)
def get_table_bills(
    table_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("admin", "waiter")
    )
):
    table = (
        db.query(RestaurantTable)
        .filter(
            RestaurantTable.id == table_id
        )
        .first()
    )

    if table is None:
        raise HTTPException(
            status_code=404,
            detail="Table not found"
        )

    query = db.query(Bill).filter(
        Bill.table_id == table_id,
        Bill.status != "cancelled",
    )
    if table.released_at is not None:
        query = query.filter(
            or_(
                Bill.status != "paid",
                Bill.created_at > table.released_at,
            )
        )
    bills = query.order_by(Bill.created_at.desc()).all()

    return [
        serialize_bill(db, bill)
        for bill in bills
    ]


@router.get(
    "/history",
    response_model=list[BillHistoryResponse],
)
def get_bill_history(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("admin", "waiter")),
):
    records = (
        db.query(Bill, RestaurantTable.table_number)
        .join(RestaurantTable, Bill.table_id == RestaurantTable.id)
        .filter(Bill.status == "paid")
        .order_by(Bill.paid_at.desc(), Bill.id.desc())
        .all()
    )
    return [
        {
            **serialize_bill(db, bill),
            "table_number": table_number,
        }
        for bill, table_number in records
    ]


# ==========================================
# ПОЛУЧЕНИЕ ОДНОГО ЧЕКА
# ==========================================

@router.get(
    "/{bill_id}",
    response_model=BillResponse
)
def get_bill(
    bill_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("admin", "waiter")
    )
):
    bill = (
        db.query(Bill)
        .filter(
            Bill.id == bill_id
        )
        .first()
    )

    if bill is None:
        raise HTTPException(
            status_code=404,
            detail="Bill not found"
        )

    return serialize_bill(db, bill)


# ==========================================
# УДАЛЕНИЕ ПУСТОГО ЧЕКА
# ==========================================

@router.delete(
    "/{bill_id}",
    status_code=status.HTTP_204_NO_CONTENT
)
def delete_empty_bill(
    bill_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("waiter")
    )
):
    bill = (
        db.query(Bill)
        .filter(Bill.id == bill_id)
        .with_for_update()
        .first()
    )

    if bill is None:
        raise HTTPException(status_code=404, detail="Bill not found")

    if bill.status != "open":
        raise HTTPException(
            status_code=400,
            detail="Only open bills can be deleted"
        )

    active_item_count = (
        db.query(BillItem)
        .filter(
            BillItem.bill_id == bill.id,
            BillItem.is_deleted.is_(False)
        )
        .count()
    )
    if active_item_count > 0:
        raise HTTPException(
            status_code=400,
            detail="Cannot delete a bill that has items"
        )

    try:
        table_id = bill.table_id
        has_item_history = db.query(BillItem.id).filter(
            BillItem.bill_id == bill.id
        ).first() is not None
        has_production_history = db.query(ProductionOrder.id).filter(
            ProductionOrder.bill_id == bill.id
        ).first() is not None

        if has_item_history or has_production_history:
            # Keep rows referenced by RESTRICT foreign keys and preserve the
            # audit trail. This mirrors the cancellation state used by the
            # production sync endpoint when a waiter deletes a sent item.
            production_rows = (
                db.query(OrderItem, ProductionOrder)
                .join(
                    ProductionOrder,
                    OrderItem.production_order_id == ProductionOrder.id
                )
                .filter(ProductionOrder.bill_id == bill.id)
                .with_for_update()
                .all()
            )
            now = datetime.now(timezone.utc)
            for production_item, production_order in production_rows:
                if not production_item.is_cancelled:
                    production_item.is_cancelled = True
                    production_item.is_hidden = False
                    production_order.is_hidden = False
                    production_order.updated_at = now
            bill.status = "cancelled"
        else:
            db.delete(bill)

        db.flush()
        refresh_table_status(db, table_id)
        db.commit()
    except HTTPException:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise HTTPException(status_code=500, detail="Could not delete bill")

    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ==========================================
# ДОБАВЛЕНИЕ ПОЗИЦИИ В ЧЕК
# ==========================================

@router.post(
    "/{bill_id}/items",
    response_model=BillResponse,
    status_code=status.HTTP_201_CREATED
)
def add_bill_item(
    bill_id: int,
    data: BillItemCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("waiter")
    )
):
    bill = (
        db.query(Bill)
        .filter(
            Bill.id == bill_id
        )
        .with_for_update()
        .first()
    )

    if bill is None:
        raise HTTPException(
            status_code=404,
            detail="Bill not found"
        )

    if bill.status != "open":
        raise HTTPException(
            status_code=400,
            detail="Cannot modify a bill that is not open"
        )

    # --------------------------------------
    # ПОЗИЦИЯ ИЗ МЕНЮ
    # --------------------------------------

    if data.menu_item_id is not None:

        menu_item = (
            db.query(MenuItem)
            .filter(
                MenuItem.id == data.menu_item_id,
                MenuItem.is_active.is_(True)
            )
            .first()
        )

        if menu_item is None:
            raise HTTPException(
                status_code=404,
                detail="Menu item not found or inactive"
            )

        item_name = menu_item.name
        target_station = menu_item.item_type
        unit_price = menu_item.price
        pricing_mode = menu_item.pricing_mode
        volume_ml = data.volume_ml
        price_per_50ml = None

        if pricing_mode == "per_50ml":
            if volume_ml is None:
                raise HTTPException(
                    status_code=422,
                    detail="volume_ml is required for this menu item"
                )
            price_per_50ml = menu_item.price
            unit_price = price_for_volume(price_per_50ml, volume_ml)
        elif volume_ml is not None:
            raise HTTPException(
                status_code=422,
                detail="volume_ml is only allowed for volume-priced menu items"
            )

        wait_minutes = menu_item.wait_minutes

        variant_name = None
        variant_id = None

        if data.variant_id is not None:

            variant = (
                db.query(MenuVariant)
                .filter(
                    MenuVariant.id == data.variant_id,
                    MenuVariant.menu_item_id == menu_item.id,
                    MenuVariant.is_active.is_(True)
                )
                .first()
            )

            if variant is None:
                raise HTTPException(
                    status_code=404,
                    detail="Variant not found or inactive"
                )

            variant_id = variant.id
            variant_name = variant.name

            if variant.price_override is not None:
                if pricing_mode == "per_50ml":
                    price_per_50ml = variant.price_override
                    unit_price = price_for_volume(price_per_50ml, volume_ml)
                else:
                    unit_price = variant.price_override

        menu_item_id = menu_item.id

    # --------------------------------------
    # РУЧНАЯ ПОЗИЦИЯ
    # --------------------------------------

    else:

        item_name = data.custom_name.strip()
        target_station = data.target_station
        unit_price = data.custom_price
        pricing_mode = "fixed"
        volume_ml = None
        price_per_50ml = None

        wait_minutes = None

        variant_name = None
        variant_id = None
        menu_item_id = None

        if not item_name:
            raise HTTPException(
                status_code=422,
                detail="Custom item name cannot be empty"
            )

    # --------------------------------------
    # СОЗДАНИЕ ПОЗИЦИИ
    # --------------------------------------

    item = BillItem(
        bill_id=bill.id,
        menu_item_id=menu_item_id,
        variant_id=variant_id,
        added_by=current_user.id,
        item_name=item_name,
        variant_name=variant_name,
        unit_price=unit_price,
        pricing_mode=pricing_mode,
        volume_ml=volume_ml,
        price_per_50ml=price_per_50ml,
        quantity=data.quantity,
        course_number=data.course_number,
        wait_minutes=wait_minutes,
        waiter_comment=data.waiter_comment,
        target_station=target_station
    )

    try:
        db.add(item)

        db.commit()
        db.refresh(item)

    except Exception:
        db.rollback()

        raise HTTPException(
            status_code=500,
            detail="Could not add item to bill"
        )

    return serialize_bill(db, bill)


# ==========================================
# ИЗМЕНЕНИЕ ПОЗИЦИИ В ЧЕКЕ
# ==========================================

@router.patch(
    "/{bill_id}/items/{item_id}",
    response_model=BillResponse
)
def update_bill_item(
    bill_id: int,
    item_id: int,
    data: BillItemUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("waiter")
    )
):
    bill = (
        db.query(Bill)
        .filter(
            Bill.id == bill_id
        )
        .with_for_update()
        .first()
    )

    if bill is None:
        raise HTTPException(
            status_code=404,
            detail="Bill not found"
        )

    if bill.status != "open":
        raise HTTPException(
            status_code=400,
            detail="Cannot modify a bill that is not open"
        )

    item = (
        db.query(BillItem)
        .filter(
            BillItem.id == item_id,
            BillItem.bill_id == bill_id,
            BillItem.is_deleted.is_(False)
        )
        .with_for_update()
        .first()
    )

    if item is None:
        raise HTTPException(
            status_code=404,
            detail="Bill item not found"
        )

    try:
        update_data = data.model_dump(
            exclude_unset=True
        )

        if "quantity" in update_data:
            item.quantity = update_data["quantity"]

        if "volume_ml" in update_data:
            if item.pricing_mode != "per_50ml":
                raise HTTPException(
                    status_code=400,
                    detail="Only volume-priced items can change volume"
                )
            item.volume_ml = update_data["volume_ml"]
            item.unit_price = price_for_volume(
                item.price_per_50ml,
                item.volume_ml
            )

        if "course_number" in update_data:
            item.course_number = update_data["course_number"]

        if "waiter_comment" in update_data:
            item.waiter_comment = update_data["waiter_comment"]

        if "variant_id" in update_data:

            new_variant_id = update_data["variant_id"]

            if item.menu_item_id is None:
                if new_variant_id is not None:
                    raise HTTPException(
                        status_code=400,
                        detail="Custom items cannot have variants"
                    )

            else:
                menu_item = (
                    db.query(MenuItem)
                    .filter(
                        MenuItem.id == item.menu_item_id
                    )
                    .first()
                )

                if menu_item is None:
                    raise HTTPException(
                        status_code=404,
                        detail="Original menu item not found"
                    )

                if new_variant_id is None:

                    item.variant_id = None
                    item.variant_name = None
                    if item.pricing_mode == "per_50ml":
                        item.price_per_50ml = menu_item.price
                        item.unit_price = price_for_volume(
                            item.price_per_50ml,
                            item.volume_ml
                        )
                    else:
                        item.unit_price = menu_item.price

                else:

                    variant = (
                        db.query(MenuVariant)
                        .filter(
                            MenuVariant.id == new_variant_id,
                            MenuVariant.menu_item_id == menu_item.id,
                            MenuVariant.is_active.is_(True)
                        )
                        .first()
                    )

                    if variant is None:
                        raise HTTPException(
                            status_code=404,
                            detail="Variant not found or inactive"
                        )

                    item.variant_id = variant.id
                    item.variant_name = variant.name

                    if variant.price_override is not None:
                        if item.pricing_mode == "per_50ml":
                            item.price_per_50ml = variant.price_override
                            item.unit_price = price_for_volume(
                                item.price_per_50ml,
                                item.volume_ml
                            )
                        else:
                            item.unit_price = variant.price_override
                    else:
                        if item.pricing_mode == "per_50ml":
                            item.price_per_50ml = menu_item.price
                            item.unit_price = price_for_volume(
                                item.price_per_50ml,
                                item.volume_ml
                            )
                        else:
                            item.unit_price = menu_item.price

        db.commit()
        db.refresh(item)

    except HTTPException:
        db.rollback()
        raise

    except Exception:
        db.rollback()

        raise HTTPException(
            status_code=500,
            detail="Could not update bill item"
        )

    return serialize_bill(db, bill)


# ==========================================
# УДАЛЕНИЕ ПОЗИЦИИ ИЗ ЧЕКА
# ==========================================

@router.delete(
    "/{bill_id}/items/{item_id}",
    response_model=BillResponse
)
def delete_bill_item(
    bill_id: int,
    item_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("waiter")
    )
):
    bill = (
        db.query(Bill)
        .filter(
            Bill.id == bill_id
        )
        .with_for_update()
        .first()
    )

    if bill is None:
        raise HTTPException(
            status_code=404,
            detail="Bill not found"
        )

    if bill.status != "open":
        raise HTTPException(
            status_code=400,
            detail="Cannot modify a bill that is not open"
        )

    item = (
        db.query(BillItem)
        .filter(
            BillItem.id == item_id,
            BillItem.bill_id == bill_id,
            BillItem.is_deleted.is_(False)
        )
        .with_for_update()
        .first()
    )

    if item is None:
        raise HTTPException(
            status_code=404,
            detail="Bill item not found"
        )

    try:
        item.is_deleted = True

        db.commit()

    except Exception:
        db.rollback()

        raise HTTPException(
            status_code=500,
            detail="Could not delete bill item"
        )

    return serialize_bill(db, bill)


# ==========================================
# ИЗМЕНЕНИЕ СКИДКИ
# ==========================================

@router.patch(
    "/{bill_id}/discount",
    response_model=BillResponse
)
def update_bill_discount(
    bill_id: int,
    data: BillDiscountUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("admin", "waiter")
    )
):
    bill = (
        db.query(Bill)
        .filter(
            Bill.id == bill_id
        )
        .with_for_update()
        .first()
    )

    if bill is None:
        raise HTTPException(
            status_code=404,
            detail="Bill not found"
        )

    if bill.status != "open":
        raise HTTPException(
            status_code=400,
            detail="Cannot change discount of a bill that is not open"
        )

    try:
        # Новое значение полностью заменяет старое.
        bill.discount_percent = data.discount_percent

        db.commit()
        db.refresh(bill)

    except Exception:
        db.rollback()

        raise HTTPException(
            status_code=500,
            detail="Could not update bill discount"
        )

    return serialize_bill(db, bill)


# ==========================================
# ОПЛАТА ЧЕКА
# ==========================================

@router.patch(
    "/{bill_id}/pay",
    response_model=BillResponse
)
def pay_bill(
    bill_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("admin", "waiter")
    )
):
    bill = (
        db.query(Bill)
        .filter(
            Bill.id == bill_id
        )
        .with_for_update()
        .first()
    )

    if bill is None:
        raise HTTPException(
            status_code=404,
            detail="Bill not found"
        )

    if bill.status != "open":
        raise HTTPException(
            status_code=400,
            detail="Bill is not open or has already been paid"
        )

    # Нельзя оплачивать чек, в котором нет активных позиций.
    active_items_count = (
        db.query(BillItem)
        .filter(
            BillItem.bill_id == bill.id,
            BillItem.is_deleted.is_(False)
        )
        .count()
    )

    if active_items_count == 0:
        raise HTTPException(
            status_code=400,
            detail="Cannot pay an empty bill"
        )

    try:
        bill.status = "paid"
        bill.paid_at = func.now()
        bill.paid_by = current_user.id

        # Сначала применяем статус чека в транзакции,
        # затем пересчитываем статус всего стола.
        db.flush()

        refresh_table_status(
            db,
            bill.table_id
        )

        db.commit()
        db.refresh(bill)

    except HTTPException:
        db.rollback()
        raise

    except Exception:
        db.rollback()

        raise HTTPException(
            status_code=500,
            detail="Could not pay bill"
        )

    return serialize_bill(db, bill)
