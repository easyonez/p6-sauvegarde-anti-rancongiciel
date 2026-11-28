\connect boutique

CREATE SCHEMA supervision;
CREATE TABLE supervision.battement (
  id bigserial PRIMARY KEY,
  t  timestamptz NOT NULL DEFAULT clock_timestamp()
);
