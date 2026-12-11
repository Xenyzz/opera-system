from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from database import get_db
from models.bill import Bill, BillItem
from models.production_order import ProductionOrder, OrderItem
from models.restaurant_table import RestaurantTable
from models.user import User

from routers.auth import require_roles
from schemas.production_order import (
    ProductionItemReadyUpdate,
    ProductionOrderResponse,
    ProductionSyncResponse
)


router = APIRouter(
    prefix="/production",
    tags=["Production"]
)


STATIONS = ("kitchen", "bar")


def item_snapshot_matches(
    production_item: OrderItem,
    bill_item: BillItem
) -> bool:
    return (
        production_item.item_name == bill_item.item_name
        and production_item.variant_name == bill_item.variant_name
        and production_item.quantity == bill_item.quantity
        and production_item.pricing_mode == bill_item.pricing_mode
        and production_item.volume_ml == bill_item.volume_ml
        and production_item.course_number == bill_item.course_number
        and production_item.wait_minutes == bill_item.wait_minutes
        and production_item.waiter_comment == bill_item.waiter_comment
    )


def copy_bill_item(
    production_item: OrderItem,
    bill_item: BillItem
):
    production_item.item_name = bill_item.item_name
    production_item.variant_name = bill_item.variant_name
    production_item.quantity = bill_item.quantity
    production_item.pricing_mode = bill_item.pricing_mode
    production_item.volume_ml = bill_item.volume_ml
    production_item.course_number = bill_item.course_number
    production_item.wait_minutes = bill_item.wait_minutes
    production_item.waiter_comment = bill_item.waiter_comment


def serialize_production_order(
    production_order: ProductionOrder,
    table: RestaurantTable,
    items: list[OrderItem]
):
    return {
        "id": production_order.id,
        "bill_id": production_order.bill_id,
        "table_number": table.table_number,
        "order_type": production_order.order_type,
        "created_at": production_order.created_at,
        "updated_at": production_order.updated_at,
        "items": items
    }


@router.post(
    "/bills/{bill_id}/send",
    response_model=ProductionSyncResponse
)
def send_bill_to_production(
    bill_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("waiter"))
):
    """
    Первая отправка или повторная синхронизация чека.

    Новые позиции создаются.
    Изменённые позиции обновляются.
    Удалённые позиции отменяются.
    Неизменённые позиции не затрагиваются.
    """

    bill = (
        db.query(Bill)
        .filter(Bill.id == bill_id)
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
            detail="Cannot send a bill that is not open"
        )

    bill_items = (
        db.query(BillItem)
        .filter(BillItem.bill_id == bill_id)
        .order_by(BillItem.id)
        .all()
    )

    production_orders = (
        db.query(ProductionOrder)
        .filter(ProductionOrder.bill_id == bill_id)
        .all()
    )

    orders_by_station = {
        order.order_type: order
        for order in production_orders
    }

    production_items = (
        db.query(OrderItem)
        .join(
            ProductionOrder,
            OrderItem.production_order_id == ProductionOrder.id
        )
        .filter(ProductionOrder.bill_id == bill_id)
        .all()
    )

    production_items_by_bill_item = {
        item.bill_item_id: item
        for item in production_items
    }

    result = {
        station: {
            "created": 0,
            "updated": 0,
            "cancelled": 0
        }
        for station in STATIONS
    }

    now = datetime.now(timezone.utc)

    try:
        # --------------------------------------------------
        # 1. Обрабатываем уже отправленные позиции.
        # --------------------------------------------------

        bill_items_by_id = {
            item.id: item
            for item in bill_items
        }

        for production_item in production_items:
            bill_item = bill_items_by_id.get(
                production_item.bill_item_id
            )

            production_order = next(
                (
                    order
                    for order in production_orders
                    if order.id == production_item.production_order_id
                ),
                None
            )

            if production_order is None:
                continue

            # Позиция удалена официантом или перенесена
            # в другое подразделение.
            if (
                bill_item is None
                or bill_item.is_deleted
                or bill_item.target_station != production_order.order_type
            ):
                if not production_item.is_cancelled:
                    production_item.is_cancelled = True
                    production_item.is_hidden = False

                    result[production_order.order_type]["cancelled"] += 1
                    production_order.updated_at = now

        # --------------------------------------------------
        # 2. Создаём заказы для нужных подразделений.
        # --------------------------------------------------

        active_bill_items = [
            item
            for item in bill_items
            if not item.is_deleted
        ]

        for station in STATIONS:
            station_items = [
                item
                for item in active_bill_items
                if item.target_station == station
            ]

            if not station_items:
                continue

            production_order = orders_by_station.get(station)
            production_order_created = False

            if production_order is None:
                production_order = ProductionOrder(
                    bill_id=bill.id,
                    order_type=station,
                    created_by=current_user.id,
                    is_hidden=False
                )

                db.add(production_order)
                db.flush()
                production_order_created = True

                orders_by_station[station] = production_order

            station_changed = False

            # --------------------------------------------------
            # 3. Синхронизируем позиции.
            # --------------------------------------------------

            for bill_item in station_items:
                production_item = production_items_by_bill_item.get(
                    bill_item.id
                )

                # Новая позиция.
                if production_item is None:
                    production_item = OrderItem(
                        production_order_id=production_order.id,
                        bill_item_id=bill_item.id,
                        item_name=bill_item.item_name,
                        variant_name=bill_item.variant_name,
                        quantity=bill_item.quantity,
                        pricing_mode=bill_item.pricing_mode,
                        volume_ml=bill_item.volume_ml,
                        course_number=bill_item.course_number,
                        wait_minutes=bill_item.wait_minutes,
                        waiter_comment=bill_item.waiter_comment,
                        is_hidden=False,
                        is_cancelled=False
                    )

                    db.add(production_item)

                    production_items_by_bill_item[
                        bill_item.id
                    ] = production_item

                    result[station]["created"] += 1
                    station_changed = True
                    continue

                # Проверяем, изменились ли данные позиции.
                changed = (
                    not item_snapshot_matches(
                        production_item,
                        bill_item
                    )
                    or production_item.is_cancelled
                    or production_item.production_order_id != production_order.id
                )

                if changed:
                    production_item.production_order_id = production_order.id

                    copy_bill_item(
                        production_item,
                        bill_item
                    )

                    production_item.is_cancelled = False
                    production_item.is_ready = False

                    # Изменённая позиция снова появляется
                    # у соответствующего подразделения.
                    production_item.is_hidden = False

                    result[station]["updated"] += 1
                    station_changed = True

            # Если были изменения, показываем заказ снова.
            if station_changed:
                production_order.is_hidden = False
                if not production_order_created:
                    production_order.updated_at = now

        # Время первой отправки фиксируется один раз.
        # Повторные синхронизации sent_at не перезаписывают.
        if active_bill_items and bill.sent_at is None:
            bill.sent_at = now

        db.commit()

    except Exception:
        db.rollback()
        raise

    stations_result = [
        {
            "order_type": station,
            "created": result[station]["created"],
            "updated": result[station]["updated"],
            "cancelled": result[station]["cancelled"]
        }
        for station in STATIONS
    ]

    total_changes = sum(
        item["created"] + item["updated"] + item["cancelled"]
        for item in stations_result
    )

    return {
        "bill_id": bill.id,
        "message": (
            "Production orders synchronized"
            if total_changes
            else "No changes to send"
        ),
        "stations": stations_result
    }


@router.get(
    "/orders",
    response_model=list[ProductionOrderResponse]
)
def get_production_orders(
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("kitchen", "bar")
    )
):
    """
    Кухня видит только кухонные заказы.
    Бар видит только заказы бара.
    """

    station = current_user.role

    orders = (
        db.query(ProductionOrder, Bill, RestaurantTable)
        .join(Bill, ProductionOrder.bill_id == Bill.id)
        .join(RestaurantTable, Bill.table_id == RestaurantTable.id)
        .filter(
            ProductionOrder.order_type == station,
            ProductionOrder.is_hidden.is_(False)
        )
        .order_by(ProductionOrder.created_at)
        .all()
    )

    response = []

    for production_order, bill, table in orders:
        items = (
            db.query(OrderItem)
            .filter(
                OrderItem.production_order_id == production_order.id,
                OrderItem.is_hidden.is_(False),
                OrderItem.is_cancelled.is_(False)
            )
            .order_by(
                OrderItem.course_number.nullsfirst(),
                OrderItem.created_at
            )
            .all()
        )

        # Не показываем пустые заказы.
        if not items or all(item.is_ready for item in items):
            continue

        response.append(serialize_production_order(production_order, table, items))

    return response


@router.get(
    "/history",
    response_model=list[ProductionOrderResponse]
)
def get_production_history(
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("kitchen", "bar")
    )
):
    station = current_user.role
    orders = (
        db.query(ProductionOrder, RestaurantTable)
        .join(Bill, ProductionOrder.bill_id == Bill.id)
        .join(RestaurantTable, Bill.table_id == RestaurantTable.id)
        .filter(
            ProductionOrder.order_type == station,
            ProductionOrder.is_hidden.is_(False)
        )
        .order_by(ProductionOrder.created_at.desc())
        .all()
    )

    response = []
    for production_order, table in orders:
        items = (
            db.query(OrderItem)
            .filter(
                OrderItem.production_order_id == production_order.id,
                OrderItem.is_cancelled.is_(False)
            )
            .order_by(
                OrderItem.course_number.nullsfirst(),
                OrderItem.created_at
            )
            .all()
        )
        if not items or not all(item.is_ready for item in items):
            continue
        response.append(serialize_production_order(production_order, table, items))

    return response


@router.patch(
    "/orders/{order_id}/items/{item_id}/ready"
)
def set_production_item_ready(
    order_id: int,
    item_id: int,
    data: ProductionItemReadyUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("kitchen", "bar")
    )
):
    order = (
        db.query(ProductionOrder)
        .filter(
            ProductionOrder.id == order_id,
            ProductionOrder.order_type == current_user.role
        )
        .with_for_update()
        .first()
    )
    if order is None:
        raise HTTPException(status_code=404, detail="Production order not found")

    item = (
        db.query(OrderItem)
        .filter(
            OrderItem.id == item_id,
            OrderItem.production_order_id == order.id,
            OrderItem.is_cancelled.is_(False)
        )
        .with_for_update()
        .first()
    )
    if item is None:
        raise HTTPException(status_code=404, detail="Production item not found")

    item.is_ready = data.is_ready
    db.commit()
    return {
        "order_id": order.id,
        "item_id": item.id,
        "is_ready": item.is_ready,
    }


@router.patch(
    "/orders/{order_id}/items/{item_id}/hide"
)
def hide_production_item(
    order_id: int,
    item_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("kitchen", "bar")
    )
):
    """
    Скрывает позицию только у текущего подразделения.
    Чек официанта не меняется.
    """

    order = db.query(ProductionOrder).filter(
        ProductionOrder.id == order_id,
        ProductionOrder.order_type == current_user.role
    ).first()

    if order is None:
        raise HTTPException(
            status_code=404,
            detail="Production order not found"
        )

    item = db.query(OrderItem).filter(
        OrderItem.id == item_id,
        OrderItem.production_order_id == order.id,
        OrderItem.is_cancelled.is_(False)
    ).first()

    if item is None:
        raise HTTPException(
            status_code=404,
            detail="Production item not found"
        )

    item.is_hidden = True

    db.commit()

    return {
        "message": "Item hidden for this station",
        "order_id": order.id,
        "item_id": item.id
    }


@router.patch(
    "/orders/{order_id}/hide"
)
def hide_production_order(
    order_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(
        require_roles("kitchen", "bar")
    )
):
    """
    Скрывает весь заказ только у текущего подразделения.
    """

    order = db.query(ProductionOrder).filter(
        ProductionOrder.id == order_id,
        ProductionOrder.order_type == current_user.role
    ).first()

    if order is None:
        raise HTTPException(
            status_code=404,
            detail="Production order not found"
        )

    order.is_hidden = True

    db.commit()

    return {
        "message": "Order hidden for this station",
        "order_id": order.id
    }
