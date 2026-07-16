from __future__ import annotations

import os
from contextlib import contextmanager
from datetime import datetime
from urllib.parse import quote_plus

from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker

load_dotenv()


def _build_database_url() -> str:
    endpoint = os.getenv("DB_ENDPOINT", "localhost:3306")
    if ":" in endpoint:
        host, port = endpoint.rsplit(":", 1)
    else:
        host, port = endpoint, "3306"
    user = os.getenv("DB_USER")
    password = os.getenv("DB_PASSWORD")
    db_name = os.getenv("DB_NAME", "hub_app")

    if not user or not password:
        raise RuntimeError("DB_USER and DB_PASSWORD must be set in the environment")

    return (
        f"mysql+pymysql://{quote_plus(user)}:{quote_plus(password)}"
        f"@{host}:{port}/{db_name}?charset=utf8mb4"
    )


DATABASE_URL = _build_database_url()

engine = create_engine(
    DATABASE_URL,
    pool_size=10,
    max_overflow=20,
    pool_recycle=3600,
    pool_pre_ping=True,
    future=True,
)

SessionLocal = sessionmaker(bind=engine)
app = FastAPI(title="Database Wrangling Backend")


@contextmanager
def get_db():
    """Yield a transactional SQLAlchemy session with automatic rollback on failure."""
    session = SessionLocal()
    try:
        yield session
        session.commit()
    except Exception:
        session.rollback()
        raise
    finally:
        session.close()


class OrderItemIn(BaseModel):
    sku: str = Field(..., max_length=64)
    quantity: int = Field(..., gt=0)
    unit_cents: int = Field(..., ge=0)


class OrderIn(BaseModel):
    customer_id: int = Field(..., gt=0)
    status: str = Field(default="pending", max_length=32)
    total_cents: int = Field(..., ge=0)
    items: list[OrderItemIn] | None = None


class OrderItemOut(BaseModel):
    id: int
    order_id: int
    sku: str
    quantity: int
    unit_cents: int


class OrderOut(BaseModel):
    id: int
    customer_id: int
    status: str
    total_cents: int
    created_at: datetime


@app.post("/orders", response_model=dict)
def create_orders(orders: list[OrderIn]):
    """Create one or many orders, plus their line items, in a single transaction.

    Uses explicit short transactions and batch inserts for line items to minimize
    lock duration on the hot `orders` and `order_items` tables.
    """
    if not orders:
        raise HTTPException(status_code=400, detail="At least one order is required")

    order_ids = []
    with get_db() as session:
        for order in orders:
            result = session.execute(
                text(
                    "INSERT INTO orders (customer_id, status, total_cents) "
                    "VALUES (:customer_id, :status, :total_cents)"
                ),
                {
                    "customer_id": order.customer_id,
                    "status": order.status,
                    "total_cents": order.total_cents,
                },
            )
            order_id = result.lastrowid
            order_ids.append(order_id)

            if order.items:
                item_params = [
                    {
                        "order_id": order_id,
                        "sku": item.sku,
                        "quantity": item.quantity,
                        "unit_cents": item.unit_cents,
                    }
                    for item in order.items
                ]
                session.execute(
                    text(
                        "INSERT INTO order_items (order_id, sku, quantity, unit_cents) "
                        "VALUES (:order_id, :sku, :quantity, :unit_cents)"
                    ),
                    item_params,
                )

    return {"order_ids": order_ids, "count": len(order_ids)}


@app.get("/orders")
def list_orders(
    customer_id: int = Query(..., gt=0),
    limit: int = Query(20, le=100),
    status: str | None = None,
):
    """List recent orders for a customer using the covering index on (customer_id)."""
    params: dict[str, object] = {"customer_id": customer_id, "limit": limit}
    query = (
        "SELECT o.id, o.customer_id, o.status, o.total_cents, o.created_at "
        "FROM orders o WHERE o.customer_id = :customer_id"
    )

    if status:
        query += " AND o.status = :status"
        params["status"] = status

    query += " ORDER BY o.created_at DESC LIMIT :limit"

    with get_db() as session:
        rows = session.execute(text(query), params).mappings().all()
    return {"orders": [dict(row) for row in rows]}


@app.get("/orders/{order_id}/items")
def get_order_items(order_id: int):
    """Fetch line items for an order; uses the `idx_order_items_order_id` index."""
    with get_db() as session:
        rows = session.execute(
            text(
                "SELECT id, order_id, sku, quantity, unit_cents "
                "FROM order_items WHERE order_id = :order_id"
            ),
            {"order_id": order_id},
        ).mappings().all()
    return {"order_id": order_id, "items": [dict(row) for row in rows]}
