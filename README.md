# Database Wrangling

A production-ready reference for isolating, securing, and optimizing relational database workloads on AWS RDS. This repository provisions a MySQL 8.4 primary database and a parallel development database that share the exact same schema, while enforcing least-privilege network access and separating read and write traffic.

## 1. The Problem Statement

Manual environment setups lead to configuration drift and security vulnerabilities: developer laptops and staging containers end up sharing production credentials, schema changes are applied by hand, and slow, unindexed queries escalate into table locks and replication lag. This project demonstrates how to wrangle that chaos with Terraform-controlled RDS infrastructure, versioned schema migrations, and an optimized Python service that explicitly separates read and write roles while keeping the development and production data models identical.

## 2. The Architecture

- **AWS RDS MySQL 8.4 Multi-AZ (prod)**
  - Used for the primary, writable production database to get automatic failover, synchronous standby replication, and zero committed-data loss during an AZ outage.
- **AWS RDS MySQL 8.4 Single-AZ (dev)**
  - A smaller, isolated development database. It keeps the same schema as production but is reachable only from the dedicated dev server security group, preventing accidental cross-environment writes.
- **Production read replica**
  - Offloads read traffic from the primary. Staging containers and the dedicated dev server connect to this replica, while production containers connect to the primary for writes.
- **VPC + security groups**
  - Security groups are the firewall layer. The prod primary only allows port 3306 from the production compute security group. The prod read replica allows 3306 from production, staging, and the dev-server security groups. The dev DB only allows 3306 from the dev-server security group.
- **Separate DB roles / credentials**
  - `app_writer` is granted `SELECT/INSERT/UPDATE/DELETE` on the prod primary and is mounted only into production containers. `app_reader` is granted `SELECT` only and is used by staging and the dev server. `app_dev` has full privileges on the dev database. Role separation, combined with security-group controls, enforces the read/write boundary even if credentials leak between environments.
- **Versioned schema migrations**
  - `migrations/` contains Flyway-style SQL files and a small Python runner that executes the same scripts against both the prod and dev endpoints. This guarantees identical schema definitions.
- **Optimized table design**
  - The `orders`/`order_items` tables use `InnoDB` with composite, covering indexes on the most common query paths. `CHECK` constraints and foreign keys enforce data integrity at the database layer, not in application code. The `events` table is range-partitioned on `created_at` so time-bound scans prune partitions instead of locking the whole table.
- **Python backend service**
  - A FastAPI + SQLAlchemy service demonstrates connection pooling, batch inserts, explicit transactions, and the use of role-specific database users. It also shows how to avoid the "bad query" patterns that caused the original locking issues.
- **Import / export tooling**
  - `scripts/export.py` and `scripts/import.py` dump and reload data in parent-before-child order inside a single transaction, preserving referential integrity and demonstrating safe RDS data movement.

## 3. How to Run It

### Prerequisites

- Terraform >= 1.5
- AWS CLI configured with credentials that can create RDS, VPC, and EC2/Security Group resources
- Python 3.11+ with `pip`
- A default VPC in the target AWS region (the Terraform code discovers it automatically)

### 3.1 Deploy the infrastructure

```powershell
git clone <your-repo>
cd database-wrangling/terraform
$env:TF_VAR_region = "us-west-2"
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

After apply completes, Terraform will print the prod primary endpoint, prod read-replica endpoint, and dev database endpoint. Save these; you will need them for migrations and the backend.

### 3.2 Create application users

The migration runner substitutes placeholders with environment variables and applies the same SQL to both endpoints.

```powershell
cd ..\migrations
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
$env:DB_ENDPOINT = "<prod-primary-endpoint>"
$env:DB_MASTER_USER = "admin"
$env:DB_MASTER_PASSWORD = "<from terraform output>"
$env:APP_WRITER_PASSWORD = "$( -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 24 | % {[char]$_}) )"
$env:APP_READER_PASSWORD = "$( -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 24 | % {[char]$_}) )"
$env:APP_DEV_PASSWORD     = "$( -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 24 | % {[char]$_}) )"
python apply_migrations.py --endpoint $env:DB_ENDPOINT --database hub_app --files V1__initial_schema.sql,V2__app_users.sql
```

Repeat for the dev endpoint, keeping the same `V1__initial_schema.sql` but using `APP_DEV_PASSWORD` for the dev connection. The runner will create the `app_dev` user with full privileges.

### 3.3 Run the Python backend

```powershell
cd ..\backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env
# Edit .env and set DB_ENDPOINT, DB_USER, DB_PASSWORD, and DB_ROLE (writer / reader / dev)
uvicorn main:app --reload
```

The service exposes:
- `POST /orders`  – create one or many orders (uses `app_writer`)
- `GET  /orders`  – list recent orders for a customer (uses `app_reader` / `app_dev`)

### 3.4 Export and import data

The `scripts/` directory demonstrates safe RDS data movement with integrity preserved.

```powershell
cd ..\scripts
pip install -r requirements.txt
# Export from the production read replica with a read-only user
$env:DB_USER = "app_reader"
$env:DB_PASSWORD = "<app_reader_password>"
python export.py --endpoint <prod-replica-endpoint> --database hub_app --output snapshot.json

# Load the snapshot into the isolated dev database
$env:DB_USER = "admin"
$env:DB_PASSWORD = "<dev-master-password>"
python import.py --endpoint <dev-endpoint> --database hub_app --input snapshot.json --clear
```

The exporter collects `orders` first, then filters `order_items` to the exported parent set so the snapshot never violates the `fk_order_items_order` foreign key. The importer deletes child rows before parent rows, inserts parents before children, and wraps the whole load in one transaction so a failure rolls everything back cleanly.

### 3.5 Query and schema optimization highlights

The schema avoids the original locking problems in several ways:
- **`orders` uses a composite index on `(status, created_at)`**, turning broad status/date scans into index-range reads instead of full-table scans.
- **`order_items` indexes `order_id` and `sku`**, so joins and inventory lookups use covering index reads.
- **`events` is partitioned by `created_at`**, so analytics queries restricted to a date range touch only relevant partitions, drastically lowering lock contention and I/O.
- **Writes use explicit, short transactions** and update rows by primary key, preventing long-held locks and deadlock storms.
- **Batch inserts** are used in the Python service to reduce round-trips and lock duration on hot tables.
- **CHECK constraints** on `orders.status`, `orders.total_cents`, `order_items.quantity`, and `order_items.unit_cents` prevent invalid data from ever reaching the tables.

### 3.6 Teardown

```powershell
cd ..\terraform
terraform destroy
```

This removes the RDS instances, security groups, and subnet groups created by this project.
