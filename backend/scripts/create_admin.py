import getpass

from sqlalchemy.orm import Session

from database import SessionLocal
from models.user import User

from core.security import hash_password


def main():

    db: Session = SessionLocal()

    try:
        existing_admin = db.query(User).filter(
            User.role == "admin",
            User.is_active.is_(True)
        ).first()

        if existing_admin:
            print("An active administrator already exists.")
            return

        username = input(
            "Administrator username: "
        ).strip()

        if len(username) < 3 or len(username) > 50:
            print("Username must contain 3-50 characters.")
            return

        existing_user = db.query(User).filter(
            User.username == username
        ).first()

        if existing_user:
            print("This username already exists.")
            return

        password = getpass.getpass(
            "Administrator password: "
        )

        password_confirmation = getpass.getpass(
            "Repeat password: "
        )

        if password != password_confirmation:
            print("Passwords do not match.")
            return

        if len(password) < 8:
            print("Password must contain at least 8 characters.")
            return

        admin = User(
            username=username,
            password_hash=hash_password(password),
            role="admin",
            is_active=True
        )

        db.add(admin)
        db.commit()

        print("\nAdministrator created successfully!")
        print(f"Username: {username}")

    except Exception:
        db.rollback()
        raise

    finally:
        db.close()


if __name__ == "__main__":
    main()