import sys
from pathlib import Path
from getpass import getpass
from datetime import datetime, timezone

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from sqlalchemy import select
from app.database import SessionLocal
from app.models.entities import User, UserAccountExtension
from app.services.passwords import hash_password, password_policy_error


def main():
    password = getpass("Nhap mat khau moi cho Admin: ")
    confirm = getpass("Nhap lai mat khau: ")

    if password != confirm:
        print("Hai mat khau khong khop.")
        return

    error = password_policy_error(password)
    if error:
        print(error)
        return

    with SessionLocal() as db:
        user = db.scalar(
            select(User).where(
                User.username == "admin",
                User.role == "admin"
            )
        )

        if user is None:
            print("Khong tim thay tai khoan Admin.")
            return

        if user.status != "active":
            print("Tai khoan Admin khong active.")
            return

        extension = db.get(UserAccountExtension, user.id)

        if extension is None:
            extension = UserAccountExtension(user_id=user.id)
            db.add(extension)

        extension.password_hash = hash_password(password)
        extension.updated_at = datetime.now(timezone.utc)

        db.commit()

        print("Da thiet lap mat khau Admin Local thanh cong.")
        print("Username: admin")


if __name__ == "__main__":
    main()
