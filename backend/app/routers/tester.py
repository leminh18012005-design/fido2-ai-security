from fastapi import APIRouter, HTTPException

router = APIRouter(prefix="/tester", tags=["tester"])


@router.post("/simulate", include_in_schema=False)
def removed_mock_simulation() -> None:
    raise HTTPException(status_code=410, detail="Mock risk simulations have been removed")
