"""KubePilot AI - Task API (Phase 1-2).

Endpoints:
    GET    /                HTML status page (API health + task counts)
    GET    /health          health probe (checks DB connectivity)
    POST   /tasks           create a task
    GET    /tasks           list tasks (optional ?status=todo|in_progress|done)
    GET    /tasks/{id}      single task
    PUT    /tasks/{id}      update title and/or status
    DELETE /tasks/{id}      delete a task

All configuration (DB host/port/user/password/name) comes from environment variables.
"""

import logging
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from pathlib import Path

from fastapi import Depends, FastAPI, HTTPException, Query, status
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles
from sqlalchemy import select, text
from sqlalchemy.orm import Session

from app import models, schemas
from app.config import get_settings
from app.database import get_db, init_db

STATIC_DIR = Path(__file__).resolve().parent / "static"
logger = logging.getLogger("kubepilot.api")


@asynccontextmanager
async def lifespan(_: FastAPI):
    # Phase 1: create the tasks table on startup if it does not exist yet.
    init_db()
    yield


app = FastAPI(
    title="KubePilot AI",
    description="A small Task API with real DevOps around it.",
    version="0.1.0",
    lifespan=lifespan,
)

app.mount("/static", StaticFiles(directory=STATIC_DIR), name="static")


@app.get("/", include_in_schema=False)
def status_page() -> FileResponse:
    """Simple HTML status page (API health + task counts), served by the API itself."""
    return FileResponse(STATIC_DIR / "index.html")


def _utc_now() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def _get_task_or_404(task_id: int, db: Session) -> models.Task:
    task = db.get(models.Task, task_id)
    if task is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Task {task_id} not found",
        )
    return task


@app.get("/health", tags=["ops"])
def health(db: Session = Depends(get_db)) -> dict:
    try:
        db.execute(text("SELECT 1"))
    except Exception:  # noqa: BLE001 - report any DB problem as 503
        # Full error goes to the container logs, not to the public response.
        logger.exception("Health check: database ping failed")
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail={"status": "degraded", "db": "error"},
        )
    return {
        "status": "ok",
        "service": get_settings().app_name,
        "db": "ok",
        "timestamp": _utc_now(),
    }


@app.post(
    "/tasks",
    response_model=schemas.TaskOut,
    status_code=status.HTTP_201_CREATED,
    tags=["tasks"],
)
def create_task(payload: schemas.TaskCreate, db: Session = Depends(get_db)) -> models.Task:
    task = models.Task(title=payload.title, status=payload.status)
    db.add(task)
    db.commit()
    db.refresh(task)
    return task


@app.get("/tasks", response_model=list[schemas.TaskOut], tags=["tasks"])
def list_tasks(
    status_filter: schemas.TaskStatus | None = Query(default=None, alias="status"),
    db: Session = Depends(get_db),
) -> list[models.Task]:
    stmt = select(models.Task).order_by(models.Task.id)
    if status_filter is not None:
        stmt = stmt.where(models.Task.status == status_filter)
    return list(db.scalars(stmt).all())


@app.get("/tasks/{task_id}", response_model=schemas.TaskOut, tags=["tasks"])
def get_task(task_id: int, db: Session = Depends(get_db)) -> models.Task:
    return _get_task_or_404(task_id, db)


@app.put("/tasks/{task_id}", response_model=schemas.TaskOut, tags=["tasks"])
def update_task(
    task_id: int, payload: schemas.TaskUpdate, db: Session = Depends(get_db)
) -> models.Task:
    task = _get_task_or_404(task_id, db)
    if payload.title is not None:
        task.title = payload.title
    if payload.status is not None:
        task.status = payload.status
    db.commit()
    db.refresh(task)
    return task


@app.delete("/tasks/{task_id}", tags=["tasks"])
def delete_task(task_id: int, db: Session = Depends(get_db)) -> dict:
    task = _get_task_or_404(task_id, db)
    db.delete(task)
    db.commit()
    return {"deleted": True, "id": task_id}
