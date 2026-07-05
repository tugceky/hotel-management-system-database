-- =========================================================
-- 02_seed.sql — Initial Population (seed)
-- =========================================================
BEGIN;

-- LOOKUPS
INSERT INTO room_class(class_name) VALUES
  ('economy'), ('standard'), ('deluxe')
ON CONFLICT DO NOTHING;

INSERT INTO bed_type(bed_type_name, num_beds) VALUES
  ('single', 1),
  ('double', 2)
ON CONFLICT DO NOTHING;

INSERT INTO room_status(status_name) VALUES
  ('available'), ('reserved'), ('occupied')
ON CONFLICT DO NOTHING;

INSERT INTO payment_type(payment_method) VALUES
  ('cash'), ('credit_card'), ('bank_card'), ('online')
ON CONFLICT DO NOTHING;

-- ✅ attribute name fixed
INSERT INTO payment_status(payment_status_name) VALUES
  ('pending'), ('paid'), ('cancelled')
ON CONFLICT DO NOTHING;

INSERT INTO booking_status(booking_status_name) VALUES
  ('active'), ('cancelled'), ('checked_in'), ('completed')
ON CONFLICT DO NOTHING;

INSERT INTO addon(addon_name, addon_price) VALUES
  ('breakfast', 150.00),
  ('spa', 500.00),
  ('room_service', 250.00)
ON CONFLICT DO NOTHING;

INSERT INTO feature(feature_name) VALUES
  ('Wi-Fi'), ('Balcony'), ('Sea View'), ('Air Conditioner')
ON CONFLICT DO NOTHING;

-- RATE
WITH c AS (
  SELECT
    (SELECT class_id FROM room_class WHERE class_name='economy')  AS eco,
    (SELECT class_id FROM room_class WHERE class_name='standard') AS std,
    (SELECT class_id FROM room_class WHERE class_name='deluxe')   AS dlx
)
INSERT INTO rate(class_id, room_capacity, base_price)
SELECT * FROM (
  VALUES
    ((SELECT eco FROM c), 1,  80.00),
    ((SELECT eco FROM c), 2, 140.00),
    ((SELECT std FROM c), 1, 100.00),
    ((SELECT std FROM c), 2, 400.00),
    ((SELECT std FROM c), 3, 550.00),
    ((SELECT dlx FROM c), 2, 650.00),
    ((SELECT dlx FROM c), 3, 800.00),
    ((SELECT dlx FROM c), 4, 950.00)
) AS t(class_id, room_capacity, base_price)
ON CONFLICT DO NOTHING;
COMMIT;

-- EMPLOYEE
INSERT INTO employee(first_name,last_name,role,phone_number,salary,employee_image)
VALUES
  ('Ayse','Kaya','receptionist','+90-500-111-1111',30000,NULL),
  ('Mehmet','Demir','manager','+90-500-222-2222',50000,NULL)
ON CONFLICT DO NOTHING;

-- ✅ GUEST attribute name fixed
INSERT INTO guest(first_name,last_name,national_id_number,email_address,phone_number,image_of_id)
VALUES
  ('Elif','Yilmaz','11111111111','elif@example.com','+90-532-111-2233',NULL),
  ('Ahmet','Can','22222222222','ahmet@example.com','+90-532-333-4455',NULL),
  ('Zeynep','Aydin','33333333333','zeynep@example.com','+90-533-888-9900',NULL)
ON CONFLICT DO NOTHING;

-- ROOM
WITH ids AS (
  SELECT
    (SELECT bed_type_id FROM bed_type WHERE bed_type_name='single') AS bt_single,
    (SELECT bed_type_id FROM bed_type WHERE bed_type_name='double') AS bt_double,
    (SELECT class_id FROM room_class WHERE class_name='economy')     AS c_eco,
    (SELECT class_id FROM room_class WHERE class_name='standard')    AS c_std,
    (SELECT class_id FROM room_class WHERE class_name='deluxe')      AS c_dlx,
    (SELECT status_id FROM room_status WHERE status_name='available') AS s_avail
)
INSERT INTO room(room_number,floor_number,bed_type_id,class_id,status_id,room_capacity,room_image)
SELECT * FROM (
  VALUES
    (101,1,(SELECT bt_single FROM ids),(SELECT c_eco FROM ids),(SELECT s_avail FROM ids),1,NULL::bytea),
    (102,1,(SELECT bt_double FROM ids),(SELECT c_std FROM ids),(SELECT s_avail FROM ids),2,NULL::bytea),
    (201,2,(SELECT bt_double FROM ids),(SELECT c_std FROM ids),(SELECT s_avail FROM ids),3,NULL::bytea),
    (202,2,(SELECT bt_double FROM ids),(SELECT c_dlx FROM ids),(SELECT s_avail FROM ids),4,NULL::bytea)
) AS t(room_number,floor_number,bed_type_id,class_id,status_id,room_capacity,room_image)
ON CONFLICT (room_number) DO NOTHING;

-- Room features (optional demo)
INSERT INTO room_feature(room_id, feature_id)
SELECT r.room_id, f.feature_id
FROM room r
JOIN feature f ON f.feature_name IN ('Wi-Fi','Air Conditioner')
WHERE r.room_number IN (101,102,201,202)
ON CONFLICT DO NOTHING;

COMMIT;
ROLLBACK;