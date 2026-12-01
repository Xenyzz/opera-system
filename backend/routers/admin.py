from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from database import get_db
from models.user import User

from core.security import hash_password
from routers.auth import require_roles
from schemas.auth import UserCreate, UserResponse


router = APIRouter(
    prefix="/admin",
    tags=["Administration"]
)


@router.get(
    "/users",
    response_model=list[UserResponse]
)
def get_users(
    db: Session = Depends(get_db),
    admin: User = Depends(require_roles("admin"))
):
    return db.query(User).order_by(User.id).all()


@router.post(
    "/users",
    response_model=UserResponse,
    status_code=status.HTTP_201_CREATED
)
def create_user(
    user_data: UserCreate,
    db: Session = Depends(get_db),
    admin: User = Depends(require_roles("admin"))
):

    username = user_data.username.strip()

    if len(username) < 3:
        raise HTTPException(
            status_code=400,
            detail="Username must contain at least 3 characters"
        )

    existing_user = db.query(User).filter(
        User.username == username
    ).first()

    if existing_user:
        raise HTTPException(
            status_code=409,
            detail="Username already exists"
        )

    new_user = User(
        username=username,
        password_hash=hash_password(user_data.password),
        role=user_data.role,
        is_active=True
    )

    db.add(new_user)
    db.commit()
    db.refresh(new_user)

    return new_user


@router.delete("/users/{user_id}")
def deactivate_user(
    user_id: int,
    db: Session = Depends(get_db),
    admin: User = Depends(require_roles("admin"))
):

    if user_id == admin.id:
        raise HTTPException(
            status_code=400,
            detail="You cannot deactivate your own account"
        )

    target_user = db.query(User).filter(
        User.id == user_id
    ).first()

    if target_user is None:
        raise HTTPException(
            status_code=404,
            detail="User not found"
        )

    if not target_user.is_active:
        raise HTTPException(
            status_code=400,
            detail="User is already inactive"
        )

    if target_user.role == "admin":
        active_admins = db.query(User).filter(
            User.role == "admin",
            User.is_active.is_(True)
        ).count()

        if active_admins <= 1:
            raise HTTPException(
                status_code=400,
                detail="Cannot deactivate the last active administrator"
            )

    # Не удаляем запись из БД:
    # отключаем аккаунт, сохраняя историю заказов.
    target_user.is_active = False

    db.commit()

    return {
        "status": "success",
        "message": "User account deactivated"
    }