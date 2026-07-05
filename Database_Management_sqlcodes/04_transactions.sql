-- =========================================================
-- 04_transactions.sql — MANIPULATION (Transactions as functions)
-- Concurrency: locks rooms rows (FOR UPDATE) + overlap check.
-- =========================================================

BEGIN;

-- Helper lookup functions
CREATE OR REPLACE FUNCTION _get_room_status_id(p_name TEXT) RETURNS INT
LANGUAGE plpgsql AS $$
DECLARE v_id INT;
BEGIN
  SELECT status_id INTO v_id FROM room_status WHERE status_name = p_name;
  IF v_id IS NULL THEN RAISE EXCEPTION 'room_status not found: %', p_name; END IF;
  RETURN v_id;
END; $$;

CREATE OR REPLACE FUNCTION _get_booking_status_id(p_name TEXT) RETURNS INT
LANGUAGE plpgsql AS $$
DECLARE v_id INT;
BEGIN
  SELECT booking_status_id INTO v_id FROM booking_status WHERE booking_status_name = p_name;
  IF v_id IS NULL THEN RAISE EXCEPTION 'booking_status not found: %', p_name; END IF;
  RETURN v_id;
END; $$;

-- ✅ fixed column name here
CREATE OR REPLACE FUNCTION _get_payment_status_id(p_name TEXT) RETURNS INT
LANGUAGE plpgsql AS $$
DECLARE v_id INT;
BEGIN
  SELECT payment_status_id INTO v_id FROM payment_status WHERE payment_status_name = p_name;
  IF v_id IS NULL THEN RAISE EXCEPTION 'payment_status not found: %', p_name; END IF;
  RETURN v_id;
END; $$;

CREATE OR REPLACE FUNCTION _get_payment_type_id(p_name TEXT) RETURNS INT
LANGUAGE plpgsql AS $$
DECLARE v_id INT;
BEGIN
  SELECT payment_type_id INTO v_id FROM payment_type WHERE payment_method = p_name;
  IF v_id IS NULL THEN RAISE EXCEPTION 'payment_type not found: %', p_name; END IF;
  RETURN v_id;
END; $$;

-- 1) Create Booking
CREATE OR REPLACE FUNCTION create_booking(
  p_employee_id INT,
  p_guest_ids INT[],
  p_room_ids  INT[],
  p_checkin_date  DATE,
  p_checkout_date DATE,
  p_payment_method TEXT,
  p_num_adults INT,
  p_num_children INT,
  p_addon_ids INT[] DEFAULT NULL,
  p_expected_total_guests INT[] DEFAULT NULL,
  p_is_remote BOOLEAN DEFAULT TRUE
) RETURNS INT
LANGUAGE plpgsql
AS $$
DECLARE
  v_booking_id INT;

  v_payment_type_id   INT;
  v_payment_status_id INT := _get_payment_status_id('pending');
  v_booking_status_id INT := _get_booking_status_id('active');

  v_reserved_status_id INT := _get_room_status_id('reserved');
  v_available_status_id INT := _get_room_status_id('available');

  v_total_capacity INT;
  v_total_guests   INT;

  v_room_amount NUMERIC(12,2);
  v_addon_amount NUMERIC(12,2);
  v_total_amount NUMERIC(12,2);

  v_role TEXT;
  v_overlap_exists BOOLEAN;
BEGIN
  IF p_checkin_date >= p_checkout_date THEN
    RAISE EXCEPTION 'Invalid dates: checkin_date must be < checkout_date';
  END IF;

  SELECT role INTO v_role FROM employee WHERE employee_id = p_employee_id;
  IF v_role IS NULL THEN
    RAISE EXCEPTION 'Employee not found: %', p_employee_id;
  END IF;
  IF lower(v_role) <> 'receptionist' THEN
    RAISE EXCEPTION 'Only receptionist can create booking. Employee role=%', v_role;
  END IF;

  v_payment_type_id := _get_payment_type_id(p_payment_method);

  IF p_guest_ids IS NULL OR array_length(p_guest_ids,1) IS NULL THEN
    RAISE EXCEPTION 'At least one guest must be provided';
  END IF;
  IF p_room_ids IS NULL OR array_length(p_room_ids,1) IS NULL THEN
    RAISE EXCEPTION 'At least one room must be selected';
  END IF;

  PERFORM 1 FROM guest WHERE guest_id = ANY(p_guest_ids);
  IF NOT FOUND THEN
    RAISE EXCEPTION 'One or more guest_ids do not exist';
  END IF;

  PERFORM 1
  FROM room
  WHERE room_id = ANY(p_room_ids)
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'One or more room_ids do not exist';
  END IF;

  IF EXISTS (
    SELECT 1 FROM room
    WHERE room_id = ANY(p_room_ids)
      AND status_id <> v_available_status_id
  ) THEN
    RAISE EXCEPTION 'All selected rooms must be available';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM booking_room br
    JOIN booking b ON b.booking_id = br.booking_id
    WHERE br.room_id = ANY(p_room_ids)
      AND b.booking_status_id IN (_get_booking_status_id('active'), _get_booking_status_id('checked_in'))
      AND (p_checkin_date < b.checkout_date AND p_checkout_date > b.checkin_date)
  )
  INTO v_overlap_exists;

  IF v_overlap_exists THEN
    RAISE EXCEPTION 'Date overlap exists for one of the selected rooms';
  END IF;

  SELECT COALESCE(SUM(room_capacity),0) INTO v_total_capacity
  FROM room
  WHERE room_id = ANY(p_room_ids);

  v_total_guests := COALESCE(p_num_adults,0) + COALESCE(p_num_children,0);

  IF v_total_capacity < v_total_guests THEN
    RAISE EXCEPTION 'Capacity insufficient: total_capacity=% total_guests=%', v_total_capacity, v_total_guests;
  END IF;

  SELECT COALESCE(SUM(rt.base_price * (p_checkout_date - p_checkin_date)),0)
  INTO v_room_amount
  FROM room r
  JOIN rate rt ON rt.class_id = r.class_id AND rt.room_capacity = r.room_capacity
  WHERE r.room_id = ANY(p_room_ids);

  IF p_addon_ids IS NULL OR array_length(p_addon_ids,1) IS NULL THEN
    v_addon_amount := 0;
  ELSE
    SELECT COALESCE(SUM(addon_price),0) INTO v_addon_amount
    FROM addon
    WHERE addon_id = ANY(p_addon_ids);
  END IF;

  v_total_amount := (COALESCE(v_room_amount,0) + COALESCE(v_addon_amount,0))::NUMERIC(12,2);

  INSERT INTO booking(
    employee_id, payment_type_id, payment_status_id, booking_status_id,
    payment_date, checkin_date, checkout_date,
    num_adults, num_children, total_amount
  ) VALUES (
    p_employee_id, v_payment_type_id, v_payment_status_id, v_booking_status_id,
    NULL, p_checkin_date, p_checkout_date,
    p_num_adults, p_num_children, v_total_amount
  )
  RETURNING booking_id INTO v_booking_id;

  INSERT INTO booking_guest(booking_id, guest_id)
  SELECT v_booking_id, unnest(p_guest_ids)
  ON CONFLICT DO NOTHING;

  INSERT INTO booking_room(booking_id, room_id)
  SELECT v_booking_id, unnest(p_room_ids)
  ON CONFLICT DO NOTHING;

  IF p_addon_ids IS NOT NULL AND array_length(p_addon_ids,1) IS NOT NULL THEN
    INSERT INTO booking_addon(booking_id, addon_id)
    SELECT v_booking_id, unnest(p_addon_ids)
    ON CONFLICT DO NOTHING;
  END IF;

  UPDATE room
  SET status_id = v_reserved_status_id
  WHERE room_id = ANY(p_room_ids);

  RETURN v_booking_id;
END;
$$;
--2 checkin

CREATE OR REPLACE FUNCTION do_checkin(
  p_booking_id INT,
  p_guest_id   INT,
  p_take_payment BOOLEAN DEFAULT TRUE
) RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
  v_booking booking%ROWTYPE;
  v_paid_id INT := _get_payment_status_id('paid');
  v_checked_in_id INT := _get_booking_status_id('checked_in');
  v_occupied_id INT := _get_room_status_id('occupied');
BEGIN
  -- ✅ FIX: booking yoksa asla "success" olmasın
  BEGIN
    SELECT * INTO STRICT v_booking
    FROM booking
    WHERE booking_id = p_booking_id
    FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE EXCEPTION 'Booking not found: %', p_booking_id;
  END;

  IF v_booking.booking_status_id <> _get_booking_status_id('active') THEN
    RAISE EXCEPTION 'Check-in allowed only when booking is active';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM booking_guest
    WHERE booking_id = p_booking_id AND guest_id = p_guest_id
  ) THEN
    RAISE EXCEPTION 'Guest % not part of booking %', p_guest_id, p_booking_id;
  END IF;

  IF CURRENT_DATE < v_booking.checkin_date THEN
    RAISE EXCEPTION 'Cannot check-in before checkin_date (%). Today=%',
      v_booking.checkin_date, CURRENT_DATE;
  END IF;

  PERFORM 1
  FROM room r
  JOIN booking_room br ON br.room_id = r.room_id
  WHERE br.booking_id = p_booking_id
  FOR UPDATE;

  IF p_take_payment THEN
    UPDATE booking
    SET payment_status_id = v_paid_id,
        payment_date = COALESCE(payment_date, CURRENT_DATE)
    WHERE booking_id = p_booking_id;
  ELSE
    RAISE EXCEPTION 'Payment unsuccessful: check-in aborted';
  END IF;

  UPDATE booking
  SET booking_status_id = v_checked_in_id
  WHERE booking_id = p_booking_id;

  UPDATE room
  SET status_id = v_occupied_id
  WHERE room_id IN (SELECT room_id FROM booking_room WHERE booking_id = p_booking_id);
END;
$$;

a
-- 4) Room change
CREATE OR REPLACE FUNCTION change_room(
  p_booking_id INT,
  p_old_room_id INT,
  p_new_room_id INT
) RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
  v_b booking%ROWTYPE;

  v_available_id INT := _get_room_status_id('available');
  v_reserved_id  INT := _get_room_status_id('reserved');
  v_occupied_id  INT := _get_room_status_id('occupied');

  v_active_id    INT := _get_booking_status_id('active');
  v_checked_id   INT := _get_booking_status_id('checked_in');
  v_completed_id INT := _get_booking_status_id('completed');

  v_old_class INT;
  v_new_class INT;

  v_overlap BOOLEAN;
BEGIN
  SELECT * INTO v_b FROM booking WHERE booking_id = p_booking_id FOR UPDATE;
  IF v_b.booking_id IS NULL THEN
    RAISE EXCEPTION 'Booking not found: %', p_booking_id;
  END IF;

  IF v_b.booking_status_id = v_completed_id THEN
    RAISE EXCEPTION 'Cannot change room after completed checkout';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM booking_room
    WHERE booking_id = p_booking_id AND room_id = p_old_room_id
  ) THEN
    RAISE EXCEPTION 'Old room % not linked to booking %', p_old_room_id, p_booking_id;
  END IF;

  PERFORM 1 FROM room WHERE room_id IN (p_old_room_id, p_new_room_id) FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Room not found';
  END IF;

  IF EXISTS (
    SELECT 1 FROM room
    WHERE room_id = p_new_room_id AND status_id <> v_available_id
  ) THEN
    RAISE EXCEPTION 'New room must be available';
  END IF;

  SELECT class_id INTO v_old_class FROM room WHERE room_id = p_old_room_id;
  SELECT class_id INTO v_new_class FROM room WHERE room_id = p_new_room_id;
  IF v_old_class IS DISTINCT FROM v_new_class THEN
    RAISE EXCEPTION 'Room change allowed only within same class tier';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM booking_room br
    JOIN booking b ON b.booking_id = br.booking_id
    WHERE br.room_id = p_new_room_id
      AND b.booking_id <> p_booking_id
      AND b.booking_status_id IN (v_active_id, v_checked_id)
      AND (v_b.checkin_date < b.checkout_date AND v_b.checkout_date > b.checkin_date)
  ) INTO v_overlap;

  IF v_overlap THEN
    RAISE EXCEPTION 'New room has date overlap';
  END IF;

  DELETE FROM booking_room
  WHERE booking_id = p_booking_id AND room_id = p_old_room_id;

  INSERT INTO booking_room(booking_id, room_id)
  VALUES (p_booking_id, p_new_room_id)
  ON CONFLICT DO NOTHING;

  UPDATE room SET status_id = v_available_id WHERE room_id = p_old_room_id;

  IF v_b.booking_status_id = v_checked_id THEN
    UPDATE room SET status_id = v_occupied_id WHERE room_id = p_new_room_id;
  ELSE
    UPDATE room SET status_id = v_reserved_id WHERE room_id = p_new_room_id;
  END IF;
END;
$$;

-- 5) Cancel booking
CREATE OR REPLACE FUNCTION cancel_booking(p_booking_id INT) RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
  v_b booking%ROWTYPE;
  v_cancelled_book INT := _get_booking_status_id('cancelled');
  v_checked_in INT := _get_booking_status_id('checked_in');
  v_completed  INT := _get_booking_status_id('completed');

  v_cancelled_pay INT := _get_payment_status_id('cancelled');
  v_pending_pay   INT := _get_payment_status_id('pending');

  v_available_id INT := _get_room_status_id('available');
BEGIN
  SELECT * INTO v_b FROM booking WHERE booking_id = p_booking_id FOR UPDATE;
  IF v_b.booking_id IS NULL THEN
    RAISE EXCEPTION 'Booking not found: %', p_booking_id;
  END IF;

  IF v_b.booking_status_id IN (v_checked_in, v_completed,v_cancelled_book) THEN
    RAISE EXCEPTION 'Cancellation not allowed after check-in or completion';
  END IF;

  PERFORM 1 FROM room r
  JOIN booking_room br ON br.room_id = r.room_id
  WHERE br.booking_id = p_booking_id
  FOR UPDATE;

  UPDATE booking
  SET booking_status_id = v_cancelled_book
  WHERE booking_id = p_booking_id;

  UPDATE booking
  SET payment_status_id = v_cancelled_pay
  WHERE booking_id = p_booking_id
    AND payment_status_id = v_pending_pay;

  UPDATE room
  SET status_id = v_available_id
  WHERE room_id IN (SELECT room_id FROM booking_room WHERE booking_id = p_booking_id);
END;
$$;

---checkout
CREATE FUNCTION do_checkout(p_booking_id INT) RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
  v_b booking%ROWTYPE;

  v_checked_in_id INT := _get_booking_status_id('checked_in');
  v_completed_id  INT := _get_booking_status_id('completed');
  v_cancelled_id  INT := _get_booking_status_id('cancelled');

  v_available_id INT := _get_room_status_id('available');
BEGIN
  SELECT * INTO STRICT v_b
  FROM booking
  WHERE booking_id = p_booking_id
  FOR UPDATE;

  IF v_b.booking_status_id = v_cancelled_id THEN
    RAISE EXCEPTION 'Checkout not allowed: booking % is cancelled.', p_booking_id;
  END IF;

  IF v_b.booking_status_id <> v_checked_in_id THEN
    RAISE EXCEPTION 'Checkout not allowed: booking % is not checked-in.', p_booking_id;
  END IF;

  UPDATE booking
  SET booking_status_id = v_completed_id
  WHERE booking_id = p_booking_id;

  UPDATE room
  SET status_id = v_available_id
  WHERE room_id IN (
    SELECT room_id FROM booking_room WHERE booking_id = p_booking_id
  );
END;
$$;


COMMIT;