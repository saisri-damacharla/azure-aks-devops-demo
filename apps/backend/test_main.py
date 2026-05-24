"""
Integration tests for the backend API.
Run: pytest apps/backend/test_main.py -v
"""
import pytest
from fastapi.testclient import TestClient
from main import app

client = TestClient(app)


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"


def test_ready():
    response = client.get("/ready")
    assert response.status_code == 200
    assert response.json()["status"] == "ready"


def test_list_items_default():
    response = client.get("/api/items")
    assert response.status_code == 200
    items = response.json()
    assert isinstance(items, list)
    assert len(items) >= 2


def test_create_item():
    payload = {"name": "Test Widget", "description": "Created by test", "status": "active"}
    response = client.post("/api/items", json=payload)
    assert response.status_code == 201
    data = response.json()
    assert data["name"] == "Test Widget"
    assert data["id"] is not None
    return data["id"]


def test_get_item():
    create_resp = client.post("/api/items", json={"name": "Fetchable Item"})
    item_id = create_resp.json()["id"]
    response = client.get(f"/api/items/{item_id}")
    assert response.status_code == 200
    assert response.json()["id"] == item_id


def test_get_item_not_found():
    response = client.get("/api/items/99999")
    assert response.status_code == 404


def test_update_item():
    create_resp = client.post("/api/items", json={"name": "Before Update"})
    item_id = create_resp.json()["id"]
    response = client.patch(f"/api/items/{item_id}", json={"name": "After Update"})
    assert response.status_code == 200
    assert response.json()["name"] == "After Update"


def test_delete_item():
    create_resp = client.post("/api/items", json={"name": "To Be Deleted"})
    item_id = create_resp.json()["id"]
    del_resp = client.delete(f"/api/items/{item_id}")
    assert del_resp.status_code == 204
    get_resp = client.get(f"/api/items/{item_id}")
    assert get_resp.status_code == 404


def test_metrics_endpoint():
    response = client.get("/metrics")
    assert response.status_code == 200
    assert "api_requests_total" in response.text
    assert "api_uptime_seconds" in response.text


def test_filter_by_status():
    response = client.get("/api/items?status=active")
    assert response.status_code == 200
    for item in response.json():
        assert item["status"] == "active"
