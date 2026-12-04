USE airline_reservation;

-- ---------------------------------------------------------------------
-- View: seat occupancy for every flight
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_flight_occupancy AS
SELECT  f.flight_id,
        f.flight_number,
        CONCAT(r.origin, '-', r.destination)                     AS route,
        f.departure_time,
        f.status,
        a.model                                                   AS aircraft,
        a.economy_seats + a.business_seats                        AS capacity,
        COUNT(t.ticket_id)                                        AS seats_sold,
        ROUND(100 * COUNT(t.ticket_id) / (a.economy_seats + a.business_seats), 1) AS load_factor_pct,
        COALESCE(SUM(t.price_paid), 0)                            AS revenue
FROM flights f
JOIN routes   r ON r.route_id = f.route_id
JOIN aircraft a ON a.aircraft_id = f.aircraft_id
LEFT JOIN tickets t ON t.flight_id = f.flight_id AND t.is_active = 1
GROUP BY f.flight_id, f.flight_number, r.origin, r.destination, f.departure_time, f.status,
         a.model, a.economy_seats, a.business_seats;

-- ---------------------------------------------------------------------
-- Trigger: block ticket sales on cancelled or already-departed flights
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_ticket_flight_open;
DELIMITER //
CREATE TRIGGER trg_ticket_flight_open
BEFORE INSERT ON tickets
FOR EACH ROW
BEGIN
    DECLARE v_status VARCHAR(10);
    SELECT status INTO v_status FROM flights WHERE flight_id = NEW.flight_id;
    IF v_status IN ('Cancelled', 'Departed', 'Arrived') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Flight is not open for booking';
    END IF;
END//
DELIMITER ;

-- ---------------------------------------------------------------------
-- Procedure: book a seat in a single transaction
--   CALL book_seat(passenger_id, flight_id, seat, cabin, payment_method, @ref);
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS book_seat;
DELIMITER //
CREATE PROCEDURE book_seat(
    IN  p_passenger_id INT,
    IN  p_flight_id    INT,
    IN  p_seat         VARCHAR(4),
    IN  p_cabin        VARCHAR(10),
    IN  p_method       VARCHAR(10),
    OUT p_booking_ref  CHAR(6)
)
BEGIN
    DECLARE v_fare DECIMAL(8,2);
    DECLARE v_price DECIMAL(8,2);
    DECLARE v_booking_id INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;                                   -- pass the error back to the caller
    END;

    START TRANSACTION;
    SELECT base_fare INTO v_fare FROM flights WHERE flight_id = p_flight_id FOR UPDATE;
    SET v_price = IF(p_cabin = 'Business', v_fare * 2.8, v_fare);
    SET p_booking_ref = UPPER(SUBSTRING(MD5(RAND()), 1, 6));

    INSERT INTO bookings (booking_ref, passenger_id, booked_at, status)
    VALUES (p_booking_ref, p_passenger_id, NOW(), 'Confirmed');
    SET v_booking_id = LAST_INSERT_ID();

    -- the unique key on (flight_id, active_seat) rejects a seat that's already taken
    INSERT INTO tickets (booking_id, flight_id, seat_number, cabin_class, price_paid)
    VALUES (v_booking_id, p_flight_id, p_seat, p_cabin, v_price);

    INSERT INTO payments (booking_id, amount, method, paid_at)
    VALUES (v_booking_id, v_price, p_method, NOW());
    COMMIT;
END//
DELIMITER ;

-- ---------------------------------------------------------------------
-- Procedure: cancel a booking and free its seats
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS cancel_booking;
DELIMITER //
CREATE PROCEDURE cancel_booking(IN p_booking_ref CHAR(6))
BEGIN
    DECLARE v_booking_id INT;
    SELECT booking_id INTO v_booking_id FROM bookings WHERE booking_ref = p_booking_ref;
    IF v_booking_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking not found';
    END IF;
    START TRANSACTION;
    UPDATE bookings SET status = 'Cancelled' WHERE booking_id = v_booking_id;
    UPDATE tickets  SET is_active = 0        WHERE booking_id = v_booking_id;
    COMMIT;
END//
DELIMITER ;
