-- =====================================================
-- ЗАПРОС 1.
-- Поиск заказов по номеру, ФИО, телефону или статусу
-- WHERE, ORDER BY
-- =====================================================

SELECT
    co.order_number,
    co.customer_name,
    co.customer_phone,
    os.name AS order_status,
    co.received_at
FROM customer_order co
JOIN order_status os
    ON co.order_status_id = os.order_status_id
WHERE co.customer_name ILIKE '%Мария%'
   OR co.order_number = 'ORD-1002'
   OR co.customer_phone = '+79991110002'
   OR os.name = 'готов к выдаче'
ORDER BY co.received_at DESC;


-- =====================================================
-- ЗАПРОС 2.
-- Получение полной информации о заказе и его составе
-- JOIN четырёх таблиц
-- =====================================================

SELECT
    co.order_number,
    co.customer_name,
    co.customer_phone,
    co.received_at,
    os.name AS order_status,
    p.product_number,
    p.name AS product_name,
    ps.name AS product_status,
    sl.designation AS storage_cell,
    sl.location AS storage_location
FROM customer_order co
JOIN order_status os
    ON co.order_status_id = os.order_status_id
JOIN product p
    ON co.order_number = p.order_number
JOIN product_status ps
    ON p.product_status_id = ps.product_status_id
LEFT JOIN storage_location sl
    ON co.storage_location_id = sl.storage_location_id
WHERE co.order_number = 'ORD-1003'
ORDER BY p.name;


-- =====================================================
-- ЗАПРОС 3.
-- Получение списка заказов, находящихся на хранении
-- JOIN, WHERE, ORDER BY
-- =====================================================

SELECT
    co.order_number,
    co.customer_name,
    os.name AS order_status,
    co.received_at,
    sl.designation AS storage_cell,
    sl.location
FROM customer_order co
JOIN order_status os
    ON co.order_status_id = os.order_status_id
JOIN storage_location sl
    ON co.storage_location_id = sl.storage_location_id
WHERE os.name IN ('принят на хранение', 'готов к выдаче')
ORDER BY co.received_at;


-- =====================================================
-- ЗАПРОС 4.
-- Получение информации о свободных и занятых ячейках
-- WHERE, CASE, ORDER BY
-- =====================================================

SELECT
    designation,
    location,
    CASE
        WHEN is_occupied = TRUE THEN 'Занята'
        ELSE 'Свободна'
    END AS storage_status
FROM storage_location
ORDER BY is_occupied DESC, designation;


-- =====================================================
-- ЗАПРОС 5.
-- Формирование статистики по количеству заказов
-- в каждом статусе
-- GROUP BY, COUNT
-- =====================================================

SELECT
    os.name AS order_status,
    COUNT(co.order_number) AS orders_count
FROM order_status os
LEFT JOIN customer_order co
    ON os.order_status_id = co.order_status_id
GROUP BY os.order_status_id, os.name
ORDER BY orders_count DESC;


-- =====================================================
-- ЗАПРОС 6.
-- Формирование отчёта о работе ПВЗ за выбранный период
-- CTE, JOIN, агрегатные функции, фильтрация
-- =====================================================

WITH period_statistics AS (
    SELECT
        COUNT(*) FILTER (
            WHERE os.name = 'поступил'
        ) AS received_orders,

        COUNT(*) FILTER (
            WHERE os.name = 'выдан'
        ) AS issued_orders,

        COUNT(*) FILTER (
            WHERE os.name = 'возвращен'
        ) AS returned_orders

    FROM customer_order co
    JOIN order_status os
        ON co.order_status_id = os.order_status_id
    WHERE co.received_at >= '2026-11-20 00:00+03'
      AND co.received_at < '2026-11-27 00:00+03'
)
SELECT
    received_orders,
    issued_orders,
    returned_orders
FROM period_statistics;


-- =====================================================
-- ЗАПРОС 7.
-- Получение истории операций с заказами
-- JOIN пяти таблиц, ORDER BY
-- =====================================================

SELECT
    op.operation_id,
    co.order_number,
    co.customer_name,
    ot.name AS operation_type,
    e.full_name AS employee_name,
    ps.name AS previous_status,
    ns.name AS new_status,
    op.operated_at,
    op.description
FROM operation op
JOIN customer_order co
    ON op.order_number = co.order_number
JOIN operation_type ot
    ON op.operation_type_id = ot.operation_type_id
JOIN employee e
    ON op.employee_id = e.employee_id
LEFT JOIN order_status ps
    ON op.previous_order_status_id = ps.order_status_id
LEFT JOIN order_status ns
    ON op.new_order_status_id = ns.order_status_id
ORDER BY op.operated_at DESC;


-- =====================================================
-- ЗАПРОС 8.
-- Анализ количества операций, выполненных сотрудниками
-- JOIN, GROUP BY, COUNT, ORDER BY
-- =====================================================

SELECT
    e.full_name,
    r.name AS employee_role,
    COUNT(op.operation_id) AS operations_count
FROM employee e
JOIN role r
    ON e.role_id = r.role_id
LEFT JOIN operation op
    ON e.employee_id = op.employee_id
GROUP BY e.employee_id, e.full_name, r.name
ORDER BY operations_count DESC;


-- =====================================================
-- ЗАПРОС 9.
-- Поиск заказов, содержащих более одного товара
-- GROUP BY, HAVING, COUNT
-- =====================================================

SELECT
    co.order_number,
    co.customer_name,
    COUNT(p.product_number) AS products_count
FROM customer_order co
JOIN product p
    ON co.order_number = p.order_number
GROUP BY co.order_number, co.customer_name
HAVING COUNT(p.product_number) > 1
ORDER BY products_count DESC;


-- =====================================================
-- ЗАПРОС 10.
-- Получение сводной информации о текущей загрузке ПВЗ
-- Агрегирование, CASE, несколько показателей
-- =====================================================

SELECT
    COUNT(*) AS total_locations,

    COUNT(*) FILTER (
        WHERE is_occupied = TRUE
    ) AS occupied_locations,

    COUNT(*) FILTER (
        WHERE is_occupied = FALSE
    ) AS free_locations,

    ROUND(
        COUNT(*) FILTER (
            WHERE is_occupied = TRUE
        ) * 100.0 / NULLIF(COUNT(*), 0),
        2
    ) AS occupancy_percentage,

    (
        SELECT COUNT(*)
        FROM customer_order co
        JOIN order_status os
            ON co.order_status_id = os.order_status_id
        WHERE os.name IN ('принят на хранение', 'готов к выдаче')
    ) AS orders_in_storage

FROM storage_location;
