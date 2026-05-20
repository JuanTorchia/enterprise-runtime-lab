TRUNCATE shipment_snapshot, shipment_event, shipment, route_leg, route, location, customer RESTART IDENTITY CASCADE;

INSERT INTO customer (id, name, tier)
SELECT gen_random_uuid(),
       'Customer ' || lpad(i::text, 4, '0'),
       CASE i % 3 WHEN 0 THEN 'ENTERPRISE' WHEN 1 THEN 'PRIORITY' ELSE 'STANDARD' END
FROM generate_series(1, 100) AS i;

INSERT INTO location (id, code, name, country) VALUES
('10000000-0000-0000-0000-000000000001', 'BUE', 'Buenos Aires', 'AR'),
('10000000-0000-0000-0000-000000000002', 'SCL', 'Santiago', 'CL'),
('10000000-0000-0000-0000-000000000003', 'LIM', 'Lima', 'PE'),
('10000000-0000-0000-0000-000000000004', 'MVD', 'Montevideo', 'UY'),
('10000000-0000-0000-0000-000000000005', 'GRU', 'Sao Paulo', 'BR'),
('10000000-0000-0000-0000-000000000006', 'BOG', 'Bogota', 'CO'),
('10000000-0000-0000-0000-000000000007', 'UIO', 'Quito', 'EC'),
('10000000-0000-0000-0000-000000000008', 'ASU', 'Asuncion', 'PY');

INSERT INTO route (id, code, origin_location_id, destination_location_id) VALUES
('20000000-0000-0000-0000-000000000001', 'BUE-SCL-LIM', '10000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000003'),
('20000000-0000-0000-0000-000000000002', 'BUE-MVD', '10000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000004'),
('20000000-0000-0000-0000-000000000003', 'GRU-BOG-UIO', '10000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000007'),
('20000000-0000-0000-0000-000000000004', 'BUE-ASU-GRU', '10000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000005');

INSERT INTO route_leg (route_id, sequence_number, origin_location_id, destination_location_id, planned_minutes) VALUES
('20000000-0000-0000-0000-000000000001', 1, '10000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000002', 1200),
('20000000-0000-0000-0000-000000000001', 2, '10000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000003', 1440),
('20000000-0000-0000-0000-000000000002', 1, '10000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000004', 480),
('20000000-0000-0000-0000-000000000003', 1, '10000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000006', 2160),
('20000000-0000-0000-0000-000000000003', 2, '10000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000007', 900),
('20000000-0000-0000-0000-000000000004', 1, '10000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000008', 720),
('20000000-0000-0000-0000-000000000004', 2, '10000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000005', 1320);

WITH numbered AS (
  SELECT i,
         'TRK-' || lpad(i::text, 8, '0') AS tracking_id,
         row_number() OVER (ORDER BY c.name) AS customer_ordinal,
         c.id AS customer_id
  FROM generate_series(1, 100000) AS i
  JOIN LATERAL (
    SELECT id, name
    FROM customer
    ORDER BY name
    OFFSET ((i - 1) % 100)
    LIMIT 1
  ) c ON true
)
INSERT INTO shipment (id, tracking_id, customer_id, route_id, status, promised_delivery_at, created_at)
SELECT gen_random_uuid(),
       tracking_id,
       customer_id,
       ('20000000-0000-0000-0000-00000000000' || (((i - 1) % 4) + 1))::uuid,
       CASE
         WHEN i % 11 = 0 THEN 'CUSTOMS_HOLD'
         WHEN i % 7 = 0 THEN 'DELAYED'
         WHEN i % 5 = 0 THEN 'DELIVERED'
         ELSE 'IN_TRANSIT'
       END,
       '2026-05-20T12:00:00Z'::timestamptz + (i % 240) * interval '15 minutes',
       '2026-05-01T08:00:00Z'::timestamptz + (i % 720) * interval '10 minutes'
FROM numbered;

INSERT INTO shipment_event (shipment_id, type, location_id, occurred_at)
SELECT s.id,
       'RECEIVED',
       '10000000-0000-0000-0000-000000000001',
       s.created_at + interval '15 minutes'
FROM shipment s;

INSERT INTO shipment_event (shipment_id, type, location_id, occurred_at)
SELECT s.id,
       CASE s.status WHEN 'DELAYED' THEN 'DELAYED' WHEN 'DELIVERED' THEN 'DELIVERED' WHEN 'CUSTOMS_HOLD' THEN 'CUSTOMS_HOLD' ELSE 'DEPARTED' END,
       ('10000000-0000-0000-0000-00000000000' || (((abs(('x' || substr(md5(s.tracking_id), 1, 8))::bit(32)::int) % 8) + 1)))::uuid,
       s.created_at + interval '3 hours'
FROM shipment s;

INSERT INTO shipment_snapshot (shipment_id, last_event_type, last_location_id, eta_at, delay_minutes, is_delayed)
SELECT s.id,
       CASE s.status WHEN 'DELAYED' THEN 'DELAYED' WHEN 'DELIVERED' THEN 'DELIVERED' WHEN 'CUSTOMS_HOLD' THEN 'CUSTOMS_HOLD' ELSE 'DEPARTED' END,
       ('10000000-0000-0000-0000-00000000000' || (((abs(('x' || substr(md5(s.tracking_id), 1, 8))::bit(32)::int) % 8) + 1)))::uuid,
       s.promised_delivery_at + CASE WHEN s.status = 'DELAYED' THEN ((60 + (abs(('x' || substr(md5(s.tracking_id), 9, 8))::bit(32)::int) % 720)) * interval '1 minute') ELSE interval '0 minutes' END,
       CASE WHEN s.status = 'DELAYED' THEN 60 + (abs(('x' || substr(md5(s.tracking_id), 9, 8))::bit(32)::int) % 720) ELSE 0 END,
       s.status = 'DELAYED'
FROM shipment s;

SELECT COUNT(*) AS seeded_shipments FROM shipment;
