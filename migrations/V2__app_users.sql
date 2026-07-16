USE hub_app;

CREATE USER IF NOT EXISTS 'app_writer'@'%'
  IDENTIFIED WITH caching_sha2_password BY '{{APP_WRITER_PASSWORD}}';

CREATE USER IF NOT EXISTS 'app_reader'@'%'
  IDENTIFIED WITH caching_sha2_password BY '{{APP_READER_PASSWORD}}';

CREATE USER IF NOT EXISTS 'app_dev'@'%'
  IDENTIFIED WITH caching_sha2_password BY '{{APP_DEV_PASSWORD}}';

-- Production containers get read + write access.
GRANT SELECT, INSERT, UPDATE, DELETE ON hub_app.* TO 'app_writer'@'%';

-- Staging and the dedicated dev server get read-only access to the production read replica.
GRANT SELECT ON hub_app.* TO 'app_reader'@'%';

-- Dev server has full control over the isolated development database.
GRANT ALL PRIVILEGES ON hub_app.* TO 'app_dev'@'%';

FLUSH PRIVILEGES;
