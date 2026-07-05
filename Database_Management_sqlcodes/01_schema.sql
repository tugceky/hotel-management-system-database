-- 01_schema.sql — Final Schema (3NF/BCNF friendly)
-- DBMS: PostgreSQL
-- Hotel Management System — Design Queens
-- Tables: 17 total
-- =========================================================
 
BEGIN;

-- ---------------------------------------------------------
-- DROP (re-run kolaylığı)
-- ---------------------------------------------------------
DROP VIEW  IF EXISTS v_receipt_history CASCADE;
DROP VIEW  IF EXISTS v_daily_checkin_today CASCADE;
DROP VIEW  IF EXISTS v_daily_checkout_today CASCADE;
DROP VIEW  IF EXISTS v_guest_booking_history CASCADE;
DROP VIEW  IF EXISTS v_employee_list CASCADE;
DROP VIEW  IF EXISTS v_guest_list CASCADE;

DROP FUNCTION IF EXISTS create_booking(
  INT, INT[],
  INT[], DATE, DATE, TEXT,
  INT, INT, INT[],
  INT[], BOOLEAN
) CASCADE;
DROP FUNCTION IF EXISTS do_checkin(INT,INT,BOOLEAN) CASCADE;
DROP FUNCTION IF EXISTS do_checkout(INT) CASCADE;
DROP FUNCTION IF EXISTS change_room(INT,INT,INT) CASCADE;
DROP FUNCTION IF EXISTS cancel_booking(INT) CASCADE;

DROP FUNCTION IF EXISTS _get_room_status_id(TEXT) CASCADE;
DROP FUNCTION IF EXISTS _get_booking_status_id(TEXT) CASCADE;
DROP FUNCTION IF EXISTS _get_payment_status_id(TEXT) CASCADE;
DROP FUNCTION IF EXISTS _get_payment_type_id(TEXT) CASCADE;

DROP TABLE IF EXISTS booking_addon CASCADE;
DROP TABLE IF EXISTS booking_guest CASCADE;
DROP TABLE IF EXISTS booking_room CASCADE;
DROP TABLE IF EXISTS room_feature CASCADE;

DROP TABLE IF EXISTS booking CASCADE;
DROP TABLE IF EXISTS room CASCADE;
DROP TABLE IF EXISTS employee CASCADE;
DROP TABLE IF EXISTS guest CASCADE;

DROP TABLE IF EXISTS rate CASCADE;

DROP TABLE IF EXISTS addon CASCADE;
DROP TABLE IF EXISTS feature CASCADE;

DROP TABLE IF EXISTS booking_status CASCADE;
DROP TABLE IF EXISTS payment_status CASCADE;
DROP TABLE IF EXISTS payment_type CASCADE;

DROP TABLE IF EXISTS room_status CASCADE;
DROP TABLE IF EXISTS bed_type CASCADE;
DROP TABLE IF EXISTS room_class CASCADE;

-- =========================================================
-- 1) LOOKUP / MASTER TABLES
-- =========================================================

CREATE TABLE room_class (
  class_id   SERIAL PRIMARY KEY,
  class_name VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE bed_type (
  bed_type_id   SERIAL PRIMARY KEY,
  bed_type_name VARCHAR(50) NOT NULL UNIQUE,
  num_beds      INT NOT NULL CHECK (num_beds > 0)
);

CREATE TABLE room_status (
  status_id   SERIAL PRIMARY KEY,
  status_name VARCHAR(30) NOT NULL UNIQUE
);

CREATE TABLE payment_type (
  payment_type_id SERIAL PRIMARY KEY,
  payment_method  VARCHAR(30) NOT NULL UNIQUE
);

-- ✅ attribute name fixed here
CREATE TABLE payment_status (
  payment_status_id   SERIAL PRIMARY KEY,
  payment_status_name VARCHAR(30) NOT NULL UNIQUE
);

CREATE TABLE booking_status (
  booking_status_id   SERIAL PRIMARY KEY,
  booking_status_name VARCHAR(30) NOT NULL UNIQUE
);

CREATE TABLE addon (
  addon_id    SERIAL PRIMARY KEY,
  addon_name  VARCHAR(50) NOT NULL UNIQUE,
  addon_price NUMERIC(10,2) NOT NULL CHECK (addon_price >= 0)
);

CREATE TABLE feature (
  feature_id   SERIAL PRIMARY KEY,
  feature_name VARCHAR(50) NOT NULL UNIQUE
);

-- BCNF pricing rule: (class_id, room_capacity) -> base_price
CREATE TABLE rate (
  class_id      INT NOT NULL REFERENCES room_class(class_id) ON DELETE RESTRICT,
  room_capacity INT NOT NULL CHECK (room_capacity > 0),
  base_price    NUMERIC(10,2) NOT NULL CHECK (base_price >= 0),
  PRIMARY KEY (class_id, room_capacity)
);

-- =========================================================
-- 2) BASIC TABLES
-- =========================================================

CREATE TABLE guest (
  guest_id             SERIAL PRIMARY KEY,
  first_name           VARCHAR(50) NOT NULL,
  last_name            VARCHAR(50) NOT NULL,
  -- ✅ attribute name fixed here
  national_id_number   VARCHAR(20) UNIQUE,
  email_address        VARCHAR(120) UNIQUE,
  phone_number         VARCHAR(30),
  image_of_id          BYTEA
);

CREATE TABLE employee (
  employee_id    SERIAL PRIMARY KEY,
  first_name     VARCHAR(50) NOT NULL,
  last_name      VARCHAR(50) NOT NULL,
  role           VARCHAR(30) NOT NULL,
  phone_number   VARCHAR(30) UNIQUE,
  salary         NUMERIC(12,2) NOT NULL CHECK (salary >= 0),
  employee_image BYTEA
);

CREATE TABLE room (
  room_id       SERIAL PRIMARY KEY,
  room_number   INT NOT NULL UNIQUE,
  floor_number  INT NOT NULL,
  bed_type_id   INT NOT NULL REFERENCES bed_type(bed_type_id) ON DELETE RESTRICT,
  class_id      INT NOT NULL REFERENCES room_class(class_id) ON DELETE RESTRICT,
  status_id     INT NOT NULL REFERENCES room_status(status_id) ON DELETE RESTRICT,
  room_capacity INT NOT NULL CHECK (room_capacity > 0),
  room_image    BYTEA,
  CONSTRAINT fk_room_rate_exists
    FOREIGN KEY (class_id, room_capacity)
    REFERENCES rate(class_id, room_capacity)
    ON DELETE RESTRICT
);

CREATE TABLE booking (
  booking_id        SERIAL PRIMARY KEY,
  employee_id       INT NOT NULL REFERENCES employee(employee_id) ON DELETE RESTRICT,
  payment_type_id   INT NOT NULL REFERENCES payment_type(payment_type_id) ON DELETE RESTRICT,
  payment_status_id INT NOT NULL REFERENCES payment_status(payment_status_id) ON DELETE RESTRICT,
  booking_status_id INT NOT NULL REFERENCES booking_status(booking_status_id) ON DELETE RESTRICT,

  payment_date      DATE,
  checkin_date      DATE NOT NULL,
  checkout_date     DATE NOT NULL,

  num_adults        INT NOT NULL CHECK (num_adults >= 0),
  num_children      INT NOT NULL CHECK (num_children >= 0),

  total_amount      NUMERIC(12,2) NOT NULL CHECK (total_amount >= 0),

  CONSTRAINT chk_dates CHECK (checkin_date < checkout_date)
);

-- =========================================================
-- 3) INTERMEDIATE (RELATIONSHIP) TABLES
-- =========================================================

CREATE TABLE room_feature (
  room_id    INT NOT NULL REFERENCES room(room_id) ON DELETE CASCADE,
  feature_id INT NOT NULL REFERENCES feature(feature_id) ON DELETE RESTRICT,
  PRIMARY KEY (room_id, feature_id)
);

CREATE TABLE booking_room (
  booking_id INT NOT NULL REFERENCES booking(booking_id) ON DELETE CASCADE,
  room_id    INT NOT NULL REFERENCES room(room_id) ON DELETE RESTRICT,
  PRIMARY KEY (booking_id, room_id)
);

CREATE TABLE booking_guest (
  booking_id INT NOT NULL REFERENCES booking(booking_id) ON DELETE CASCADE,
  guest_id   INT NOT NULL REFERENCES guest(guest_id) ON DELETE RESTRICT,
  PRIMARY KEY (booking_id, guest_id)
);

CREATE TABLE booking_addon (
  booking_id INT NOT NULL REFERENCES booking(booking_id) ON DELETE CASCADE,
  addon_id   INT NOT NULL REFERENCES addon(addon_id) ON DELETE RESTRICT,
  PRIMARY KEY (booking_id, addon_id)
);

-- Helpful indexes
CREATE INDEX idx_booking_dates        ON booking(checkin_date, checkout_date);
CREATE INDEX idx_booking_status       ON booking(booking_status_id);
CREATE INDEX idx_booking_room_room    ON booking_room(room_id);
CREATE INDEX idx_booking_guest_guest  ON booking_guest(guest_id);

COMMIT;


-- 1) ROOM_CLASS
SELECT * FROM room_class;

-- 2) BED_TYPE
SELECT * FROM bed_type;

-- 3) ROOM_STATUS
SELECT * FROM room_status;

-- 4) PAYMENT_TYPE
SELECT * FROM payment_type;

-- 5) PAYMENT_STATUS
SELECT * FROM payment_status;

-- 6) BOOKING_STATUS
SELECT * FROM booking_status;

-- 7) ADDON
SELECT * FROM addon;

-- 8) FEATURE
SELECT * FROM feature;

-- 9) RATE
SELECT * FROM rate;

-- 10) GUEST
SELECT * FROM guest;

-- 11) EMPLOYEE
SELECT * FROM employee;

-- 12) ROOM
SELECT * FROM room;

-- 13) BOOKING
SELECT * FROM booking;

-- 14) ROOM_FEATURE
SELECT * FROM room_feature;

-- 15) BOOKING_ROOM
SELECT * FROM booking_room;

-- 16) BOOKING_GUEST
SELECT * FROM booking_guest;

-- 17) BOOKING_ADDON
SELECT * FROM booking_addon;