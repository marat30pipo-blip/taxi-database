CREATE OR REPLACE FUNCTION taxi.check_trip_status_transition()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.status_id = 4
       AND (NEW.distance_km, NEW.final_amount)
           IS DISTINCT FROM (OLD.distance_km, OLD.final_amount) THEN
        RAISE EXCEPTION
            'Расстояние и стоимость завершённого заказа №% менять нельзя',
            OLD.trip_id;
    END IF;

    IF NEW.status_id IS NOT DISTINCT FROM OLD.status_id THEN
        RETURN NEW;
    END IF;

    IF (OLD.status_id, NEW.status_id) IN (
        (1, 2),
        (1, 5),
        (2, 3),
        (2, 5),
        (3, 4)
    ) THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'Переход из статуса % в статус % запрещён',
        OLD.status_id, NEW.status_id;
END;
$$;

CREATE TRIGGER trips_check_status_transition
BEFORE UPDATE OF status_id, distance_km, final_amount ON taxi.trips
FOR EACH ROW
EXECUTE FUNCTION taxi.check_trip_status_transition();

CREATE OR REPLACE FUNCTION taxi.check_trip_payment()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_status_id smallint;
    v_final_amount numeric;
BEGIN
    SELECT t.status_id, t.final_amount
    INTO v_status_id, v_final_amount
    FROM taxi.trips AS t
    WHERE t.trip_id = NEW.trip_id
    FOR SHARE;

    IF v_status_id IS DISTINCT FROM 4 THEN
        RAISE EXCEPTION 'Оплата возможна только для завершённой поездки. Заказ №%',
            NEW.trip_id;
    END IF;

    IF NEW.amount IS DISTINCT FROM v_final_amount THEN
        RAISE EXCEPTION 'Сумма оплаты % не совпадает со стоимостью заказа №%: %',
            NEW.amount, NEW.trip_id, v_final_amount;
    END IF;

    RETURN NULL;
END;
$$;

CREATE TRIGGER payments_check_trip
AFTER INSERT OR UPDATE ON taxi.payments
FOR EACH ROW
EXECUTE FUNCTION taxi.check_trip_payment();


CREATE OR REPLACE FUNCTION taxi.log_trip_status_change()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO taxi.trip_status_history (
        trip_id, old_status_id, new_status_id
    )
    VALUES (
        NEW.trip_id, OLD.status_id, NEW.status_id
    );

    RETURN NULL;
END;
$$;

CREATE TRIGGER trips_log_status_change
AFTER UPDATE OF status_id ON taxi.trips
FOR EACH ROW
WHEN (OLD.status_id IS DISTINCT FROM NEW.status_id)
EXECUTE FUNCTION taxi.log_trip_status_change();