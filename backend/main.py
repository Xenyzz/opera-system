
from fastapi import FastAPI, Depends, HTTPException
from sqlalchemy.orm import Session
from sqlalchemy import text, inspect

from database import get_db, engine, Base
import models

from routers import auth, admin, tables, bills, production, menu


app = FastAPI(
    title="Restaurant Management System",
    description="Restaurant ordering and management API",
    version="1.0.0"
)


# ==========================================
# ROUTERS
# ==========================================

app.include_router(auth.router)
app.include_router(admin.router)
app.include_router(tables.router)
app.include_router(bills.router)
app.include_router(production.router)
app.include_router(menu.router)


# ==========================================
# HOME
# ==========================================

@app.get("/")
def home():
    return {
        "status": "online",
        "message": "Restaurant server is running!"
    }


# ==========================================
# HEALTH CHECK
# ==========================================

@app.get("/health")
def health_check():
    return {
        "status": "healthy"
    }


# ==========================================
# DATABASE CONNECTION CHECK
# ==========================================

@app.get("/db-check")
def database_check(db: Session = Depends(get_db)):
    try:
        db.execute(text("SELECT 1"))

        return {
            "status": "connected",
            "database": "restaurant_db",
            "message": "PostgreSQL connection successful!"
        }

    except Exception:
        raise HTTPException(
            status_code=503,
            detail="Database connection failed"
        )


# ==========================================
# DATABASE MODELS CHECK
# ==========================================

@app.get("/db-schema-check")
def schema_check():
    try:
        database_tables = set(
            inspect(engine).get_table_names()
        )

        model_tables = set(
            Base.metadata.tables.keys()
        )

        missing_tables = sorted(
            model_tables - database_tables
        )

        extra_tables = sorted(
            database_tables - model_tables
        )

        return {
            "status": (
                "success"
                if not missing_tables
                else "error"
            ),
            "model_tables": sorted(model_tables),
            "database_tables": sorted(database_tables),
            "missing_tables": missing_tables,
            "extra_tables": extra_tables
        }

    except Exception:
        raise HTTPException(
            status_code=503,
            detail="Could not inspect database schema"
        )
