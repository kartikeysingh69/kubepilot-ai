"""Phase 1 tests: health + tasks CRUD (5 tests).

DATABASE_URL is pointed at an in-memory SQLite database BEFORE the app is imported,
so pytest needs no running MySQL server. The application code path is identical.
"""

import os

os.environ["DATABASE_URL"] = "sqlite+pysqlite:///:memory:"
os.environ.setdefault("APP_ENV", "test")

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

from app.database import Base, engine  # noqa: E402
from app.main import app  # noqa: E402


@pytest.fixture(autouse=True)
def fresh_database():
    """Every test starts with an empty tasks table."""
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    yield


@pytest.fixture()
def client():
    with TestClient(app) as test_client:
        yield test_client


def test_health(client: TestClient):
    res = client.get("/health")
    assert res.status_code == 200
    body = res.json()
    assert body["status"] == "ok"
    assert body["db"] == "ok"


def test_status_page(client: TestClient):
    res = client.get("/")
    assert res.status_code == 200
    assert "text/html" in res.headers["content-type"]
    assert "KubePilot AI" in res.text


def test_create_task(client: TestClient):
    res = client.post("/tasks", json={"title": "Write the Helm chart"})
    assert res.status_code == 201
    body = res.json()
    assert body["id"] == 1
    assert body["title"] == "Write the Helm chart"
    assert body["status"] == "todo"
    assert body["created_at"]


def test_list_tasks(client: TestClient):
    client.post("/tasks", json={"title": "First task"})
    client.post("/tasks", json={"title": "Second task", "status": "done"})

    res = client.get("/tasks")
    assert res.status_code == 200
    tasks = res.json()
    assert [task["title"] for task in tasks] == ["First task", "Second task"]
    assert tasks[1]["status"] == "done"


def test_update_task(client: TestClient):
    task_id = client.post("/tasks", json={"title": "Move me"}).json()["id"]

    res = client.put(f"/tasks/{task_id}", json={"title": "Moved", "status": "done"})
    assert res.status_code == 200
    body = res.json()
    assert body["title"] == "Moved"
    assert body["status"] == "done"


def test_delete_task(client: TestClient):
    task_id = client.post("/tasks", json={"title": "Delete me"}).json()["id"]

    res = client.delete(f"/tasks/{task_id}")
    assert res.status_code == 200
    assert res.json() == {"deleted": True, "id": task_id}

    # Gone for good
    assert client.get(f"/tasks/{task_id}").status_code == 404


def test_ci_gate_demo_intentional_failure():
    assert 1 == 2, 'Intentional failure to prove PR gate blocks merge'

