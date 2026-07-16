#!/usr/bin/env python3
"""Export data from a MySQL database into a JSON snapshot.

Reads from the production read replica or any other endpoint. The snapshot
preserves parent/child ordering so it can be imported into the dev database
without violating foreign-key constraints.
"""

import argparse
import json
import os
from datetime import datetime
from decimal import Decimal
from typing import Any

import pymysql

TABLES = ["orders", "order_items", "events"]


def _connect(endpoint: str, port: int, user: str, password: str, database: str | None = None):
    host = endpoint.split(":")[0] if ":" in endpoint else endpoint
    return pymysql.connect(
        host=host,
        port=port,
        user=user,
        password=password,
        database=database,
        charset="utf8mb4",
        cursorclass=pymysql.cursors.DictCursor,
    )


def _serialize(value: Any, column: str) -> Any:
    if isinstance(value, datetime):
        return value.isoformat()
    if isinstance(value, Decimal):
        return int(value) if value % 1 == 0 else float(value)
    if column == "payload" and isinstance(value, str):
        return json.loads(value) if value else None
    return value


def _default(obj: Any) -> Any:
    if isinstance(obj, datetime):
        return obj.isoformat()
    if isinstance(obj, Decimal):
        return int(obj) if obj % 1 == 0 else float(obj)
    raise TypeError(f"Object of type {type(obj)} is not JSON serializable")


def _fetch_table(cur, table: str, order_ids: tuple[int, ...] | None,
                 where: str | None) -> list[dict]:
    """Return serialized rows for one table, applying an optional WHERE clause."""
    query = f"SELECT * FROM `{table}`"
    params: tuple[Any, ...] = ()

    if table == "order_items" and order_ids:
        placeholders = ", ".join(["%s"] * len(order_ids))
        query += f" WHERE order_id IN ({placeholders})"
        params = order_ids
    elif where and table in ("orders", "events"):
        query += f" WHERE {where}"

    query += " ORDER BY id"
    cur.execute(query, params)
    return [{k: _serialize(v, k) for k, v in row.items()} for row in cur.fetchall()]


def export_data(endpoint: str, port: int, user: str, password: str,
                database: str, output: str, where: str | None = None):
    conn = _connect(endpoint, port, user, password, database)
    snapshot = {"database": database, "tables": {}}
    try:
        with conn.cursor() as cur:
            # Orders first; child rows are filtered to the exported parent set.
            snapshot["tables"]["orders"] = _fetch_table(cur, "orders", None, where)
            order_ids = tuple(int(r["id"]) for r in snapshot["tables"]["orders"])
            print(f"Exported {len(order_ids)} rows from `orders`")

            snapshot["tables"]["order_items"] = _fetch_table(cur, "order_items", order_ids, where)
            print(f"Exported {len(snapshot['tables']['order_items'])} rows from `order_items`")

            snapshot["tables"]["events"] = _fetch_table(cur, "events", None, where)
            print(f"Exported {len(snapshot['tables']['events'])} rows from `events`")
    finally:
        conn.close()

    with open(output, "w", encoding="utf-8") as fh:
        json.dump(snapshot, fh, indent=2, default=_default)
    print(f"Snapshot written to {output}")


def main():
    parser = argparse.ArgumentParser(description="Export RDS MySQL data to JSON")
    parser.add_argument("--endpoint", required=True, help="Database host[:port]")
    parser.add_argument("--port", type=int, default=3306)
    parser.add_argument("--user", default=os.environ.get("DB_USER", ""))
    parser.add_argument("--password", default=os.environ.get("DB_PASSWORD", ""))
    parser.add_argument("--database", default="hub_app")
    parser.add_argument("--output", default="snapshot.json")
    parser.add_argument("--where", help="Optional WHERE clause for orders and events")
    args = parser.parse_args()

    export_data(args.endpoint, args.port, args.user, args.password,
                args.database, args.output, args.where)


if __name__ == "__main__":
    main()
