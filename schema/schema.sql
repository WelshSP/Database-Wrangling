-- Reference schema shared between production and development databases.
-- Run this through the migration runner or apply it manually with:
--     mysql -h <endpoint> -u admin -p < schema/schema.sql

CREATE DATABASE IF NOT EXISTS hub_app
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE hub_app;

CREATE TABLE IF NOT EXISTS orders (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  customer_id BIGINT UNSIGNED NOT NULL,
  status VARCHAR(32) NOT NULL DEFAULT 'pending',
  total_cents INT UNSIGNED NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  KEY idx_orders_customer_id (customer_id),
  KEY idx_orders_status_created (status, created_at),
  KEY idx_orders_created (created_at),
  CONSTRAINT chk_orders_status CHECK (status IN ('pending','paid','shipped','cancelled')),
  CONSTRAINT chk_orders_total_cents CHECK (total_cents >= 0)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;

CREATE TABLE IF NOT EXISTS order_items (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  order_id BIGINT UNSIGNED NOT NULL,
  sku VARCHAR(64) NOT NULL,
  quantity INT UNSIGNED NOT NULL,
  unit_cents INT UNSIGNED NOT NULL,
  KEY idx_order_items_order_id (order_id),
  KEY idx_order_items_sku (sku),
  CONSTRAINT fk_order_items_order
    FOREIGN KEY (order_id) REFERENCES orders(id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT chk_order_items_quantity CHECK (quantity > 0),
  CONSTRAINT chk_order_items_unit_cents CHECK (unit_cents >= 0)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;

CREATE TABLE IF NOT EXISTS events (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  entity_type VARCHAR(64) NOT NULL,
  entity_id BIGINT UNSIGNED NOT NULL,
  event_type VARCHAR(64) NOT NULL,
  payload JSON,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id, created_at),
  KEY idx_events_entity (entity_type, entity_id, created_at),
  KEY idx_events_type_created (event_type, created_at),
  CONSTRAINT chk_events_entity_type CHECK (entity_type <> ''),
  CONSTRAINT chk_events_event_type CHECK (event_type <> '')
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC
PARTITION BY RANGE (TO_DAYS(created_at)) (
  PARTITION p_future VALUES LESS THAN MAXVALUE
);
