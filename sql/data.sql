INSERT INTO taxi.trip_statuses (status_id, name) VALUES
    (1, 'Новый'),
    (2, 'Назначен'),
    (3, 'В пути'),
    (4, 'Завершён'),
    (5, 'Отменён');

INSERT INTO taxi.tariffs (name, base_fare, price_per_km) VALUES
    ('Эконом',   150.00, 25.00),
    ('Комфорт',  200.00, 32.00),
    ('Комфорт+', 250.00, 40.00),
    ('Бизнес',   350.00, 55.00),
    ('Минивэн',  300.00, 45.00);


-- Клиенты и водители

INSERT INTO taxi.customers (full_name, phone)
SELECT
    (ARRAY['Иван', 'Алексей', 'Марат', 'Дмитрий', 'Павел',
           'Артём', 'Сергей', 'Роман', 'Илья', 'Никита'])[(n - 1) % 10 + 1]
    || ' ' ||
    (ARRAY['Смирнов', 'Волков', 'Соколов', 'Морозов',
           'Орлов'])[(n - 1) / 10 + 1],
    '+7' || lpad(n::text, 10, '0')
FROM generate_series(1, 50) AS g(n)
ORDER BY n;

INSERT INTO taxi.drivers (full_name, license_number)
SELECT
    (ARRAY['Антон', 'Олег', 'Рустам', 'Максим', 'Андрей',
           'Руслан', 'Денис', 'Владимир', 'Виктор', 'Альберт'])[(n - 1) % 10 + 1]
    || ' ' ||
    (ARRAY['Петров', 'Кузнецов', 'Каримов', 'Алексеев',
           'Николаев'])[(n - 1) / 10 + 1],
    '1600' || lpad(n::text, 6, '0')
FROM generate_series(1, 50) AS g(n)
ORDER BY n;

-- Автомобили

INSERT INTO taxi.cars (model, plate_number, tariff_id)
SELECT
    CASE t.name
        WHEN 'Эконом'   THEN 'Hyundai Solaris'
        WHEN 'Комфорт'  THEN 'Kia K5'
        WHEN 'Комфорт+' THEN 'Toyota Camry'
        WHEN 'Бизнес'   THEN 'Mercedes-Benz E-Class'
        WHEN 'Минивэн'  THEN 'Hyundai Staria'
    END,
    'А' || lpad(g.n::text, 3, '0') || 'ВС716',
    t.tariff_id
FROM generate_series(1, 50) AS g(n)
JOIN (
    SELECT tariff_id, name, ROW_NUMBER() OVER (ORDER BY tariff_id) AS position
    FROM taxi.tariffs
) AS t ON t.position = (g.n - 1) % 5 + 1
ORDER BY g.n;

WITH numbered_drivers AS (
    SELECT driver_id, ROW_NUMBER() OVER (ORDER BY driver_id) AS position
    FROM taxi.drivers
),
numbered_cars AS (
    SELECT
        car_id,
        ROW_NUMBER() OVER (ORDER BY car_id) AS position,
        COUNT(*) OVER () AS car_count
    FROM taxi.cars
)
INSERT INTO taxi.driver_cars (driver_id, car_id)
SELECT d.driver_id, c.car_id
FROM numbered_drivers AS d
JOIN numbered_cars AS c
    ON c.position IN (d.position, d.position % c.car_count + 1)
ORDER BY d.position, c.position;

WITH demo_trips AS (
    SELECT
        n,
        CASE
            WHEN n <= 220 THEN 4  -- Завершён
            WHEN n <= 230 THEN 1  -- Новый
            WHEN n <= 240 THEN 2  -- Назначен
            WHEN n <= 250 THEN 3  -- В пути
            ELSE 5               -- Отменён
        END AS status_id,
        CASE WHEN n <= 220 THEN 2 + (n % 55) * 0.35 END AS distance_km
    FROM generate_series(1, 260) AS g(n)
),
numbered_customers AS (
    SELECT customer_id, ROW_NUMBER() OVER (ORDER BY customer_id) AS position
    FROM taxi.customers
),
numbered_tariffs AS (
    SELECT tariff_id, ROW_NUMBER() OVER (ORDER BY tariff_id) AS position
    FROM taxi.tariffs
),
numbered_permits AS (
    SELECT
        dc.driver_id,
        dc.car_id,
        c.tariff_id,
        ROW_NUMBER() OVER (ORDER BY dc.driver_id, dc.car_id) AS position
    FROM taxi.driver_cars AS dc
    JOIN taxi.cars AS c ON c.car_id = dc.car_id
)
INSERT INTO taxi.trips (
    customer_id, tariff_id, status_id, driver_id, car_id,
    pickup_address, destination_address, payment_method,
    created_at, distance_km, final_amount
)
SELECT
    c.customer_id,
    t.tariff_id,
    g.status_id,
    p.driver_id,
    p.car_id,
    (ARRAY['ул. Баумана, 10', 'ул. Кремлёвская, 18',
           'ул. Островского, 38', 'ул. Петербургская, 52'])[(g.n - 1) % 4 + 1],
    (ARRAY['ул. Чистопольская, 61', 'ул. Пушкина, 5',
           'ул. Декабристов, 85', 'ул. Павлюхина, 91'])[(g.n - 1) % 4 + 1],
    CASE WHEN g.n % 2 = 0 THEN 'card' ELSE 'cash' END,
    TIMESTAMPTZ '2026-09-01 08:00:00+03' + (g.n - 1) * INTERVAL '9 hours',
    g.distance_km,
    CASE
        WHEN g.status_id = 4
        THEN ROUND(t.base_fare + g.distance_km * t.price_per_km, 2)
    END
FROM demo_trips AS g
JOIN numbered_customers AS c ON c.position = (g.n - 1) % 45 + 1
JOIN numbered_tariffs AS nt ON nt.position = (g.n - 1) % 5 + 1
LEFT JOIN numbered_permits AS p
    ON p.position = CASE
        WHEN g.status_id = 4 THEN (g.n - 1) % 80 + 1
        WHEN g.status_id IN (2, 3) THEN (g.n - 1) % 100 + 1
        WHEN g.status_id = 5 AND g.n % 2 = 0 THEN (g.n - 1) % 100 + 1
    END
JOIN taxi.tariffs AS t ON t.tariff_id = COALESCE(p.tariff_id, nt.tariff_id)
ORDER BY g.n;

INSERT INTO taxi.payments (trip_id, amount, paid_at)
SELECT
    t.trip_id,
    t.final_amount,
    t.created_at + INTERVAL '45 minutes'
FROM taxi.trips AS t
WHERE t.status_id = 4
  AND t.final_amount IS NOT NULL
ORDER BY t.trip_id
LIMIT 210
ON CONFLICT (trip_id) DO NOTHING;