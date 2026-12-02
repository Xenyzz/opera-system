import sys
from pathlib import Path
from datetime import datetime, timezone

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy import BigInteger, Integer
from sqlalchemy.ext.compiler import compiles
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool


BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from database import Base, get_db  # noqa: E402
import models  # noqa: E402,F401
from core.security import hash_password  # noqa: E402
from main import app  # noqa: E402
from models.user import User  # noqa: E402


@compiles(BigInteger, "sqlite")
def compile_bigint_for_sqlite(_type, _compiler, **_kw):
    # SQLite only auto-generates IDs for a column declared exactly INTEGER.
    return "INTEGER"


@pytest.fixture()
def db_session():
    engine = create_engine(
        "sqlite://",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    # PostgreSQL provides now(); register an equivalent function for SQLite.
    from sqlalchemy import event

    @event.listens_for(engine, "connect")
    def register_sqlite_functions(dbapi_connection, _connection_record):
        dbapi_connection.create_function(
            "now",
            0,
            lambda: datetime.now(timezone.utc).isoformat(" "),
        )

    TestingSessionLocal = sessionmaker(bind=engine, autoflush=False)
    Base.metadata.create_all(bind=engine)
    session = TestingSessionLocal()
    try:
        yield session
    finally:
        session.close()
        Base.metadata.drop_all(bind=engine)
        engine.dispose()


@pytest.fixture()
def client(db_session):
    def override_get_db():
        yield db_session

    app.dependency_overrides[get_db] = override_get_db
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()


@pytest.fixture()
def users(db_session):
    admin = User(
        username="admin",
        password_hash=hash_password("admin-pass-123"),
        role="admin",
        is_active=True,
    )
    waiter = User(
        username="waiter",
        password_hash=hash_password("waiter-pass-123"),
        role="waiter",
        is_active=True,
    )
    inactive = User(
        username="inactive",
        password_hash=hash_password("inactive-pass-123"),
        role="bar",
        is_active=False,
    )
    db_session.add_all([admin, waiter, inactive])
    db_session.commit()
    return {"admin": admin, "waiter": waiter, "inactive": inactive}


@pytest.fixture()
def auth_headers(client):
    def make_headers(username="admin", password="admin-pass-123"):
        response = client.post(
            "/auth/login",
            data={"username": username, "password": password},
        )
        assert response.status_code == 200
        return {"Authorization": f"Bearer {response.json()['access_token']}"}

    return make_headers
