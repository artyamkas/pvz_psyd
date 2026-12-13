-- Выполнить один раз под суперпользователем (postgres) ПОСЛЕ ПР №8 и ПР №9
SET search_path = psyd, public;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Пароли тестовых сотрудников: admin/admin123, petrov/petrov123, sidorova/sidorova123, kozlov/kozlov123
UPDATE employee SET password_hash = crypt(login || '123', gen_salt('bf'));
UPDATE employee SET password_hash = crypt('admin123', gen_salt('bf')) WHERE login = 'admin';

-- Единственная учётная запись приложения: роли БД берутся через SET ROLE
CREATE ROLE pvz_app LOGIN PASSWORD 'app_pass' NOINHERIT;
GRANT pvz_admin, pvz_employee TO pvz_app;
GRANT USAGE ON SCHEMA psyd TO pvz_app;

-- Аутентификация без доступа к таблице employee
CREATE OR REPLACE FUNCTION authenticate(p_login VARCHAR, p_password TEXT)
RETURNS TABLE (employee_id BIGINT, full_name VARCHAR, role_name VARCHAR)
LANGUAGE sql SECURITY DEFINER SET search_path = psyd, public AS $$
  SELECT e.employee_id, e.full_name, r.name
  FROM employee e JOIN role r ON r.role_id = e.role_id
  WHERE e.login = p_login AND e.is_active
    AND e.password_hash = crypt(p_password, e.password_hash) $$;
REVOKE EXECUTE ON FUNCTION authenticate(VARCHAR, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION authenticate(VARCHAR, TEXT) TO pvz_app;

-- Запись в историю (BR-07): у сотрудника нет INSERT на operation, поэтому через DEFINER-процедуру
CREATE OR REPLACE PROCEDURE log_operation(p_order VARCHAR, p_login VARCHAR, p_type VARCHAR,
                                          p_prev VARCHAR, p_new VARCHAR, p_desc TEXT)
LANGUAGE sql SECURITY DEFINER SET search_path = psyd, public AS $$
  INSERT INTO operation (order_number, employee_id, operation_type_id,
                         previous_order_status_id, new_order_status_id, description)
  SELECT p_order, e.employee_id, t.operation_type_id,
         (SELECT order_status_id FROM order_status WHERE name = p_prev),
         (SELECT order_status_id FROM order_status WHERE name = p_new), p_desc
  FROM employee e, operation_type t
  WHERE e.login = p_login AND e.is_active AND t.name = p_type $$;
REVOKE EXECUTE ON PROCEDURE log_operation(VARCHAR,VARCHAR,VARCHAR,VARCHAR,VARCHAR,TEXT) FROM PUBLIC;
GRANT EXECUTE ON PROCEDURE log_operation(VARCHAR,VARCHAR,VARCHAR,VARCHAR,VARCHAR,TEXT) TO pvz_admin, pvz_employee;

-- issue_pvz_order пишет в operation, поэтому должна выполняться с правами владельца
ALTER PROCEDURE issue_pvz_order(VARCHAR, VARCHAR) SECURITY DEFINER SET search_path = psyd, public;

-- Сотруднику нужны только ФИО авторов операций (без логина, хеша и роли)
GRANT SELECT (employee_id, full_name) ON employee TO pvz_employee;
