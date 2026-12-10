from datetime import datetime, timezone
from decimal import Decimal

from models.bill import Bill, BillItem
from models.restaurant_table import RestaurantTable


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


def test_cannot_delete_paid_bill(client, db_session, users, auth_headers):
    _table, bill = _create_bill(db_session, users["waiter"], status="paid")
    response = client.delete(
        f"/bills/{bill.id}",
        headers=auth_headers("waiter", "waiter-pass-123"),
    )
    assert response.status_code == 400
    assert response.json()["detail"] == "Only open bills can be deleted"
    assert db_session.get(Bill, bill.id) is not None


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
