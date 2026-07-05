-- =========================================================
-- 03_views.sql — OUTPUT (Views)
-- booking_id is placed first for requested outputs
-- =========================================================
BEGIN;

-- 1) Guest List
CREATE OR REPLACE VIEW v_guest_list AS
SELECT
  g.guest_id,
  g.first_name,
  g.last_name,
  g.national_id_number,
  g.email_address,
  g.phone_number,
  g.image_of_id
FROM guest g
ORDER BY g.last_name, g.first_name;

-- 2) Employee List
CREATE OR REPLACE VIEW v_employee_list AS
SELECT
  e.employee_id,
  e.first_name,
  e.last_name,
  e.role,
  e.phone_number,
  e.employee_image
FROM employee e
ORDER BY e.last_name, e.first_name;

-- 3) Guest Booking History (booking_id FIRST ✅)
CREATE OR REPLACE VIEW v_guest_booking_history AS
SELECT
  b.booking_id,
  g.guest_id,
  g.first_name,
  g.last_name,
  g.national_id_number,
  b.checkin_date,
  b.checkout_date,
  b.total_amount
FROM booking b
JOIN booking_guest bg ON bg.booking_id = b.booking_id
JOIN guest g          ON g.guest_id = bg.guest_id
ORDER BY b.checkin_date;

-- 4) Daily Check-in (booking_id FIRST ✅)
CREATE OR REPLACE VIEW v_daily_checkin_today AS
SELECT
  b.booking_id,
  g.first_name,
  g.last_name,
  r.room_number,
  r.floor_number
FROM booking b
JOIN booking_guest bg ON bg.booking_id = b.booking_id
JOIN guest g          ON g.guest_id = bg.guest_id
JOIN booking_room br  ON br.booking_id = b.booking_id
JOIN room r           ON r.room_id = br.room_id
WHERE b.checkin_date = CURRENT_DATE
ORDER BY r.room_number, r.floor_number;

-- Daily Check-out (booking_id FIRST ✅)
CREATE OR REPLACE VIEW v_daily_checkout_today AS
SELECT
  b.booking_id,
  g.first_name,
  g.last_name,
  r.room_number,
  r.floor_number
FROM booking b
JOIN booking_guest bg ON bg.booking_id = b.booking_id
JOIN guest g          ON g.guest_id = bg.guest_id
JOIN booking_room br  ON br.booking_id = b.booking_id
JOIN room r           ON r.room_id = br.room_id
WHERE b.checkout_date = CURRENT_DATE
ORDER BY r.room_number, r.floor_number;

-- 5) Receipt / Invoice History (booking_id FIRST ✅)
-- room_amount/addon_amount are computed (NOT stored in booking)
CREATE OR REPLACE VIEW v_receipt_history AS
WITH room_amounts AS (
  SELECT
    br.booking_id,
    SUM(rt.base_price * (b.checkout_date - b.checkin_date))::NUMERIC(12,2) AS room_amount
  FROM booking_room br
  JOIN booking b ON b.booking_id = br.booking_id
  JOIN room r    ON r.room_id = br.room_id
  JOIN rate rt   ON rt.class_id = r.class_id AND rt.room_capacity = r.room_capacity
  GROUP BY br.booking_id
),
addon_amounts AS (
  SELECT
    ba.booking_id,
    COALESCE(SUM(a.addon_price),0)::NUMERIC(12,2) AS addon_amount
  FROM booking_addon ba
  JOIN addon a ON a.addon_id = ba.addon_id
  GROUP BY ba.booking_id
)
SELECT
  b.booking_id,
  g.first_name,
  g.last_name,
  g.national_id_number,
  r.room_number,
  r.floor_number,
  pt.payment_method,
  ps.payment_status_name,
  ra.room_amount,
  aa.addon_amount,
  b.total_amount
FROM booking b
JOIN payment_type pt   ON pt.payment_type_id = b.payment_type_id
JOIN payment_status ps ON ps.payment_status_id = b.payment_status_id
JOIN booking_guest bg  ON bg.booking_id = b.booking_id
JOIN guest g           ON g.guest_id = bg.guest_id
JOIN booking_room br   ON br.booking_id = b.booking_id
JOIN room r            ON r.room_id = br.room_id
LEFT JOIN room_amounts ra ON ra.booking_id = b.booking_id
LEFT JOIN addon_amounts aa ON aa.booking_id = b.booking_id
ORDER BY b.booking_id;

COMMIT;

-- 1) Guest List
SELECT * FROM v_guest_list;
-- 2) Employee List
SELECT * FROM v_employee_list;
-- 3) Guest Booking History
SELECT * FROM v_guest_booking_history;
-- 4) Daily Check-in / Check-out List (Today)
SELECT * FROM v_daily_checkin_today;
SELECT * FROM v_daily_checkout_today;
-- 5) Reservation Invoice / Receipt History
SELECT * FROM v_receipt_history;