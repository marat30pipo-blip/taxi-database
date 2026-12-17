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