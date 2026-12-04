USE airline_reservation;

-- Q1. Revenue, passengers and average fare by route
SELECT  CONCAT(r.origin, '-', r.destination)  AS route,
        COUNT(DISTINCT f.flight_id)            AS flights,
        COUNT(t.ticket_id)                     AS passengers,
        ROUND(SUM(t.price_paid), 0)            AS revenue,
        ROUND(AVG(t.price_paid), 2)            AS avg_fare
FROM routes r
JOIN flights f      ON f.route_id = r.route_id
LEFT JOIN tickets t ON t.flight_id = f.flight_id AND t.is_active = 1
GROUP BY r.origin, r.destination
ORDER BY revenue DESC
LIMIT 10;

-- Q2. Average load factor by route (how full the planes are)
SELECT  route,
        COUNT(*)                          AS flights,
        ROUND(AVG(load_factor_pct), 1)    AS avg_load_factor_pct,
        SUM(load_factor_pct >= 90)        AS flights_90pct_full,
        SUM(load_factor_pct < 30)         AS flights_under_30pct
FROM v_flight_occupancy
WHERE status <> 'Cancelled'
GROUP BY route
ORDER BY avg_load_factor_pct DESC;

-- Q3. Top 10 customers by spend, with their rank (window function)
SELECT  p.passenger_id,
        CONCAT(p.first_name, ' ', p.last_name)               AS passenger,
        p.loyalty_tier,
        COUNT(t.ticket_id)                                   AS trips,
        ROUND(SUM(t.price_paid), 2)                          AS total_spend,
        RANK() OVER (ORDER BY SUM(t.price_paid) DESC)        AS spend_rank
FROM passengers p
JOIN bookings b ON b.passenger_id = p.passenger_id AND b.status = 'Confirmed'
JOIN tickets  t ON t.booking_id = b.booking_id AND t.is_active = 1
GROUP BY p.passenger_id, p.first_name, p.last_name, p.loyalty_tier
ORDER BY total_spend DESC
LIMIT 10;

-- Q4. Does booking early save money? Average fare by booking window (CTE)
WITH ticket_window AS (
    SELECT  t.price_paid,
            t.cabin_class,
            DATEDIFF(f.departure_time, b.booked_at) AS days_before
    FROM tickets t
    JOIN bookings b ON b.booking_id = t.booking_id
    JOIN flights  f ON f.flight_id  = t.flight_id
    WHERE t.is_active = 1
)
SELECT  CASE WHEN days_before < 7  THEN '1. < 7 days'
             WHEN days_before < 21 THEN '2. 7-20 days'
             WHEN days_before < 60 THEN '3. 21-59 days'
             ELSE '4. 60+ days' END                 AS booking_window,
        cabin_class,
        COUNT(*)                                    AS tickets,
        ROUND(AVG(price_paid), 2)                   AS avg_fare
FROM ticket_window
GROUP BY booking_window, cabin_class
ORDER BY cabin_class, booking_window;

-- Q5. Revenue share by cabin class and loyalty tier
SELECT  p.loyalty_tier,
        t.cabin_class,
        COUNT(*)                                                         AS tickets,
        ROUND(SUM(t.price_paid), 0)                                      AS revenue,
        ROUND(100 * SUM(t.price_paid) / SUM(SUM(t.price_paid)) OVER (), 1) AS pct_of_total_revenue
FROM tickets t
JOIN bookings   b ON b.booking_id = t.booking_id
JOIN passengers p ON p.passenger_id = b.passenger_id
WHERE t.is_active = 1
GROUP BY p.loyalty_tier, t.cabin_class
ORDER BY revenue DESC;

-- Q6. Busiest departure days of the week
SELECT  DAYNAME(f.departure_time)            AS weekday,
        COUNT(t.ticket_id)                   AS passengers,
        ROUND(AVG(o.load_factor_pct), 1)     AS avg_load_factor_pct
FROM flights f
JOIN v_flight_occupancy o ON o.flight_id = f.flight_id
LEFT JOIN tickets t ON t.flight_id = f.flight_id AND t.is_active = 1
WHERE f.status <> 'Cancelled'
GROUP BY DAYNAME(f.departure_time), DAYOFWEEK(f.departure_time)
ORDER BY DAYOFWEEK(f.departure_time);

-- Q7. Cancellation rate and lost revenue by route
SELECT  CONCAT(r.origin, '-', r.destination)                     AS route,
        COUNT(*)                                                   AS bookings,
        SUM(b.status = 'Cancelled')                                AS cancelled,
        ROUND(100 * AVG(b.status = 'Cancelled'), 1)                AS cancel_rate_pct,
        ROUND(SUM(CASE WHEN b.status = 'Cancelled' THEN t.price_paid ELSE 0 END), 0) AS cancelled_value
FROM bookings b
JOIN tickets t ON t.booking_id = b.booking_id
JOIN flights f ON f.flight_id = t.flight_id
JOIN routes  r ON r.route_id = f.route_id
GROUP BY r.origin, r.destination
ORDER BY cancel_rate_pct DESC
LIMIT 5;

-- Q8. Available seats on upcoming Sydney-Melbourne flights (operational query)
SELECT  flight_number, departure_time, capacity, seats_sold,
        capacity - seats_sold AS seats_available
FROM v_flight_occupancy
WHERE route = 'SYD-MEL' AND status = 'Scheduled'
  AND departure_time BETWEEN '2026-12-20' AND '2026-12-22'
ORDER BY departure_time;
