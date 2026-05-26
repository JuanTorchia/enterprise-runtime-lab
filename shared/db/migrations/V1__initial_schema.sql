CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

CREATE TABLE customer (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  tier TEXT NOT NULL CHECK (tier IN ('STANDARD', 'PRIORITY', 'ENTERPRISE')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE location (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  country TEXT NOT NULL
);

CREATE TABLE route (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code TEXT NOT NULL UNIQUE,
  origin_location_id UUID NOT NULL REFERENCES location(id),
  destination_location_id UUID NOT NULL REFERENCES location(id)
);

CREATE TABLE route_leg (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  route_id UUID NOT NULL REFERENCES route(id) ON DELETE CASCADE,
  sequence_number INTEGER NOT NULL,
  origin_location_id UUID NOT NULL REFERENCES location(id),
  destination_location_id UUID NOT NULL REFERENCES location(id),
  planned_minutes INTEGER NOT NULL CHECK (planned_minutes > 0),
  UNIQUE(route_id, sequence_number)
);

CREATE TABLE shipment (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tracking_id TEXT NOT NULL UNIQUE,
  customer_id UUID NOT NULL REFERENCES customer(id),
  route_id UUID NOT NULL REFERENCES route(id),
  status TEXT NOT NULL CHECK (status IN ('CREATED', 'IN_TRANSIT', 'CUSTOMS_HOLD', 'DELAYED', 'DELIVERED')),
  promised_delivery_at TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE shipment_event (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  shipment_id UUID NOT NULL REFERENCES shipment(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('RECEIVED', 'LOADED', 'DEPARTED', 'ARRIVED', 'CUSTOMS_HOLD', 'DELAYED', 'DELIVERED')),
  location_id UUID NOT NULL REFERENCES location(id),
  occurred_at TIMESTAMPTZ NOT NULL,
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE shipment_snapshot (
  shipment_id UUID PRIMARY KEY REFERENCES shipment(id) ON DELETE CASCADE,
  last_event_type TEXT NOT NULL,
  last_location_id UUID NOT NULL REFERENCES location(id),
  eta_at TIMESTAMPTZ NOT NULL,
  delay_minutes INTEGER NOT NULL DEFAULT 0,
  is_delayed BOOLEAN NOT NULL DEFAULT false,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_shipment_customer_status ON shipment(customer_id, status);
CREATE INDEX idx_shipment_promised_delivery ON shipment(promised_delivery_at);
CREATE INDEX idx_shipment_event_shipment_time ON shipment_event(shipment_id, occurred_at DESC);
CREATE INDEX idx_snapshot_delayed ON shipment_snapshot(is_delayed, delay_minutes DESC);
