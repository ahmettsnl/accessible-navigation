
from getpass import getpass

from app.db.session import SessionLocal
from app.models.user import User
from app.schemas.user import UserCreate
from app.services.user_service import get_user_by_email
from app.core.security import hash_password


def create_admin():

    db = SessionLocal()

    try:
        full_name = input("Admin full name: ").strip()
        email = input("Admin email: ").strip().lower()
        password = getpass("Admin password: ")
        confirm_password = getpass("Confirm password: ")

        if password != confirm_password:
            print("Passwords do not match.")
            return

        if len(password) < 12:
            print("Password must be at least 12 characters.")
            return

        data = UserCreate(
            full_name=full_name,
            email=email,
            password=password
        )

        existing_user = get_user_by_email(db, email)

        if existing_user is not None:
            print("Email already registered.")
            return

        admin = User(
            full_name=data.full_name,
            email=data.email.lower(),
            password_hash=hash_password(data.password),
            role="admin",
            mobility_profile="standard",
            is_active=True
        )

        db.add(admin)
        db.commit()
        db.refresh(admin)

        print("Admin created successfully.")
        print(f"Admin ID: {admin.id}")
        print(f"Email: {admin.email}")
        print(f"Role: {admin.role}")

    except Exception as error:
        db.rollback()
        print(f"Admin creation failed: {type(error).__name__}")

    finally:
        db.close()


if __name__ == "__main__":
    create_admin()
