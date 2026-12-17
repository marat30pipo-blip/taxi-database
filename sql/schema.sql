CREATE SCHEMA taxi;

CREATE TABLE taxi.tariffs (
    tariff_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL,
    base_fare numeric(10, 2) NOT NULL CHECK (base_fare >= 0),
    price_per_km numeric(10, 2) NOT NULL CHECK (price_per_km > 0)
);

CREATE TABLE taxi.trip_statuses (
    status_id smallint PRIMARY KEY,
    name text NOT NULL
);

CREATE TABLE taxi.customers (
    customer_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name text NOT NULL CHECK (btrim(full_name) <> ''),
    phone text NOT NULL UNIQUE
        CHECK (phone ~ '^[+]7[0-9]{10}$')
);

CREATE TABLE taxi.drivers (
    driver_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name text NOT NULL CHECK (btrim(full_name) <> ''),
    license_number text NOT NULL UNIQUE
        CHECK (btrim(license_number) <> '')
);

CREATE TABLE taxi.cars (
    car_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    model text NOT NULL CHECK (btrim(model) <> ''),
    plate_number text NOT NULL UNIQUE
        CHECK (btrim(plate_number) <> ''),
    tariff_id integer NOT NULL,

    CONSTRAINT cars_tariff_fk
        FOREIGN KEY (tariff_id)
        REFERENCES taxi.tariffs (tariff_id)
        ON DELETE RESTRICT
        ON UPDATE NO ACTION
);

CREATE TABLE taxi.driver_cars (
    driver_id integer NOT NULL,
    car_id integer NOT NULL,

    CONSTRAINT driver_cars_pk
        PRIMARY KEY (driver_id, car_id),

    CONSTRAINT driver_cars_driver_fk
        FOREIGN KEY (driver_id)
        REFERENCES taxi.drivers (driver_id)
        ON DELETE RESTRICT
        ON UPDATE NO ACTION,

    CONSTRAINT driver_cars_car_fk
        FOREIGN KEY (car_id)
        REFERENCES taxi.cars (car_id)
        ON DELETE RESTRICT
        ON UPDATE NO ACTION
);

CREATE TABLE taxi.trips (
    trip_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id integer NOT NULL,
    tariff_id integer NOT NULL,
    status_id smallint NOT NULL DEFAULT 1,

    driver_id integer,
    car_id integer,

    pickup_address text NOT NULL CHECK (btrim(pickup_address) <> ''),
    destination_address text NOT NULL CHECK (btrim(destination_address) <> ''),
    payment_method text NOT NULL CHECK (payment_method IN ('cash', 'card')),
    comment text,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    distance_km numeric(8, 3) CHECK (distance_km > 0),
    final_amount numeric(10, 2) CHECK (final_amount > 0),

    CONSTRAINT trips_customer_fk
        FOREIGN KEY (customer_id)
        REFERENCES taxi.customers (customer_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,

    CONSTRAINT trips_tariff_fk
        FOREIGN KEY (tariff_id)
        REFERENCES taxi.tariffs (tariff_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,

    CONSTRAINT trips_status_fk
        FOREIGN KEY (status_id)
        REFERENCES taxi.trip_statuses (status_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,

    CONSTRAINT trips_driver_car_fk
        FOREIGN KEY (driver_id, car_id)
        REFERENCES taxi.driver_cars (driver_id, car_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,

    CONSTRAINT trips_driver_car_together_check
        CHECK ((driver_id IS NULL) = (car_id IS NULL)),

    CONSTRAINT trips_assignment_required_check
        CHECK (
            status_id NOT IN (2, 3, 4)
            OR (driver_id IS NOT NULL AND car_id IS NOT NULL)
        ),

    CONSTRAINT trips_completion_data_check
        CHECK (
            status_id <> 4
            OR (distance_km IS NOT NULL AND final_amount IS NOT NULL)
        )
);

CREATE TABLE taxi.payments (
    payment_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    trip_id integer NOT NULL UNIQUE,
    amount numeric(10, 2) NOT NULL CHECK (amount > 0),
    paid_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT payments_trip_fk
        FOREIGN KEY (trip_id)
        REFERENCES taxi.trips (trip_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION
);

CREATE TABLE taxi.trip_status_history (
    history_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    trip_id integer NOT NULL,
    old_status_id smallint NOT NULL,
    new_status_id smallint NOT NULL,
    changed_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT trip_history_trip_fk
        FOREIGN KEY (trip_id)
        REFERENCES taxi.trips (trip_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,

    CONSTRAINT trip_history_old_status_fk
        FOREIGN KEY (old_status_id)
        REFERENCES taxi.trip_statuses (status_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,

    CONSTRAINT trip_history_new_status_fk
        FOREIGN KEY (new_status_id)
        REFERENCES taxi.trip_statuses (status_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,

    CONSTRAINT trip_history_status_changed_check
        CHECK (old_status_id <> new_status_id)
);