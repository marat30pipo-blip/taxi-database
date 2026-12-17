CREATE OR REPLACE FUNCTION taxi.calculate_trip_fare(
    p_tariff_id integer,
    p_distance_km numeric
)
RETURNS numeric
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_amount numeric;
BEGIN
    IF p_distance_km IS NULL OR p_distance_km <= 0 THEN
        RAISE EXCEPTION 'Расстояние должно быть больше нуля';
    END IF;

    SELECT ROUND(t.base_fare + p_distance_km * t.price_per_km, 2)
    INTO v_amount
    FROM taxi.tariffs AS t
    WHERE t.tariff_id = p_tariff_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Тариф с ID % не найден', p_tariff_id;
    END IF;

    RETURN v_amount;
END;
$$;

CREATE OR REPLACE FUNCTION taxi.driver_report(
    p_date_from date,
    p_date_to date
)
RETURNS TABLE (
    driver_id integer,
    driver_name text,
    completed_trips bigint,
    paid_amount numeric
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        d.driver_id,
        d.full_name,
        COUNT(*) AS completed_trips,
        COALESCE(SUM(p.amount), 0) AS paid_amount
    FROM taxi.drivers AS d
    JOIN taxi.trips AS t ON t.driver_id = d.driver_id
    LEFT JOIN taxi.payments AS p ON p.trip_id = t.trip_id
    WHERE t.status_id = 4
      AND (t.created_at AT TIME ZONE 'Europe/Moscow')::date
          BETWEEN p_date_from AND p_date_to
    GROUP BY d.driver_id, d.full_name
    ORDER BY completed_trips DESC, d.driver_id;
$$;

CREATE OR REPLACE FUNCTION taxi.assign_trip(
    p_trip_id integer,
    p_driver_id integer,
    p_car_id integer
)
RETURNS integer
LANGUAGE plpgsql
AS $$
DECLARE
    v_status_id smallint;
    v_trip_tariff_id integer;
    v_car_tariff_id integer;
BEGIN
    SELECT t.status_id, t.tariff_id
    INTO v_status_id, v_trip_tariff_id
    FROM taxi.trips AS t
    WHERE t.trip_id = p_trip_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Заказ №% не найден', p_trip_id;
    END IF;

    IF v_status_id <> 1 THEN
        RAISE EXCEPTION 'Назначить водителя можно только на новый заказ';
    END IF;

    SELECT c.tariff_id
    INTO v_car_tariff_id
    FROM taxi.driver_cars AS dc
    JOIN taxi.cars AS c ON c.car_id = dc.car_id
    WHERE dc.driver_id = p_driver_id
      AND dc.car_id = p_car_id
    FOR SHARE OF c;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'У водителя №% нет допуска к автомобилю №%',
            p_driver_id, p_car_id;
    END IF;

    IF v_car_tariff_id <> v_trip_tariff_id THEN
        RAISE EXCEPTION 'Тариф автомобиля не совпадает с тарифом заказа';
    END IF;

    UPDATE taxi.trips
    SET driver_id = p_driver_id,
        car_id = p_car_id,
        status_id = 2
    WHERE trip_id = p_trip_id;

    RETURN p_trip_id;
END;
$$;

CREATE OR REPLACE FUNCTION taxi.finish_trip(
    p_trip_id integer,
    p_driver_id integer,
    p_distance_km numeric
)
RETURNS numeric
LANGUAGE plpgsql
AS $$
DECLARE
    v_final_amount numeric;
BEGIN
    UPDATE taxi.trips AS t
    SET distance_km = p_distance_km,
        final_amount = taxi.calculate_trip_fare(t.tariff_id, p_distance_km),
        status_id = 4
    WHERE t.trip_id = p_trip_id
      AND t.driver_id = p_driver_id
      AND t.status_id = 3
    RETURNING t.final_amount INTO v_final_amount;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Завершить поездку в статусе «В пути» может назначенный водитель';
    END IF;

    RETURN v_final_amount;
END;
$$;

CREATE OR REPLACE FUNCTION taxi.cancel_trip(
    p_trip_id integer,
    p_actor_type text,
    p_actor_id integer
)
RETURNS integer
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_actor_type IS NULL OR p_actor_type NOT IN ('customer', 'driver') THEN
        RAISE EXCEPTION 'Укажите тип участника: customer или driver';
    END IF;

    UPDATE taxi.trips AS t
    SET status_id = 5
    WHERE t.trip_id = p_trip_id
      AND (
          (p_actor_type = 'customer'
           AND t.customer_id = p_actor_id
           AND t.status_id IN (1, 2))
          OR
          (p_actor_type = 'driver'
           AND t.driver_id = p_actor_id
           AND t.status_id = 2)
      );

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Отмена заказа №% недоступна для указанного участника или статуса',
            p_trip_id;
    END IF;

    RETURN p_trip_id;
END;
$$;