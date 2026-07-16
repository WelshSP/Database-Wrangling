#!/usr/bin/env python3
"""Import a JSON snapshot into a MySQL database.

Inserts parent rows (`orders`) before child rows (`order_items`) and applies the
whole load inside a single transaction, so foreign-key and CHECK constraints are
enforced as a unit. Use `--clear` to remove existing data before loading.
"""

import argparse
import json
import os
from datetime import datetime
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
        autocommit=False,
    )


def _prepare(row: dict, columns: list[str]) -> tuple:
    values = []
    for col in columns:
        value = row.get(col)
        # Convert JSON objects back to strings for MySQL JSON columns.
        if col == "payload" and isinstance(value, (dict, list)):
            value = json.dumps(value)
        values.append(value)
    return tuple(values)


def import_data(endpoint: str, port: int, user: str, password: str,
                database: str, input_file: str, clear: bool = False):
    with open(input_file, "r", encoding="utf-8") as fh:
        snapshot = json.load(fh)

    if snapshot.get("database") and snapshot["database"] != database:
        print(f"Warning: snapshot database {snapshot['database']} differs from target {database}")

    conn = _connect(endpoint, port, user, password, database)
    try:
        with conn.cursor() as cur:
            if clear:
                # Delete children before parents to respect foreign keys.
                cur.execute("DELETE FROM `order_items`")
                cur.execute("DELETE FROM `events`")
                cur.execute("DELETE FROM `orders`")
                print("Cleared existing data.")

            for table in TABLES:
                rows = snapshot["tables"].get(table, [])
                if not rows:
                    continue

                columns = list(rows[0].keys())
                col_list = ", ".join(f"`{c}`" for c in columns)
                placeholders = ", ".join(["%s"] * len(columns))
                sql = f"INSERT INTO `{table}` ({col_list}) VALUES ({placeholders})"

                values = [_prepare(row, columns) for row in rows]
                cur.executemany(sql, values)
                print(f"Inserted {cur.rowcount} rows into `{table}`")

        conn.commit()
        print("Import committed successfully.")
    except Exception as exc:
        conn.rollback()
        raise RuntimeError(f"Import failed and was rolled back: {exc}") from exc
    finally:
        conn.close()


def main():
    parser = argparse.ArgumentParser(description="Import RDS MySQL data from JSON snapshot")
    parser.add_argument("--endpoint", required=True, help="Database host[:port]")
    parser.add_argument("--port", type=int, default=3306)
    parser.add_argument("--user", default=os.environ.get("DB_USER", ""))
    parser.add_argument("--password", default=os.environ.get("DB_PASSWORD", ""))
    parser.add_argument("--database", default="hub_app")
    parser.add_argument("--input", default="snapshot.json")
    parser.add_argument("--clear", action="store_true", help="Delete existing rows before import")
    args = parser.parse_args()

    import_data(args.endpoint, args.port, args.user, args.password,
                args.database, args.input, args.clear)


if __name__ == "__main__":
    main()
