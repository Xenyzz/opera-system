
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError

from database import get_db

from models.menu import MenuCategory, MenuItem, MenuVariant

from routers.auth import require_roles

from schemas.menu import (
    MenuItemCreate,
    MenuItemUpdate,
    MenuItemResponse,
    MenuCategoryResponse,
    MenuVariantCreate,
    MenuVariantUpdate,
    MenuVariantResponse
)


router = APIRouter(
    prefix="/menu",
    tags=["Menu"]
)


# ==========================================
# ПОЛУЧЕНИЕ МЕНЮ
# ==========================================

@router.get(
    "/categories",
    response_model=list[MenuCategoryResponse]
)
def get_menu_categories(
    include_inactive: bool = Query(default=False),
    db: Session = Depends(get_db),
    current_user=Depends(require_roles("admin", "waiter"))
):
    if include_inactive and current_user.role != "admin":
        raise HTTPException(
            status_code=403,
            detail="Only administrators can view inactive menu categories"
        )
    query = db.query(MenuCategory)
    if not include_inactive:
        query = query.filter(MenuCategory.is_active.is_(True))
    return query.order_by(MenuCategory.sort_order, MenuCategory.id).all()


@router.get(
    "/items",
    response_model=list[MenuItemResponse]
)
def get_menu_items(
    include_inactive: bool = Query(default=False),
    db: Session = Depends(get_db),
    current_user=Depends(
        require_roles("admin", "waiter")
    )
):
    if include_inactive and current_user.role != "admin":
        raise HTTPException(
            status_code=403,
            detail="Only administrators can view inactive menu items"
        )

    query = db.query(MenuItem)

    if not include_inactive:
        query = query.filter(
            MenuItem.is_active.is_(True)
        )

    items = query.order_by(MenuItem.sort_order, MenuItem.id).all()

    return [
        {
            **{
                column.name: getattr(item, column.name)
                for column in MenuItem.__table__.columns
            },
            "variants": (
                db.query(MenuVariant)
                .filter(
                    MenuVariant.menu_item_id == item.id
                )
                .order_by(MenuVariant.id)
                .all()
            )
        }
        for item in items
    ]


# ==========================================
# СОЗДАНИЕ БЛЮДА
# ==========================================

@router.post(
    "/items",
    response_model=MenuItemResponse,
    status_code=201
)
def create_menu_item(
    data: MenuItemCreate,
    db: Session = Depends(get_db),
    current_user=Depends(
        require_roles("admin")
    )
):
    if data.category_id is not None and db.query(MenuCategory.id).filter(
        MenuCategory.id == data.category_id
    ).first() is None:
        raise HTTPException(status_code=404, detail="Menu category not found")

    item = MenuItem(
        name=data.name.strip(),
        description=data.description,
        price=data.price,
        item_type=data.item_type,
        category_id=data.category_id,
        pricing_mode=data.pricing_mode,
        sort_order=data.sort_order,
        wait_minutes=data.wait_minutes
    )

    if not item.name:
        raise HTTPException(
            status_code=422,
            detail="Menu item name cannot be empty"
        )

    try:
        db.add(item)
        db.commit()
        db.refresh(item)

    except Exception:
        db.rollback()
        raise

    return {
        **{
            column.name: getattr(item, column.name)
            for column in MenuItem.__table__.columns
        },
        "variants": []
    }


# ==========================================
# РЕДАКТИРОВАНИЕ БЛЮДА
# ==========================================

@router.patch(
    "/items/{item_id}",
    response_model=MenuItemResponse
)
def update_menu_item(
    item_id: int,
    data: MenuItemUpdate,
    db: Session = Depends(get_db),
    current_user=Depends(
        require_roles("admin")
    )
):
    item = (
        db.query(MenuItem)
        .filter(MenuItem.id == item_id)
        .with_for_update()
        .first()
    )

    if item is None:
        raise HTTPException(
            status_code=404,
            detail="Menu item not found"
        )

    update_data = data.model_dump(
        exclude_unset=True
    )

    if update_data.get("category_id") is not None and db.query(MenuCategory.id).filter(
        MenuCategory.id == update_data["category_id"]
    ).first() is None:
        raise HTTPException(status_code=404, detail="Menu category not found")

    if "name" in update_data:
        update_data["name"] = update_data["name"].strip()

        if not update_data["name"]:
            raise HTTPException(
                status_code=422,
                detail="Menu item name cannot be empty"
            )

    try:
        for field, value in update_data.items():
            setattr(item, field, value)

        item.updated_at = func.now()

        db.commit()
        db.refresh(item)

    except Exception:
        db.rollback()
        raise

    variants = (
        db.query(MenuVariant)
        .filter(MenuVariant.menu_item_id == item.id)
        .order_by(MenuVariant.id)
        .all()
    )

    return {
        **{
            column.name: getattr(item, column.name)
            for column in MenuItem.__table__.columns
        },
        "variants": variants
    }


# ==========================================
# СОЗДАНИЕ ВАРИАЦИИ
# ==========================================

@router.post(
    "/items/{item_id}/variants",
    response_model=MenuVariantResponse,
    status_code=201
)
def create_menu_variant(
    item_id: int,
    data: MenuVariantCreate,
    db: Session = Depends(get_db),
    current_user=Depends(
        require_roles("admin")
    )
):
    item = (
        db.query(MenuItem)
        .filter(MenuItem.id == item_id)
        .first()
    )

    if item is None:
        raise HTTPException(
            status_code=404,
            detail="Menu item not found"
        )

    if not data.name.strip():
        raise HTTPException(
            status_code=422,
            detail="Variant name cannot be empty"
        )

    variant = MenuVariant(
        menu_item_id=item.id,
        name=data.name.strip(),
        price_override=data.price_override
    )

    try:
        db.add(variant)
        db.commit()
        db.refresh(variant)

    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="This variant already exists for this menu item"
        )

    except Exception:
        db.rollback()
        raise

    return variant


# ==========================================
# РЕДАКТИРОВАНИЕ ВАРИАЦИИ
# ==========================================

@router.patch(
    "/variants/{variant_id}",
    response_model=MenuVariantResponse
)
def update_menu_variant(
    variant_id: int,
    data: MenuVariantUpdate,
    db: Session = Depends(get_db),
    current_user=Depends(
        require_roles("admin")
    )
):
    variant = (
        db.query(MenuVariant)
        .filter(MenuVariant.id == variant_id)
        .with_for_update()
        .first()
    )

    if variant is None:
        raise HTTPException(
            status_code=404,
            detail="Variant not found"
        )

    update_data = data.model_dump(
        exclude_unset=True
    )

    if "name" in update_data:
        update_data["name"] = update_data["name"].strip()

        if not update_data["name"]:
            raise HTTPException(
                status_code=422,
                detail="Variant name cannot be empty"
            )

    try:
        for field, value in update_data.items():
            setattr(variant, field, value)

        db.commit()
        db.refresh(variant)

    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="This variant name already exists for this menu item"
        )

    except Exception:
        db.rollback()
        raise

    return variant
