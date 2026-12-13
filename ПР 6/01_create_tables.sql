CREATE TABLE role (
    role_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    description TEXT
);

CREATE TABLE employee (
    employee_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    role_id BIGINT NOT NULL,
    full_name VARCHAR(200) NOT NULL,
    login VARCHAR(100) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    CONSTRAINT fk_employee_role
        FOREIGN KEY (role_id)
        REFERENCES role (role_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_employee_full_name
        CHECK (BTRIM(full_name) <> '')
);

CREATE TABLE order_status (
    order_status_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    description TEXT
);

CREATE TABLE product_status (
    product_status_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    description TEXT
);

CREATE TABLE storage_location (
    storage_location_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    designation VARCHAR(50) NOT NULL UNIQUE,
    location VARCHAR(255) NOT NULL,
    is_occupied BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE customer_order (
    order_number VARCHAR(50) PRIMARY KEY,
    order_status_id BIGINT NOT NULL,
    storage_location_id BIGINT,
    customer_name VARCHAR(200) NOT NULL,
    customer_phone VARCHAR(30),
    received_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    issued_at TIMESTAMPTZ,
    returned_at TIMESTAMPTZ,

    CONSTRAINT fk_order_status
        FOREIGN KEY (order_status_id)
        REFERENCES order_status (order_status_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_order_storage_location
        FOREIGN KEY (storage_location_id)
        REFERENCES storage_location (storage_location_id)
        ON DELETE SET NULL,

    CONSTRAINT chk_order_dates
        CHECK (
            (issued_at IS NULL OR issued_at >= received_at)
            AND
            (returned_at IS NULL OR returned_at >= received_at)
        )
);

CREATE TABLE product (
    product_number VARCHAR(50) PRIMARY KEY,
    order_number VARCHAR(50) NOT NULL,
    product_status_id BIGINT NOT NULL,
    name VARCHAR(200) NOT NULL,
    description TEXT,
    placed_at TIMESTAMPTZ,

    CONSTRAINT fk_product_order
        FOREIGN KEY (order_number)
        REFERENCES customer_order (order_number)
        ON DELETE RESTRICT,

    CONSTRAINT fk_product_status
        FOREIGN KEY (product_status_id)
        REFERENCES product_status (product_status_id)
        ON DELETE RESTRICT,

    CONSTRAINT uq_product_order
        UNIQUE (order_number, product_number),

    CONSTRAINT chk_product_name
        CHECK (BTRIM(name) <> '')
);

CREATE TABLE operation_type (
    operation_type_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    description TEXT
);

CREATE TABLE operation (
    operation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_number VARCHAR(50) NOT NULL,
    employee_id BIGINT NOT NULL,
    operation_type_id BIGINT NOT NULL,
    product_number VARCHAR(50),

    previous_order_status_id BIGINT,
    new_order_status_id BIGINT,

    previous_product_status_id BIGINT,
    new_product_status_id BIGINT,

    operated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    description TEXT,

    CONSTRAINT fk_operation_order
        FOREIGN KEY (order_number)
        REFERENCES customer_order (order_number)
        ON DELETE RESTRICT,

    CONSTRAINT fk_operation_employee
        FOREIGN KEY (employee_id)
        REFERENCES employee (employee_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_operation_type
        FOREIGN KEY (operation_type_id)
        REFERENCES operation_type (operation_type_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_operation_product
        FOREIGN KEY (order_number, product_number)
        REFERENCES product (order_number, product_number)
        ON DELETE RESTRICT,

    CONSTRAINT fk_operation_previous_order_status
        FOREIGN KEY (previous_order_status_id)
        REFERENCES order_status (order_status_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_operation_new_order_status
        FOREIGN KEY (new_order_status_id)
        REFERENCES order_status (order_status_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_operation_previous_product_status
        FOREIGN KEY (previous_product_status_id)
        REFERENCES product_status (product_status_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_operation_new_product_status
        FOREIGN KEY (new_product_status_id)
        REFERENCES product_status (product_status_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_operation_product_status
        CHECK (
            product_number IS NOT NULL
            OR (
                previous_product_status_id IS NULL
                AND new_product_status_id IS NULL
            )
        )
);
