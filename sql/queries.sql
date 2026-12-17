-- 1. Какие новые заказы поступили последними?
SELECT
    trip_id,
    customer_id,
    pickup_address,
    destination_address,
    created_at
FROM taxi.trips
WHERE status_id = 1
ORDER BY created_at DESC, trip_id DESC
LIMIT 5;


-- 2. Когда создан заказ, каков его статус и какой способ оплаты выбран?
SELECT
    t.trip_id,
    TO_CHAR(
        t.created_at AT TIME ZONE 'Europe/Moscow',
        'DD.MM.YYYY HH24:MI'
    ) AS created_at_local,
    s.name AS status_name,
    CONCAT(t.pickup_address, ' → ', t.destination_address) AS route,
    CASE t.payment_method
        WHEN 'cash' THEN 'Наличные'
        WHEN 'card' THEN 'Карта'
    END AS payment_method_name
FROM taxi.trips AS t
JOIN taxi.trip_statuses AS s ON s.status_id = t.status_id
ORDER BY t.created_at, t.trip_id;


-- 3. Какие водители завершили не менее пяти поездок?
SELECT
    d.driver_id,
    d.full_name,
    COUNT(*) AS completed_trip_count
FROM taxi.drivers AS d
JOIN taxi.trips AS t ON t.driver_id = d.driver_id
WHERE t.status_id = 4
GROUP BY d.driver_id, d.full_name
HAVING COUNT(*) >= 5
ORDER BY completed_trip_count DESC, d.driver_id;


-- 4. На каких тарифах средний оплаченный чек превышает 500 рублей?
SELECT
    tf.tariff_id,
    tf.name AS tariff_name,
    COUNT(*) AS payment_count,
    ROUND(AVG(p.amount), 2) AS average_paid_amount
FROM taxi.tariffs AS tf
JOIN taxi.trips AS t ON t.tariff_id = tf.tariff_id
JOIN taxi.payments AS p ON p.trip_id = t.trip_id
GROUP BY tf.tariff_id, tf.name
HAVING AVG(p.amount) > 500
ORDER BY average_paid_amount DESC, tf.tariff_id;

-- 5. Кто заказал оплаченную поездку, по какому тарифу и сколько заплатил?
SELECT
    t.trip_id,
    c.full_name AS customer_name,
    tf.name AS tariff_name,
    p.amount,
    p.paid_at
FROM taxi.trips AS t
INNER JOIN taxi.customers AS c ON c.customer_id = t.customer_id
INNER JOIN taxi.tariffs AS tf ON tf.tariff_id = t.tariff_id
INNER JOIN taxi.payments AS p ON p.trip_id = t.trip_id
ORDER BY t.trip_id;


-- 6. Какой водитель и на какой машине выполнил каждую завершённую поездку?
SELECT
    t.trip_id,
    d.full_name AS driver_name,
    c.model AS car_model,
    c.plate_number
FROM taxi.trips AS t
INNER JOIN taxi.drivers AS d ON d.driver_id = t.driver_id
INNER JOIN taxi.cars AS c ON c.car_id = t.car_id
WHERE t.status_id = 4
ORDER BY t.trip_id;


-- 7. Какие клиенты ни разу не делали заказ?
SELECT c.customer_id, c.full_name
FROM taxi.customers AS c
LEFT JOIN taxi.trips AS t ON t.customer_id = c.customer_id
WHERE t.trip_id IS NULL
ORDER BY c.customer_id;


-- 8. Какие оплаты выше среднего чека по всем платежам?
SELECT p.payment_id, p.trip_id, p.amount
FROM taxi.payments AS p
WHERE p.amount > (
    SELECT AVG(amount)
    FROM taxi.payments
)
ORDER BY p.amount DESC, p.payment_id;


-- 9. У каких клиентов есть хотя бы один отменённый заказ?
SELECT c.customer_id, c.full_name
FROM taxi.customers AS c
WHERE EXISTS (
    SELECT 1
    FROM taxi.trips AS t
    WHERE t.customer_id = c.customer_id
      AND t.status_id = 5
)
ORDER BY c.customer_id;


-- 10. У каких водителей ещё нет завершённых поездок?
SELECT driver_id
FROM taxi.drivers

EXCEPT

SELECT driver_id
FROM taxi.trips
WHERE status_id = 4

ORDER BY driver_id;
