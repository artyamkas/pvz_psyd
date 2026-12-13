-- 1. Создание ролей
CREATE ROLE pvz_admin NOLOGIN;
CREATE ROLE pvz_employee NOLOGIN;

-- 2. Создание тестовых пользователей
CREATE USER test_admin WITH PASSWORD 'Admin123_test';
CREATE USER test_employee WITH PASSWORD 'Employee123_test';

GRANT pvz_admin TO test_admin;
GRANT pvz_employee TO test_employee;

-- 3. Права администратора
GRANT USAGE ON SCHEMA psyd TO pvz_admin;

GRANT ALL PRIVILEGES
ON ALL TABLES IN SCHEMA psyd
TO pvz_admin;

GRANT ALL PRIVILEGES
ON ALL SEQUENCES IN SCHEMA psyd
TO pvz_admin;

GRANT EXECUTE
ON FUNCTION psyd.get_pvz_report(TIMESTAMPTZ, TIMESTAMPTZ)
TO pvz_admin;

GRANT EXECUTE
ON PROCEDURE psyd.issue_pvz_order(VARCHAR, VARCHAR)
TO pvz_admin;

-- 4. Права сотрудника
GRANT USAGE ON SCHEMA psyd TO pvz_employee;

GRANT SELECT ON
    psyd.customer_order,
    psyd.product,
    psyd.storage_location,
    psyd.order_status,
    psyd.product_status,
    psyd.operation_type,
    psyd.operation
TO pvz_employee;

GRANT INSERT ON
    psyd.customer_order,
    psyd.product
TO pvz_employee;

GRANT UPDATE ON
    psyd.customer_order,
    psyd.product,
    psyd.storage_location
TO pvz_employee;

REVOKE DELETE ON
    psyd.customer_order,
    psyd.product
FROM pvz_employee;

REVOKE INSERT, UPDATE, DELETE
ON psyd.operation
FROM pvz_employee;

REVOKE ALL PRIVILEGES ON
    psyd.employee,
    psyd.role
FROM pvz_employee;

REVOKE EXECUTE
ON FUNCTION psyd.get_pvz_report(TIMESTAMPTZ, TIMESTAMPTZ)
FROM pvz_employee;

GRANT EXECUTE
ON PROCEDURE psyd.issue_pvz_order(VARCHAR, VARCHAR)
TO pvz_employee;

-- 5. Ограничение общего доступа
REVOKE EXECUTE
ON FUNCTION psyd.get_pvz_report(TIMESTAMPTZ, TIMESTAMPTZ)
FROM PUBLIC;

REVOKE EXECUTE
ON PROCEDURE psyd.issue_pvz_order(VARCHAR, VARCHAR)
FROM PUBLIC;