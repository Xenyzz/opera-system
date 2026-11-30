
import os
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy import create_engine
from sqlalchemy.engine import URL
from sqlalchemy.orm import DeclarativeBase, sessionmaker

# Загружаем настройки из .env
BASE_DIR = Path(__file__).resolve().parent
load_dotenv(BASE_DIR / ".env")

# Получаем параметры подключения
DB_USER = os.getenv("DB_USER")
DB_PASSWORD = os.getenv("DB_PASSWORD")
DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME")

if not DB_USER or not DB_PASSWORD or not DB_NAME:
    raise RuntimeError(
        "Database configuration is incomplete. "
        "Check backend/.env"
    )

# Формируем URL подключения
DATABASE_URL = URL.create(
    drivername="postgresql+psycopg",
    username=DB_USER,
    password=DB_PASSWORD,
    host=DB_HOST,
    port=DB_PORT,
    database=DB_NAME
)

# Создаём движок базы данных
engine = create_engine(
    DATABASE_URL,
    pool_pre_ping=True,
    echo=False
)

# Фабрика сессий
SessionLocal = sessionmaker(
    bind=engine,
    autoflush=False,
    autocommit=False
)


# Базовый класс SQLAlchemy
class Base(DeclarativeBase):
    pass


# Зависимость для FastAPI
def get_db():
    db = SessionLocal()

    try:
        yield db
    finally:
        db.close()
