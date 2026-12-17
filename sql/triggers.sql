CREATE OR REPLACE FUNCTION taxi.check_trip_status_transition()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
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
BEFORE UPDATE OF status_id ON taxi.trips
FOR EACH ROW
EXECUTE FUNCTION taxi.check_trip_status_transition();