-- =====================================================
-- Проверка 1. Разрешённое чтение сотрудником
-- =====================================================

SET ROLE pvz_employee;

SELECT *
FROM psyd.customer_order;

RESET ROLE;


-- =====================================================
-- Проверка 2. Разрешённое изменение сотрудником
-- =====================================================

SET ROLE pvz_employee;

UPDATE psyd.customer_order
SET customer_name = customer_name
WHERE FALSE;

RESET ROLE;


-- =====================================================
-- Проверка 3. Запрещённое удаление заказа
-- =====================================================

SET ROLE pvz_employee;

DELETE FROM psyd.customer_order
WHERE FALSE;

RESET ROLE;


-- =====================================================
-- Проверка 4. Запрещённый доступ к сотрудникам
-- =====================================================

SET ROLE pvz_employee;

SELECT *
FROM psyd.employee;

RESET ROLE;


-- =====================================================
-- Проверка 5. Разграничение выполнения функции
-- =====================================================

-- Администратор: выполнение разрешено
SET ROLE pvz_admin;

SELECT *
FROM psyd.get_pvz_report(
    NOW() - INTERVAL '30 days',
    NOW()
);

RESET ROLE;


-- Сотрудник: выполнение запрещено
SET ROLE pvz_employee;

SELECT *
FROM psyd.get_pvz_report(
    NOW() - INTERVAL '30 days',
    NOW()
);

RESET ROLE;