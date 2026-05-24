"""
Backend API Service - azure-aks-devops-demo
A FastAPI application demonstrating cloud-native patterns:
  - /health  : liveness probe endpoint
  - /ready   : readiness probe endpoint
  - /metrics : Prometheus-style text metrics
  - /api/items : CRUD for a simple in-memory items store
"""

import os
import time
import logging
from typing import List, Optional
from fastapi import FastAPI, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field
import uvicorn

# ── Logging ────────────────────────────────────────────────────────────────────
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s - %(message)s",
)
logger = logging.getLogger("backend-api")

# ── App bootstrap ──────────────────────────────────────────────────────────────
APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
ENVIRONMENT = os.getenv("ENVIRONMENT", "development")
START_TIME  = time.time()

app = FastAPI(
    title="Azure AKS Demo – Backend API",
    description="Demo REST API deployed to AKS via Azure DevOps CI/CD pipelines.",
    version=APP_VERSION,
    docs_url="/api/docs",
    redoc_url="/api/redoc",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ── In-memory store (replace with Azure SQL / Cosmos DB in production) ─────────
_items: dict[int, dict] = {
    1: {"id": 1, "name": "Sample Item A", "description": "Pre-seeded demo item", "status": "active"},
    2: {"id": 2, "name": "Sample Item B", "description": "Pre-seeded demo item", "status": "inactive"},
}
_next_id = 3
_request_count = 0

# ── Pydantic schemas ───────────────────────────────────────────────────────────
class ItemCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=120, example="My Widget")
    description: Optional[str] = Field(None, max_length=500, example="A useful widget")
    status: str = Field("active", pattern="^(active|inactive)$")

class ItemUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=120)
    description: Optional[str] = Field(None, max_length=500)
    status: Optional[str] = Field(None, pattern="^(active|inactive)$")

class Item(BaseModel):
    id: int
    name: str
    description: Optional[str]
    status: str

# ── Middleware: request counter ────────────────────────────────────────────────
@app.middleware("http")
async def count_requests(request, call_next):
    global _request_count
    _request_count += 1
    response = await call_next(request)
    return response

# ── Probes ─────────────────────────────────────────────────────────────────────
@app.get("/health", tags=["Probes"], summary="Liveness probe")
async def health():
    """Kubernetes liveness probe – returns 200 if the process is alive."""
    return {"status": "ok", "version": APP_VERSION, "environment": ENVIRONMENT}

@app.get("/ready", tags=["Probes"], summary="Readiness probe")
async def ready():
    """Kubernetes readiness probe – returns 200 when the app can serve traffic."""
    return {"status": "ready", "uptime_seconds": round(time.time() - START_TIME, 1)}

# ── Prometheus-compatible metrics ──────────────────────────────────────────────
@app.get("/metrics", tags=["Observability"], summary="Prometheus metrics")
async def metrics():
    """
    Exposes basic Prometheus text-format metrics.
    In production, use the 'prometheus-fastapi-instrumentator' library for richer metrics.
    """
    uptime = round(time.time() - START_TIME, 1)
    lines = [
        "# HELP api_requests_total Total number of HTTP requests received",
        "# TYPE api_requests_total counter",
        f'api_requests_total{{env="{ENVIRONMENT}"}} {_request_count}',
        "# HELP api_uptime_seconds Seconds since the process started",
        "# TYPE api_uptime_seconds gauge",
        f"api_uptime_seconds {uptime}",
        "# HELP api_items_total Number of items currently in the store",
        "# TYPE api_items_total gauge",
        f"api_items_total {len(_items)}",
    ]
    from fastapi.responses import PlainTextResponse
    return PlainTextResponse("\n".join(lines) + "\n", media_type="text/plain; version=0.0.4")

# ── Items CRUD ─────────────────────────────────────────────────────────────────
@app.get("/api/items", response_model=List[Item], tags=["Items"])
async def list_items(status: Optional[str] = None):
    """Return all items, optionally filtered by status."""
    items = list(_items.values())
    if status:
        items = [i for i in items if i["status"] == status]
    logger.info("list_items called, returning %d items", len(items))
    return items

@app.post("/api/items", response_model=Item, status_code=status.HTTP_201_CREATED, tags=["Items"])
async def create_item(payload: ItemCreate):
    """Create a new item."""
    global _next_id
    item = {"id": _next_id, **payload.model_dump()}
    _items[_next_id] = item
    _next_id += 1
    logger.info("Created item id=%d name=%s", item["id"], item["name"])
    return item

@app.get("/api/items/{item_id}", response_model=Item, tags=["Items"])
async def get_item(item_id: int):
    """Fetch a single item by ID."""
    if item_id not in _items:
        raise HTTPException(status_code=404, detail=f"Item {item_id} not found")
    return _items[item_id]

@app.patch("/api/items/{item_id}", response_model=Item, tags=["Items"])
async def update_item(item_id: int, payload: ItemUpdate):
    """Partially update an item."""
    if item_id not in _items:
        raise HTTPException(status_code=404, detail=f"Item {item_id} not found")
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    _items[item_id].update(updates)
    logger.info("Updated item id=%d fields=%s", item_id, list(updates.keys()))
    return _items[item_id]

@app.delete("/api/items/{item_id}", status_code=status.HTTP_204_NO_CONTENT, tags=["Items"])
async def delete_item(item_id: int):
    """Delete an item."""
    if item_id not in _items:
        raise HTTPException(status_code=404, detail=f"Item {item_id} not found")
    del _items[item_id]
    logger.info("Deleted item id=%d", item_id)

# ── Entry point ────────────────────────────────────────────────────────────────
if __name__ == "__main__":
    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=False)
