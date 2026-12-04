-- =====================================================================
-- Airline Reservation System: schema (MySQL 8 / MariaDB 10.6+)
-- =====================================================================
DROP DATABASE IF EXISTS airline_reservation;
CREATE DATABASE airline_reservation;
USE airline_reservation;

CREATE TABLE airports (
    airport_code  CHAR(3)      PRIMARY KEY,           -- IATA code, e.g. SYD
    name          VARCHAR(100) NOT NULL,
    city          VARCHAR(60)  NOT NULL,
    country       VARCHAR(60)  NOT NULL
);

CREATE TABLE aircraft (
    aircraft_id     INT AUTO_INCREMENT PRIMARY KEY,
    registration    VARCHAR(10) NOT NULL UNIQUE,
    model           VARCHAR(40) NOT NULL,
    economy_seats   INT NOT NULL CHECK (economy_seats > 0),
    business_seats  INT NOT NULL CHECK (business_seats >= 0)
);

CREATE TABLE routes (
    route_id        INT AUTO_INCREMENT PRIMARY KEY,
    origin          CHAR(3) NOT NULL,
    destination     CHAR(3) NOT NULL,
    distance_km     INT NOT NULL,
    CONSTRAINT fk_route_origin FOREIGN KEY (origin) REFERENCES airports(airport_code),
    CONSTRAINT fk_route_dest   FOREIGN KEY (destination) REFERENCES airports(airport_code),
    CONSTRAINT chk_route_diff  CHECK (origin <> destination),
    UNIQUE (origin, destination)
);

CREATE TABLE flights (
    flight_id       INT AUTO_INCREMENT PRIMARY KEY,
    flight_number   VARCHAR(8) NOT NULL,
    route_id        INT NOT NULL,
    aircraft_id     INT NOT NULL,
    departure_time  DATETIME NOT NULL,
    arrival_time    DATETIME NOT NULL,
    base_fare       DECIMAL(8,2) NOT NULL,
    status          ENUM('Scheduled','Departed','Arrived','Cancelled','Delayed') NOT NULL DEFAULT 'Scheduled',
    CONSTRAINT fk_flight_route    FOREIGN KEY (route_id) REFERENCES routes(route_id),
    CONSTRAINT fk_flight_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(aircraft_id),
    CONSTRAINT chk_flight_times   CHECK (arrival_time > departure_time),
    UNIQUE (flight_number, departure_time),
    INDEX idx_flight_departure (departure_time)
);

CREATE TABLE passengers (
    passenger_id    INT AUTO_INCREMENT PRIMARY KEY,
    first_name      VARCHAR(50) NOT NULL,
    last_name       VARCHAR(50) NOT NULL,
    email           VARCHAR(100) NOT NULL UNIQUE,
    date_of_birth   DATE NOT NULL,
    loyalty_tier    ENUM('None','Silver','Gold','Platinum') NOT NULL DEFAULT 'None'
);

CREATE TABLE bookings (
    booking_id      INT AUTO_INCREMENT PRIMARY KEY,
    booking_ref     CHAR(6) NOT NULL UNIQUE,
    passenger_id    INT NOT NULL,
    booked_at       DATETIME NOT NULL,
    status          ENUM('Confirmed','Cancelled') NOT NULL DEFAULT 'Confirmed',
    CONSTRAINT fk_booking_passenger FOREIGN KEY (passenger_id) REFERENCES passengers(passenger_id)
);

-- One ticket = one passenger on one flight (a booking can have several flights, e.g. a return trip)
CREATE TABLE tickets (
    ticket_id       INT AUTO_INCREMENT PRIMARY KEY,
    booking_id      INT NOT NULL,
    flight_id       INT NOT NULL,
    seat_number     VARCHAR(4) NOT NULL,
    cabin_class     ENUM('Economy','Business') NOT NULL,
    price_paid      DECIMAL(8,2) NOT NULL CHECK (price_paid >= 0),
    is_active       TINYINT NOT NULL DEFAULT 1,                     -- 0 once cancelled
    -- active_seat is the seat while the ticket is active, NULL once cancelled,
    -- so a cancelled seat can be resold without breaking the unique rule
    active_seat     VARCHAR(4) AS (CASE WHEN is_active = 1 THEN seat_number END) STORED,
    CONSTRAINT fk_ticket_booking FOREIGN KEY (booking_id) REFERENCES bookings(booking_id),
    CONSTRAINT fk_ticket_flight  FOREIGN KEY (flight_id) REFERENCES flights(flight_id),
    UNIQUE KEY uq_seat_per_flight (flight_id, active_seat)          -- no double-booked seats
);

CREATE TABLE payments (
    payment_id      INT AUTO_INCREMENT PRIMARY KEY,
    booking_id      INT NOT NULL,
    amount          DECIMAL(10,2) NOT NULL,
    method          ENUM('Card','PayPal','Voucher') NOT NULL,
    paid_at         DATETIME NOT NULL,
    CONSTRAINT fk_payment_booking FOREIGN KEY (booking_id) REFERENCES bookings(booking_id)
);
