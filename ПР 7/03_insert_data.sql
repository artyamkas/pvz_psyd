-- 1. Роли сотрудников
INSERT INTO role (name, description) VALUES
('Администратор', 'Полный доступ к функциям системы'),
('Сотрудник ПВЗ', 'Выполнение операций с заказами');

-- 2. Сотрудники
INSERT INTO employee (role_id, full_name, login, password_hash) VALUES
((SELECT role_id FROM role WHERE name = 'Администратор'),
 'Иванов Алексей Сергеевич', 'admin', 'test_hash_admin'),
((SELECT role_id FROM role WHERE name = 'Сотрудник ПВЗ'),
 'Петров Дмитрий Андреевич', 'petrov', 'test_hash_1'),
((SELECT role_id FROM role WHERE name = 'Сотрудник ПВЗ'),
 'Сидорова Анна Викторовна', 'sidorova', 'test_hash_2'),
((SELECT role_id FROM role WHERE name = 'Сотрудник ПВЗ'),
 'Козлов Максим Игоревич', 'kozlov', 'test_hash_3');

-- 3. Статусы заказов
INSERT INTO order_status (name, description) VALUES
('поступил', 'Заказ поступил в пункт выдачи'),
('принят на хранение', 'Заказ размещён в месте хранения'),
('готов к выдаче', 'Заказ подготовлен к выдаче клиенту'),
('выдан', 'Заказ выдан клиенту'),
('возвращен', 'Заказ возвращён');

-- 4. Статусы товаров
INSERT INTO product_status (name, description) VALUES
('поступил', 'Товар поступил в пункт выдачи'),
('принят на хранение', 'Товар принят на хранение'),
('готов к выдаче', 'Товар готов к выдаче'),
('выдан', 'Товар выдан клиенту'),
('возвращен', 'Товар возвращён');

-- 5. Места хранения
INSERT INTO storage_location (designation, location, is_occupied) VALUES
('A-01', 'Стеллаж A, ячейка 01', TRUE),
('A-02', 'Стеллаж A, ячейка 02', TRUE),
('A-03', 'Стеллаж A, ячейка 03', TRUE),
('A-04', 'Стеллаж A, ячейка 04', TRUE),
('A-05', 'Стеллаж A, ячейка 05', TRUE),
('A-06', 'Стеллаж A, ячейка 06', TRUE),
('B-01', 'Стеллаж B, ячейка 01', FALSE),
('B-02', 'Стеллаж B, ячейка 02', FALSE);

-- 6. Типы операций
INSERT INTO operation_type (name, description) VALUES
('Приёмка', 'Регистрация поступления заказа'),
('Размещение', 'Размещение заказа на хранение'),
('Подготовка к выдаче', 'Подготовка заказа к выдаче'),
('Выдача', 'Выдача заказа клиенту'),
('Возврат', 'Оформление возврата заказа');

-- 7. Заказы
INSERT INTO customer_order
(order_number, order_status_id, storage_location_id,
 customer_name, customer_phone, received_at, issued_at, returned_at)
VALUES
('ORD-1001',
 (SELECT order_status_id FROM order_status WHERE name = 'поступил'),
 NULL, 'Смирнов Павел Олегович', '+79991110001',
 '2026-11-20 09:00+03', NULL, NULL),

('ORD-1002',
 (SELECT order_status_id FROM order_status WHERE name = 'принят на хранение'),
 (SELECT storage_location_id FROM storage_location WHERE designation = 'A-01'),
 'Кузнецова Мария Игоревна', '+79991110002',
 '2026-11-20 10:00+03', NULL, NULL),

('ORD-1003',
 (SELECT order_status_id FROM order_status WHERE name = 'готов к выдаче'),
 (SELECT storage_location_id FROM storage_location WHERE designation = 'A-02'),
 'Васильев Андрей Петрович', '+79991110003',
 '2026-11-21 11:00+03', NULL, NULL),

('ORD-1004',
 (SELECT order_status_id FROM order_status WHERE name = 'выдан'),
 NULL, 'Попова Елена Сергеевна', '+79991110004',
 '2026-11-21 12:00+03', '2026-11-22 14:30+03', NULL),

('ORD-1005',
 (SELECT order_status_id FROM order_status WHERE name = 'возвращен'),
 NULL, 'Новиков Артём Дмитриевич', '+79991110005',
 '2026-11-22 09:00+03', NULL, '2026-11-24 16:00+03'),

('ORD-1006',
 (SELECT order_status_id FROM order_status WHERE name = 'готов к выдаче'),
 (SELECT storage_location_id FROM storage_location WHERE designation = 'A-03'),
 'Фёдорова Ольга Николаевна', '+79991110006',
 '2026-11-23 10:00+03', NULL, NULL),

('ORD-1007',
 (SELECT order_status_id FROM order_status WHERE name = 'принят на хранение'),
 (SELECT storage_location_id FROM storage_location WHERE designation = 'A-04'),
 'Морозов Илья Александрович', '+79991110007',
 '2026-11-23 11:30+03', NULL, NULL),

('ORD-1008',
 (SELECT order_status_id FROM order_status WHERE name = 'выдан'),
 NULL, 'Волкова Екатерина Андреевна', '+79991110008',
 '2026-11-24 09:00+03', '2026-11-25 13:15+03', NULL),

('ORD-1009',
 (SELECT order_status_id FROM order_status WHERE name = 'возвращен'),
 NULL, 'Алексеев Михаил Романович', '+79991110009',
 '2026-11-24 10:00+03', NULL, '2026-11-26 15:00+03'),

('ORD-1010',
 (SELECT order_status_id FROM order_status WHERE name = 'готов к выдаче'),
 (SELECT storage_location_id FROM storage_location WHERE designation = 'A-05'),
 'Лебедева Дарья Максимовна', '+79991110010',
 '2026-11-25 12:00+03', NULL, NULL),

('ORD-1011',
 (SELECT order_status_id FROM order_status WHERE name = 'поступил'),
 NULL, 'Григорьев Никита Павлович', '+79991110011',
 '2026-11-26 09:30+03', NULL, NULL),

('ORD-1012',
 (SELECT order_status_id FROM order_status WHERE name = 'принят на хранение'),
 (SELECT storage_location_id FROM storage_location WHERE designation = 'A-06'),
 'Орлова Анастасия Ильинична', '+79991110012',
 '2026-11-26 11:00+03', NULL, NULL);

-- 8. Товары
INSERT INTO product
(product_number, order_number, product_status_id, name, description, placed_at)
VALUES
('PR-001', 'ORD-1001', (SELECT product_status_id FROM product_status WHERE name = 'поступил'), 'Беспроводная мышь', 'Компьютерная периферия', NULL),
('PR-002', 'ORD-1001', (SELECT product_status_id FROM product_status WHERE name = 'поступил'), 'Коврик для мыши', 'Аксессуар', NULL),

('PR-003', 'ORD-1002', (SELECT product_status_id FROM product_status WHERE name = 'принят на хранение'), 'Клавиатура', 'Механическая клавиатура', '2026-11-20 10:30+03'),
('PR-004', 'ORD-1002', (SELECT product_status_id FROM product_status WHERE name = 'принят на хранение'), 'USB-накопитель', 'Флеш-накопитель 64 ГБ', '2026-11-20 10:30+03'),

('PR-005', 'ORD-1003', (SELECT product_status_id FROM product_status WHERE name = 'готов к выдаче'), 'Наушники', 'Беспроводные наушники', '2026-11-21 11:30+03'),
('PR-006', 'ORD-1003', (SELECT product_status_id FROM product_status WHERE name = 'готов к выдаче'), 'Чехол', 'Защитный чехол', '2026-11-21 11:30+03'),

('PR-007', 'ORD-1004', (SELECT product_status_id FROM product_status WHERE name = 'выдан'), 'Смартфон', 'Мобильное устройство', NULL),

('PR-008', 'ORD-1005', (SELECT product_status_id FROM product_status WHERE name = 'возвращен'), 'Умные часы', 'Электронное устройство', NULL),
('PR-009', 'ORD-1005', (SELECT product_status_id FROM product_status WHERE name = 'возвращен'), 'Ремешок', 'Аксессуар для часов', NULL),

('PR-010', 'ORD-1006', (SELECT product_status_id FROM product_status WHERE name = 'готов к выдаче'), 'Монитор', 'Монитор 24 дюйма', '2026-11-23 10:30+03'),
('PR-011', 'ORD-1006', (SELECT product_status_id FROM product_status WHERE name = 'готов к выдаче'), 'Кабель HDMI', 'Кабель 2 метра', '2026-11-23 10:30+03'),

('PR-012', 'ORD-1007', (SELECT product_status_id FROM product_status WHERE name = 'принят на хранение'), 'Рюкзак', 'Городской рюкзак', '2026-11-23 12:00+03'),

('PR-013', 'ORD-1008', (SELECT product_status_id FROM product_status WHERE name = 'выдан'), 'Портативная колонка', 'Аудиоустройство', NULL),

('PR-014', 'ORD-1009', (SELECT product_status_id FROM product_status WHERE name = 'возвращен'), 'Электрический чайник', 'Бытовая техника', NULL),

('PR-015', 'ORD-1010', (SELECT product_status_id FROM product_status WHERE name = 'готов к выдаче'), 'Внешний аккумулятор', 'Power Bank 20000 мАч', '2026-11-25 12:30+03'),
('PR-016', 'ORD-1010', (SELECT product_status_id FROM product_status WHERE name = 'готов к выдаче'), 'Зарядный кабель', 'USB Type-C', '2026-11-25 12:30+03'),

('PR-017', 'ORD-1011', (SELECT product_status_id FROM product_status WHERE name = 'поступил'), 'Настольная лампа', 'Светодиодная лампа', NULL),

('PR-018', 'ORD-1012', (SELECT product_status_id FROM product_status WHERE name = 'принят на хранение'), 'Книга', 'Художественная литература', '2026-11-26 11:30+03'),
('PR-019', 'ORD-1012', (SELECT product_status_id FROM product_status WHERE name = 'принят на хранение'), 'Блокнот', 'Канцелярский товар', '2026-11-26 11:30+03'),
('PR-020', 'ORD-1012', (SELECT product_status_id FROM product_status WHERE name = 'принят на хранение'), 'Ручка', 'Канцелярский товар', '2026-11-26 11:30+03');


-- 9. История операций с заказами
INSERT INTO operation (
    order_number,
    employee_id,
    operation_type_id,
    previous_order_status_id,
    new_order_status_id,
    operated_at,
    description
)
SELECT
    v.order_number,
    e.employee_id,
    ot.operation_type_id,
    ps.order_status_id,
    ns.order_status_id,
    v.operated_at::TIMESTAMPTZ,
    v.description
FROM (VALUES
    ('ORD-1001', 'petrov', 'Приёмка', NULL::VARCHAR, 'поступил', '2026-11-20 09:00+03', 'Регистрация поступления заказа'),
    ('ORD-1002', 'sidorova', 'Размещение', 'поступил', 'принят на хранение', '2026-11-20 10:30+03', 'Размещение заказа в ячейке A-01'),
    ('ORD-1003', 'petrov', 'Подготовка к выдаче', 'принят на хранение', 'готов к выдаче', '2026-11-21 12:00+03', 'Заказ подготовлен к выдаче'),
    ('ORD-1004', 'kozlov', 'Выдача', 'готов к выдаче', 'выдан', '2026-11-22 14:30+03', 'Заказ выдан клиенту'),
    ('ORD-1005', 'sidorova', 'Возврат', 'готов к выдаче', 'возвращен', '2026-11-24 16:00+03', 'Оформлен возврат заказа'),
    ('ORD-1006', 'petrov', 'Подготовка к выдаче', 'принят на хранение', 'готов к выдаче', '2026-11-24 10:00+03', 'Заказ подготовлен к выдаче'),
    ('ORD-1007', 'sidorova', 'Размещение', 'поступил', 'принят на хранение', '2026-11-23 12:00+03', 'Размещение заказа в ячейке A-04'),
    ('ORD-1008', 'kozlov', 'Выдача', 'готов к выдаче', 'выдан', '2026-11-25 13:15+03', 'Заказ выдан клиенту'),
    ('ORD-1009', 'petrov', 'Возврат', 'готов к выдаче', 'возвращен', '2026-11-26 15:00+03', 'Оформлен возврат заказа'),
    ('ORD-1010', 'kozlov', 'Подготовка к выдаче', 'принят на хранение', 'готов к выдаче', '2026-11-26 12:30+03', 'Заказ подготовлен к выдаче'),
    ('ORD-1011', 'petrov', 'Приёмка', NULL::VARCHAR, 'поступил', '2026-11-26 09:30+03', 'Регистрация поступления заказа'),
    ('ORD-1012', 'sidorova', 'Размещение', 'поступил', 'принят на хранение', '2026-11-26 11:30+03', 'Размещение заказа в ячейке A-06')
) AS v(order_number, login, operation_name,
       previous_status, new_status, operated_at, description)
JOIN employee e ON e.login = v.login
JOIN operation_type ot ON ot.name = v.operation_name
LEFT JOIN order_status ps ON ps.name = v.previous_status
JOIN order_status ns ON ns.name = v.new_status;


SELECT 'role' AS table_name, COUNT(*) FROM role
UNION ALL
SELECT 'employee', COUNT(*) FROM employee
UNION ALL
SELECT 'order_status', COUNT(*) FROM order_status
UNION ALL
SELECT 'product_status', COUNT(*) FROM product_status
UNION ALL
SELECT 'storage_location', COUNT(*) FROM storage_location
UNION ALL
SELECT 'operation_type', COUNT(*) FROM operation_type
UNION ALL
SELECT 'customer_order', COUNT(*) FROM customer_order
UNION ALL
SELECT 'product', COUNT(*) FROM product
UNION ALL
SELECT 'operation', COUNT(*) FROM operation;
