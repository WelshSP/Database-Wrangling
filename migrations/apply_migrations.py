#!/usr/bin/env python3
"""Apply the same schema migrations to production or development RDS endpoints.

The runner substitutes {{PLACEHOLDER}} tokens from environment variables and then
executes the SQL statements in the supplied files. It is meant to guarantee that the
prod and dev databases remain schema-identical.
"""

import argparse
import os
import re

import pymysql

PLACEHOLDERS = {
    "APP_WRITER_PASSWORD": os.environ.get("APP_WRITER_PASSWORD", ""),
    "APP_READER_PASSWORD": os.environ.get("APP_READER_PASSWORD", ""),
    "APP_DEV_PASSWORD": os.environ.get("APP_DEV_PASSWORD", ""),
}


def _split_host_port(endpoint: str):
    if ":" in endpoint:
        host, port = endpoint.rsplit(":", 1)
        return host, int(port)
    return endpoint, 3306


def _load_and_render(path: str) -> str:
    with open(path, "r", encoding="utf-8") as fh:
        raw = fh.read()
    for key, value in PLACEHOLDERS.items():
        raw = raw.replace(f"{{{{{key}}}}}", value)
    return raw


def apply(endpoint: str, port: int, admin_user: str, admin_password: str,
          database: str, files: list[str]):
    host, parsed_port = _split_host_port(endpoint)
    if port is None:
        port = parsed_port

    conn = pymysql.connect(
        host=host,
        port=port,
        user=admin_user,
        password=admin_password,
        charset="utf8mb4",
        autocommit=False,
    )
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"CREATE DATABASE IF NOT EXISTS `{database}` "
                f"CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
            )
            cur.execute(f"USE `{database}`")

            for path in files:
                raw = _load_and_render(path)
                # Split on semicolons; ignore empty statements.
                statements = [s.strip() for s in raw.split(";") if s.strip()]
                for statement in statements:
                    cur.execute(statement)

        conn.commit()
        print(f"Migrations applied successfully to {host}:{port}/{database}")
    finally:
        conn.close()


def main():
    parser = argparse.ArgumentParser(description="Apply RDS schema migrations")
    parser.add_argument("--endpoint", required=True,
                        help="RDS endpoint with optional port, e.g. db-host:3306")
    parser.add_argument("--port", type=int, default=3306)
    parser.add_argument("--admin-user", default="admin")
    parser.add_argument("--admin-password", default=os.environ.get("DB_MASTER_PASSWORD", ""))
    parser.add_argument("--database", default="hub_app")
    parser.add_argument("--files", required=True,
                        help="Comma-separated list of SQL files to run")
    args = parser.parse_args()

    file_list = [f.strip() for f in args.files.split(",") if f.strip()]
    apply(args.endpoint, args.port, args.admin_user, args.admin_password,
          args.database, file_list)


if __name__ == "__main__":
    main()
