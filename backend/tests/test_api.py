from datetime import datetime, timezone
from decimal import Decimal

from models.bill import Bill, BillItem
from models.production_order import OrderItem, ProductionOrder
from models.restaurant_table import RestaurantTable
from models.menu import MenuCategory, MenuItem
from core.security import hash_password


def test_home_and_health_are_available(client):
    assert client.get("/").json() == {
        "status": "online",
        "message": "Restaurant server is running!",
    }
    assert client.get("/health").json() == {"status": "healthy"}


def test_login_rejects_bad_credentials_and_disabled_account(client, users):
    bad_password = client.post(
        "/auth/login", data={"username": "admin", "password": "wrong-pass"}
    )
    assert bad_password.status_code == 401

    disabled = client.post(
        "/auth/login",
        data={"username": "inactive", "password": "inactive-pass-123"},
    )
    assert disabled.status_code == 403


def test_login_and_me_return_authenticated_user(client, users):
    login = client.post(
        "/auth/login",
        data={"username": "waiter", "password": "waiter-pass-123"},
    )
    assert login.status_code == 200
    assert login.json()["token_type"] == "bearer"

    me = client.get(
        "/auth/me",
        headers={"Authorization": f"Bearer {login.json()['access_token']}"},
    )
    assert me.status_code == 200
    assert me.json()["username"] == "waiter"
    assert me.json()["role"] == "waiter"
    assert "password_hash" not in me.json()


def test_protected_routes_reject_missing_or_invalid_token(client):
    assert client.get("/auth/me").status_code == 401
    assert client.get(
        "/admin/users", headers={"Authorization": "Bearer invalid"}
    ).status_code == 401


def test_admin_user_management(client, users, auth_headers):
    headers = auth_headers()
    listed = client.get("/admin/users", headers=headers)
    assert listed.status_code == 200
    assert {user["username"] for user in listed.json()} == {
        "admin", "waiter", "inactive"
    }

    created = client.post(
        "/admin/users",
        headers=headers,
        json={"username": "  cook  ", "password": "cook-pass-123", "role": "kitchen"},
    )
    assert created.status_code == 201
    assert created.json()["username"] == "cook"
    assert "password_hash" not in created.json()

    duplicate = client.post(
        "/admin/users",
        headers=headers,
        json={"username": "cook", "password": "cook-pass-123", "role": "bar"},
    )
    assert duplicate.status_code == 409

    invalid_role = client.post(
        "/admin/users",
        headers=headers,
        json={"username": "other", "password": "other-pass-123", "role": "owner"},
    )
    assert invalid_role.status_code == 422


def test_non_admin_cannot_manage_users(client, users, auth_headers):
    headers = auth_headers("waiter", "waiter-pass-123")
    assert client.get("/admin/users", headers=headers).status_code == 403
    assert client.post(
        "/admin/users",
        headers=headers,
        json={"username": "newuser", "password": "new-pass-123", "role": "bar"},
    ).status_code == 403


def test_deactivate_user_guards_and_success(client, users, auth_headers):
    headers = auth_headers()

    self_deactivate = client.delete(
        f"/admin/users/{users['admin'].id}", headers=headers
    )
    assert self_deactivate.status_code == 400

    missing = client.delete("/admin/users/9999", headers=headers)
    assert missing.status_code == 404

    deactivated = client.delete(
        f"/admin/users/{users['waiter'].id}", headers=headers
    )
    assert deactivated.status_code == 200
    assert deactivated.json()["status"] == "success"

    already_inactive = client.delete(
        f"/admin/users/{users['waiter'].id}", headers=headers
    )
    assert already_inactive.status_code == 400


def test_cannot_deactivate_last_active_admin(client, db_session, users, auth_headers):
    extra_admin = type(users["admin"])(
        username="admin-two",
        password_hash="unused",
        role="admin",
        is_active=True,
    )
    db_session.add(extra_admin)
    db_session.commit()
    headers = auth_headers()

    assert client.delete(
        f"/admin/users/{extra_admin.id}", headers=headers
    ).status_code == 200
    last_admin = client.delete(
        f"/admin/users/{users['admin'].id}", headers=headers
    )
    assert last_admin.status_code == 400
    assert last_admin.json()["detail"] == "You cannot deactivate your own account"


def test_tables_require_auth_and_are_sorted(client, db_session, users, auth_headers):
    timestamp = datetime.now(timezone.utc)
    db_session.add_all([
        RestaurantTable(table_number=4, status="free", updated_at=timestamp),
        RestaurantTable(table_number=1, status="occupied", updated_at=timestamp),
    ])
    db_session.commit()

    assert client.get("/tables").status_code == 401
    response = client.get(
        "/tables", headers=auth_headers("waiter", "waiter-pass-123")
    )
    assert response.status_code == 200
    assert [table["table_number"] for table in response.json()] == [1, 4]


def _create_bill(db_session, user, *, status="open", with_item=False):
    table = RestaurantTable(
        table_number=7,
        status="occupied" if status == "open" else "paid",
        updated_at=datetime.now(timezone.utc),
    )
    db_session.add(table)
    db_session.flush()
    bill = Bill(table_id=table.id, created_by=user.id, status=status)
    db_session.add(bill)
    db_session.flush()
    if with_item:
        db_session.add(BillItem(
            bill_id=bill.id,
            added_by=user.id,
            item_name="Soup",
            unit_price=Decimal("12.50"),
            quantity=1,
            target_station="kitchen",
        ))
        db_session.flush()
    db_session.commit()
    return table, bill


def test_menu_api_returns_category_and_pricing_mode(
    client, db_session, users, auth_headers
):
    category = MenuCategory(
        slug="whiskey-test",
        name="WHISKEY",
        sort_order=1,
        is_active=True,
    )
    db_session.add(category)
    db_session.flush()
    menu_item = MenuItem(
        name="JAMESON",
        price=Decimal("3.50"),
        item_type="bar",
        category_id=category.id,
        pricing_mode="per_50ml",
        sort_order=4,
        is_active=True,
    )
    db_session.add(menu_item)
    db_session.commit()
    headers = auth_headers("waiter", "waiter-pass-123")

    categories = client.get("/menu/categories", headers=headers)
    assert categories.status_code == 200
    assert categories.json()[0]["slug"] == "whiskey-test"
    assert categories.json()[0]["parent_id"] is None

    items = client.get("/menu/items", headers=headers)
    assert items.status_code == 200
    jameson = next(item for item in items.json() if item["id"] == menu_item.id)
    assert jameson["category_id"] == category.id
    assert jameson["pricing_mode"] == "per_50ml"
    assert jameson["sort_order"] == 4


def test_volume_priced_bill_item_and_production_sync(
    client, db_session, users, auth_headers
):
    table, bill = _create_bill(db_session, users["waiter"])
    jameson = MenuItem(
        name="JAMESON",
        price=Decimal("3.50"),
        item_type="bar",
        pricing_mode="per_50ml",
        is_active=True,
    )
    bar_user = type(users["waiter"])(
        username="bar-volume-test",
        password_hash=hash_password("bar-pass-123"),
        role="bar",
        is_active=True,
    )
    db_session.add_all([jameson, bar_user])
    db_session.commit()

    waiter_headers = auth_headers("waiter", "waiter-pass-123")
    added = client.post(
        f"/bills/{bill.id}/items",
        headers=waiter_headers,
        json={"menu_item_id": jameson.id, "volume_ml": 100, "quantity": 2},
    )
    assert added.status_code == 201
    item = added.json()["items"][0]
    assert item["pricing_mode"] == "per_50ml"
    assert item["volume_ml"] == 100
    assert Decimal(item["price_per_50ml"]) == Decimal("3.50")
    assert Decimal(item["unit_price"]) == Decimal("7.00")
    assert Decimal(item["line_total"]) == Decimal("14.00")
    assert Decimal(added.json()["total"]) == Decimal("14.00")

    sent = client.post(
        f"/production/bills/{bill.id}/send", headers=waiter_headers
    )
    assert sent.status_code == 200
    bar_headers = auth_headers("bar-volume-test", "bar-pass-123")
    orders = client.get("/production/orders", headers=bar_headers)
    assert orders.status_code == 200
    assert orders.json()[0]["items"][0]["volume_ml"] == 100

    updated = client.patch(
        f"/bills/{bill.id}/items/{item['id']}",
        headers=waiter_headers,
        json={"volume_ml": 150},
    )
    assert updated.status_code == 200
    assert Decimal(updated.json()["total"]) == Decimal("21.00")
    resent = client.post(
        f"/production/bills/{bill.id}/send", headers=waiter_headers
    )
    assert resent.status_code == 200
    updated_order = client.get("/production/orders", headers=bar_headers)
    assert updated_order.json()[0]["items"][0]["volume_ml"] == 150
    assert updated_order.json()[0]["items"][0]["quantity"] == 2


def test_volume_pricing_requires_positive_volume_and_fixed_items_reject_it(
    client, db_session, users, auth_headers
):
    _table, bill = _create_bill(db_session, users["waiter"])
    volume_item = MenuItem(
        name="Whiskey",
        price=Decimal("3.50"),
        item_type="bar",
        pricing_mode="per_50ml",
        is_active=True,
    )
    fixed_item = MenuItem(
        name="Coffee",
        price=Decimal("2.00"),
        item_type="bar",
        pricing_mode="fixed",
        is_active=True,
    )
    db_session.add_all([volume_item, fixed_item])
    db_session.commit()
    headers = auth_headers("waiter", "waiter-pass-123")

    missing_volume = client.post(
        f"/bills/{bill.id}/items",
        headers=headers,
        json={"menu_item_id": volume_item.id},
    )
    assert missing_volume.status_code == 422

    zero_volume = client.post(
        f"/bills/{bill.id}/items",
        headers=headers,
        json={"menu_item_id": volume_item.id, "volume_ml": 0},
    )
    assert zero_volume.status_code == 422

    fixed_with_volume = client.post(
        f"/bills/{bill.id}/items",
        headers=headers,
        json={"menu_item_id": fixed_item.id, "volume_ml": 50},
    )
    assert fixed_with_volume.status_code == 422


def test_delete_empty_open_bill_updates_table_status(client, db_session, users, auth_headers):
    table, bill = _create_bill(db_session, users["waiter"])
    response = client.delete(
        f"/bills/{bill.id}",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert response.status_code == 204
    assert db_session.get(Bill, bill.id) is None
    db_session.refresh(table)
    assert table.status == "free"


def test_cannot_delete_open_bill_with_item(client, db_session, users, auth_headers):
    _table, bill = _create_bill(db_session, users["waiter"], with_item=True)
    response = client.delete(
        f"/bills/{bill.id}",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert response.status_code == 400
    assert response.json()["detail"] == "Cannot delete a bill that has items"
    assert db_session.get(Bill, bill.id) is not None


def test_delete_bill_with_only_soft_deleted_items_preserves_history(
    client, db_session, users, auth_headers
):
    table, bill = _create_bill(db_session, users["waiter"], with_item=True)
    item = db_session.query(BillItem).filter_by(bill_id=bill.id).one()
    item.is_deleted = True
    db_session.commit()

    response = client.delete(
        f"/bills/{bill.id}",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )

    assert response.status_code == 204
    db_session.refresh(bill)
    db_session.refresh(table)
    assert bill.status == "cancelled"
    assert table.status == "free"
    assert db_session.get(BillItem, item.id) is not None
    listed = client.get(
        f"/bills/table/{table.id}",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert listed.status_code == 200
    assert listed.json() == []


def test_delete_bill_cancels_previously_sent_items(
    client, db_session, users, auth_headers
):
    table, bill = _create_bill(db_session, users["waiter"], with_item=True)
    bill_item = db_session.query(BillItem).filter_by(bill_id=bill.id).one()
    bill_item.is_deleted = True
    order = ProductionOrder(
        bill_id=bill.id,
        order_type="kitchen",
        created_by=users["waiter"].id,
    )
    db_session.add(order)
    db_session.flush()
    production_item = OrderItem(
        production_order_id=order.id,
        bill_item_id=bill_item.id,
        item_name=bill_item.item_name,
        quantity=bill_item.quantity,
    )
    kitchen_user = type(users["waiter"])(
        username="kitchen",
        password_hash=hash_password("kitchen-pass-123"),
        role="kitchen",
        is_active=True,
    )
    db_session.add_all([production_item, kitchen_user])
    db_session.commit()

    response = client.delete(
        f"/bills/{bill.id}",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )

    assert response.status_code == 204
    db_session.refresh(bill)
    db_session.refresh(production_item)
    assert bill.status == "cancelled"
    assert production_item.is_cancelled is True
    station_orders = client.get(
        "/production/orders",
        headers=auth_headers("kitchen", "kitchen-pass-123"),
    )
    assert station_orders.status_code == 200
    assert station_orders.json() == []
    assert db_session.get(BillItem, bill_item.id) is not None
    assert db_session.get(ProductionOrder, order.id) is not None


def test_cannot_delete_paid_bill(client, db_session, users, auth_headers):
    _table, bill = _create_bill(db_session, users["waiter"], status="paid")
    response = client.delete(
        f"/bills/{bill.id}",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert response.status_code == 400
    assert response.json()["detail"] == "Only open bills can be deleted"
    assert db_session.get(Bill, bill.id) is not None


def test_production_queue_readiness_history_and_station_filtering(
    client, db_session, users, auth_headers
):
    _table, bill = _create_bill(db_session, users["waiter"], with_item=True)
    soup = db_session.query(BillItem).filter_by(bill_id=bill.id).one()
    drink = BillItem(
        bill_id=bill.id,
        added_by=users["waiter"].id,
        item_name="Coffee",
        unit_price=Decimal("4.00"),
        quantity=1,
        target_station="bar",
    )
    kitchen_user = type(users["waiter"])(
        username="kitchen",
        password_hash=hash_password("kitchen-pass-123"),
        role="kitchen",
        is_active=True,
    )
    bar_user = type(users["waiter"])(
        username="bar",
        password_hash=hash_password("bar-pass-123"),
        role="bar",
        is_active=True,
    )
    db_session.add_all([drink, kitchen_user, bar_user])
    db_session.commit()

    sent = client.post(
        f"/production/bills/{bill.id}/send",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert sent.status_code == 200
    kitchen_headers = auth_headers("kitchen", "kitchen-pass-123")
    bar_headers = auth_headers("bar", "bar-pass-123")
    kitchen_orders = client.get("/production/orders", headers=kitchen_headers).json()
    bar_orders = client.get("/production/orders", headers=bar_headers).json()
    assert [item["item_name"] for item in kitchen_orders[0]["items"]] == ["Soup"]
    assert [item["item_name"] for item in bar_orders[0]["items"]] == ["Coffee"]

    kitchen_order_id = kitchen_orders[0]["id"]
    kitchen_item_id = kitchen_orders[0]["items"][0]["id"]
    wrong_station = client.patch(
        f"/production/orders/{kitchen_order_id}/items/{kitchen_item_id}/ready",
        headers=bar_headers,
        json={"is_ready": True},
    )
    assert wrong_station.status_code == 404

    marked_ready = client.patch(
        f"/production/orders/{kitchen_order_id}/items/{kitchen_item_id}/ready",
        headers=kitchen_headers,
        json={"is_ready": True},
    )
    assert marked_ready.status_code == 200
    assert client.get("/production/orders", headers=kitchen_headers).json() == []
    history = client.get("/production/history", headers=kitchen_headers)
    assert history.status_code == 200
    assert history.json()[0]["items"][0]["is_ready"] is True

    soup.quantity = 2
    new_item = BillItem(
        bill_id=bill.id,
        added_by=users["waiter"].id,
        item_name="Salad",
        unit_price=Decimal("7.00"),
        quantity=1,
        target_station="kitchen",
    )
    db_session.add(new_item)
    db_session.commit()
    resync = client.post(
        f"/production/bills/{bill.id}/send",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert resync.status_code == 200
    kitchen_orders = client.get("/production/orders", headers=kitchen_headers).json()
    assert len(kitchen_orders) == 1
    assert len(kitchen_orders[0]["items"]) == 2
    assert {item["item_name"] for item in kitchen_orders[0]["items"]} == {"Soup", "Salad"}
    assert all(not item["is_ready"] for item in kitchen_orders[0]["items"])
    assert client.get("/production/history", headers=kitchen_headers).json() == []

    drink.is_deleted = True
    db_session.commit()
    cancelled = client.post(
        f"/production/bills/{bill.id}/send",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert cancelled.status_code == 200
    assert client.get("/production/orders", headers=bar_headers).json() == []


def test_release_table_requires_paid_bills_and_preserves_history(
    client, db_session, users, auth_headers
):
    table, paid_bill = _create_bill(db_session, users["waiter"], status="paid")
    response = client.patch(
        f"/tables/{table.id}/release",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert response.status_code == 200
    assert response.json()["status"] == "free"
    assert db_session.get(Bill, paid_bill.id) is not None

    table2 = RestaurantTable(
        table_number=8,
        status="occupied",
        updated_at=datetime.now(timezone.utc),
    )
    db_session.add(table2)
    db_session.flush()
    open_bill = Bill(table_id=table2.id, created_by=users["waiter"].id, status="open")
    db_session.add(open_bill)
    db_session.commit()

    blocked = client.patch(
        f"/tables/{table2.id}/release",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert blocked.status_code == 400
    db_session.refresh(table2)
    assert table2.status == "occupied"


def test_release_table_with_no_bills_is_idempotent(client, db_session, users, auth_headers):
    table = RestaurantTable(
        table_number=9,
        status="free",
        updated_at=datetime.now(timezone.utc),
    )
    db_session.add(table)
    db_session.commit()
    response = client.patch(
        f"/tables/{table.id}/release",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert response.status_code == 200
    assert response.json()["status"] == "free"


def test_db_check_uses_injected_session(client, db_session, monkeypatch):
    class SuccessfulResult:
        def scalar(self):
            return 1

    def successful_execute(statement):
        assert str(statement) == "SELECT 1"
        return SuccessfulResult()

    monkeypatch.setattr(db_session, "execute", successful_execute)
    response = client.get("/db-check")
    assert response.status_code == 200
    assert response.json()["status"] == "connected"
