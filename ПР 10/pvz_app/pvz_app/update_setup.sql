-- Выполнить под postgres. Заменяет log_operation (добавлен необязательный номер товара)
SET search_path = psyd, public;
DROP PROCEDURE IF EXISTS log_operation(VARCHAR,VARCHAR,VARCHAR,VARCHAR,VARCHAR,TEXT);
CREATE OR REPLACE PROCEDURE log_operation(p_order VARCHAR, p_login VARCHAR, p_type VARCHAR,
    p_prev VARCHAR, p_new VARCHAR, p_desc TEXT, p_product VARCHAR DEFAULT NULL)
LANGUAGE sql SECURITY DEFINER SET search_path = psyd, public AS $$
  INSERT INTO operation (order_number, employee_id, operation_type_id, product_number,
                         previous_order_status_id, new_order_status_id, description)
  SELECT p_order, e.employee_id, t.operation_type_id, p_product,
         (SELECT order_status_id FROM order_status WHERE name = p_prev),
         (SELECT order_status_id FROM order_status WHERE name = p_new), p_desc
  FROM employee e, operation_type t
  WHERE e.login = p_login AND e.is_active AND t.name = p_type $$;
REVOKE EXECUTE ON PROCEDURE log_operation(VARCHAR,VARCHAR,VARCHAR,VARCHAR,VARCHAR,TEXT,VARCHAR) FROM PUBLIC;
GRANT EXECUTE ON PROCEDURE log_operation(VARCHAR,VARCHAR,VARCHAR,VARCHAR,VARCHAR,TEXT,VARCHAR) TO pvz_admin, pvz_employee;

-- Тестовые заказы из ПР №8 не имели записи «Приёмка» у части заказов: дописываем её
INSERT INTO operation (order_number, employee_id, operation_type_id, new_order_status_id, operated_at, description)
SELECT o.order_number, (SELECT employee_id FROM employee WHERE login='petrov'),
       (SELECT operation_type_id FROM operation_type WHERE name='Приёмка'),
       (SELECT order_status_id FROM order_status WHERE name='поступил'), o.received_at, 'Регистрация поступления заказа'
FROM customer_order o
WHERE NOT EXISTS (SELECT 1 FROM operation x JOIN operation_type t ON t.operation_type_id=x.operation_type_id
                  WHERE x.order_number=o.order_number AND t.name='Приёмка' AND x.product_number IS NULL)
  AND o.order_number NOT LIKE 'ORD-2%';

-- Имитация внешней системы: заказы уже в БД, но ещё не приняты в ПВЗ
INSERT INTO customer_order (order_number, order_status_id, customer_name, customer_phone) VALUES
 ('ORD-2001', (SELECT order_status_id FROM order_status WHERE name='поступил'), 'Соколова Ирина Петровна', '+79992220001'),
 ('ORD-2002', (SELECT order_status_id FROM order_status WHERE name='поступил'), 'Дмитриев Олег Романович', '+79992220002'),
 ('ORD-2003', (SELECT order_status_id FROM order_status WHERE name='поступил'), 'Захарова Алина Сергеевна', '+79992220003')
ON CONFLICT DO NOTHING;
INSERT INTO product (product_number, order_number, product_status_id, name)
SELECT v.pn, v.o, (SELECT product_status_id FROM product_status WHERE name='поступил'), v.n
FROM (VALUES ('PR-101','ORD-2001','Чайник'),('PR-102','ORD-2001','Кружка'),('PR-103','ORD-2002','Рюкзак'),
             ('PR-104','ORD-2003','Плед'),('PR-105','ORD-2003','Подушка'),('PR-106','ORD-2003','Свеча')) AS v(pn,o,n)
ON CONFLICT DO NOTHING;




SET search_path = psyd, public;

INSERT INTO customer_order (order_number, order_status_id, customer_name, customer_phone) VALUES
 ('ORD-2004', (SELECT order_status_id FROM order_status WHERE name='поступил'), 'Белова Светлана Игоревна',   '+79992220004'),
 ('ORD-2005', (SELECT order_status_id FROM order_status WHERE name='поступил'), 'Ковалёв Роман Андреевич',    '+79992220005'),
 ('ORD-2006', (SELECT order_status_id FROM order_status WHERE name='поступил'), 'Громова Виктория Олеговна',  '+79992220006'),
 ('ORD-2007', (SELECT order_status_id FROM order_status WHERE name='поступил'), 'Тихонов Егор Владимирович',  '+79992220007'),
 ('ORD-2008', (SELECT order_status_id FROM order_status WHERE name='поступил'), 'Мельникова Полина Дмитриевна','+79992220008')
ON CONFLICT DO NOTHING;

INSERT INTO product (product_number, order_number, product_status_id, name, description)
SELECT v.pn, v.o, (SELECT product_status_id FROM product_status WHERE name='поступил'), v.n, v.d
FROM (VALUES
 ('PR-107','ORD-2004','Электронная книга','Ридер 6 дюймов'),
 ('PR-108','ORD-2004','Чехол для книги','Защитный чехол'),
 ('PR-109','ORD-2005','Кроссовки','Спортивная обувь'),
 ('PR-110','ORD-2006','Фен','Бытовая техника'),
 ('PR-111','ORD-2006','Расчёска','Аксессуар'),
 ('PR-112','ORD-2006','Зеркало','Настольное зеркало'),
 ('PR-113','ORD-2007','Веб-камера','Full HD'),
 ('PR-114','ORD-2007','Микрофон','USB-микрофон'),
 ('PR-115','ORD-2008','Набор посуды','6 предметов'),
 ('PR-116','ORD-2008','Сковорода','Антипригарная'),
 ('PR-117','ORD-2008','Лопатка','Силиконовая')
) AS v(pn, o, n, d)
ON CONFLICT DO NOTHING;
