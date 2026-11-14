from fastapi import FastAPI, HTTPException, Request
from fastapi.encoders import jsonable_encoder
from fastapi.middleware.cors import CORSMiddleware
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.middleware.sessions import SessionMiddleware
from starlette.exceptions import HTTPException as StarletteHTTPException
from sqlalchemy import text as sql_text
from sqlalchemy.exc import SQLAlchemyError

from app.config import get_settings
from app.database import engine
from app.routers.risk import router as risk_router
from app.routers.auth import router as auth_router
from app.routers.tester import router as tester_router
from app.routers.user import router as user_router
from app.routers.admin import router as admin_router
from app.routers.account import router as account_router
from app.routers.security_center import router as security_center_router
from app.routers.notifications import router as notifications_router

settings = get_settings()
app = FastAPI(
    title="FIDO2 + AI Risk Assessment",
    description="Passkey authentication with a replaceable risk engine.",
    version="0.1.0",
)

app.add_middleware(
    SessionMiddleware,
    secret_key=settings.session_secret,
    session_cookie="fido_oauth_state",
    max_age=600,
    same_site="lax",
    https_only=settings.auth_cookie_secure,
)

# ==========================================
# SỬA LỖI CORS TẠI ĐÂY
# ==========================================
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.allowed_origins,
    allow_credentials=True,
    allow_methods=["*"],  # Cho phép tất cả các method (bao gồm OPTIONS)
    allow_headers=["*"],  # Cho phép tất cả các header
)

app.include_router(risk_router)
app.include_router(auth_router)
app.include_router(account_router)
app.include_router(tester_router)
app.include_router(user_router)
app.include_router(admin_router)
app.include_router(security_center_router)
app.include_router(notifications_router)


@app.exception_handler(StarletteHTTPException)
async def http_error_handler(request: Request, exc: StarletteHTTPException) -> JSONResponse:
    detail = exc.detail if isinstance(exc.detail, str) else "Request could not be completed"
    error_code = detail if detail.isupper() and " " not in detail else f"HTTP_{exc.status_code}"
    return JSONResponse(
        status_code=exc.status_code,
        content={"success": False, "message": detail, "error_code": error_code, "details": {}},
        headers=exc.headers,
    )


@app.exception_handler(RequestValidationError)
async def validation_error_handler(request: Request, exc: RequestValidationError) -> JSONResponse:
    return JSONResponse(
        status_code=422,
        content={
            "success": False,
            "message": "Request validation failed",
            "error_code": "VALIDATION_ERROR",
            "details": {"errors": jsonable_encoder(exc.errors())},
        },
    )


@app.get("/health", tags=["health"], summary="Check backend status")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/health/database", tags=["health"], summary="Check PostgreSQL connection")
def database_health() -> dict[str, str]:
    try:
        with engine.connect() as connection:
            connection.execute(sql_text("SELECT 1"))
    except SQLAlchemyError as exc:
        raise HTTPException(status_code=503, detail="Database connection is unavailable") from exc
    return {"status": "ok", "database": "connected"}
