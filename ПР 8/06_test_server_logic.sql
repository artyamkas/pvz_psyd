BEGIN;

DO $$
DECLARE
    v_order_number VARCHAR(50);
    v_second_order_number VARCHAR(50);
    v_product_number VARCHAR(50);

    v_received_status_id BIGINT;
    v_accepted_status_id BIGINT;
    v_ready_status_id BIGINT;
    v_issued_status_id BIGINT;

    v_product_received_status_id BIGINT;
    v_location_id BIGINT;

    v_is_occupied BOOLEAN;
    v_rejected BOOLEAN;
BEGIN
    -- Получение идентификаторов статусов
    SELECT order_status_id INTO v_received_status_id
    FROM order_status WHERE name = 'поступил';

    SELECT order_status_id INTO v_accepted_status_id
    FROM order_status WHERE name = 'принят на хранение';

    SELECT order_status_id INTO v_ready_status_id
    FROM order_status WHERE name = 'готов к выдаче';

    SELECT order_status_id INTO v_issued_status_id
    FROM order_status WHERE name = 'выдан';

    SELECT product_status_id INTO v_product_received_status_id
    FROM product_status WHERE name = 'поступил';

    -- Поиск свободного места хранения
    SELECT sl.storage_location_id
    INTO v_location_id
    FROM storage_location sl
    WHERE sl.is_occupied = FALSE
      AND NOT EXISTS (
          SELECT 1
          FROM customer_order co
          WHERE co.storage_location_id = sl.storage_location_id
      )
    ORDER BY sl.designation
    LIMIT 1;

    IF v_location_id IS NULL THEN
        RAISE EXCEPTION 'Не найдено свободное место хранения для теста';
    END IF;

    -- Формирование уникальных номеров тестовых записей
    v_order_number := 'TEST-' || txid_current()::TEXT;
    v_second_order_number := 'TEST-SECOND-' || txid_current()::TEXT;
    v_product_number := 'TEST-P-' || txid_current()::TEXT;

    -- -------------------------------------------------
    -- Проверка переходов статусов и размещения заказа
    -- -------------------------------------------------

    INSERT INTO customer_order (
        order_number,
        order_status_id,
        customer_name,
        customer_phone
    )
    VALUES (
        v_order_number,
        v_received_status_id,
        'Тестовый покупатель',
        '+70000000000'
    );

    INSERT INTO product (
        product_number,
        order_number,
        product_status_id,
        name
    )
    VALUES (
        v_product_number,
        v_order_number,
        v_product_received_status_id,
        'Тестовый товар'
    );

    -- Переход из "поступил" в "принят на хранение"
    UPDATE customer_order
    SET order_status_id = v_accepted_status_id
    WHERE order_number = v_order_number;

    -- Размещение заказа
    UPDATE customer_order
    SET storage_location_id = v_location_id
    WHERE order_number = v_order_number;

    SELECT is_occupied
    INTO v_is_occupied
    FROM storage_location
    WHERE storage_location_id = v_location_id;

    IF v_is_occupied IS NOT TRUE THEN
        RAISE EXCEPTION 'Триггер не установил признак занятости места';
    END IF;

    -- Переход в статус "готов к выдаче"
    UPDATE customer_order
    SET order_status_id = v_ready_status_id
    WHERE order_number = v_order_number;

    RAISE NOTICE 'Проверка допустимых переходов статусов пройдена';
    RAISE NOTICE 'Проверка автоматического занятия места пройдена';

    -- -------------------------------------------------
    -- Проверка запрета повторного занятия места
    -- -------------------------------------------------

    INSERT INTO customer_order (
        order_number,
        order_status_id,
        customer_name
    )
    VALUES (
        v_second_order_number,
        v_received_status_id,
        'Второй тестовый покупатель'
    );

    v_rejected := FALSE;

    BEGIN
        UPDATE customer_order
        SET storage_location_id = v_location_id
        WHERE order_number = v_second_order_number;

    EXCEPTION
        WHEN raise_exception THEN
            v_rejected := TRUE;
            RAISE NOTICE 'Повторное занятие места хранения запрещено';
    END;

    IF v_rejected IS NOT TRUE THEN
        RAISE EXCEPTION
            'Ошибка: триггер разрешил занять уже занятое место';
    END IF;

    -- -------------------------------------------------
    -- Проверка запрета недопустимого перехода статуса
    -- -------------------------------------------------

    v_rejected := FALSE;

    BEGIN
        UPDATE customer_order
        SET order_status_id = v_received_status_id
        WHERE order_number = v_order_number;

    EXCEPTION
        WHEN raise_exception THEN
            v_rejected := TRUE;
            RAISE NOTICE 'Недопустимый переход статуса заблокирован';
    END;

    IF v_rejected IS NOT TRUE THEN
        RAISE EXCEPTION
            'Ошибка: триггер разрешил недопустимый переход статуса';
    END IF;

        -- -------------------------------------------------
    -- Проверка процедуры выдачи заказа
    -- -------------------------------------------------

    -- Проверка запрета выдачи заказа с неготовым товаром
    v_rejected := FALSE;

    BEGIN
        CALL issue_pvz_order(v_order_number, 'petrov');

    EXCEPTION
        WHEN raise_exception THEN
            v_rejected := TRUE;
            RAISE NOTICE 'Процедура запретила выдачу заказа с неготовым товаром';
    END;

    IF v_rejected IS NOT TRUE THEN
        RAISE EXCEPTION
            'Ошибка: процедура разрешила выдать заказ с неготовым товаром';
    END IF;

    -- Подготовка товара к выдаче
    UPDATE product
    SET product_status_id = (
        SELECT product_status_id
        FROM product_status
        WHERE name = 'готов к выдаче'
    )
    WHERE order_number = v_order_number;

    -- Повторная проверка процедуры выдачи заказа
    CALL issue_pvz_order(v_order_number, 'petrov');

    -- Проверка статуса заказа и времени выдачи
    IF NOT EXISTS (
        SELECT 1
        FROM customer_order
        WHERE order_number = v_order_number
          AND order_status_id = v_issued_status_id
          AND issued_at IS NOT NULL
          AND storage_location_id IS NULL
    ) THEN
        RAISE EXCEPTION 'Некорректный результат выдачи заказа';
    END IF;

    -- Проверка статуса товара
    IF NOT EXISTS (
        SELECT 1
        FROM product p
        JOIN product_status ps
            ON ps.product_status_id = p.product_status_id
        WHERE p.order_number = v_order_number
          AND ps.name = 'выдан'
    ) THEN
        RAISE EXCEPTION 'Статус товара не был изменён на "выдан"';
    END IF;

    -- Проверка освобождения места хранения
    SELECT is_occupied
    INTO v_is_occupied
    FROM storage_location
    WHERE storage_location_id = v_location_id;

    IF v_is_occupied IS NOT FALSE THEN
        RAISE EXCEPTION 'Место хранения не было освобождено';
    END IF;

    -- Проверка записи в журнале операций
    IF NOT EXISTS (
        SELECT 1
        FROM operation o
        JOIN operation_type ot
            ON ot.operation_type_id = o.operation_type_id
        WHERE o.order_number = v_order_number
          AND ot.name = 'Выдача'
    ) THEN
        RAISE EXCEPTION 'Операция выдачи не записана в историю';
    END IF;

    RAISE NOTICE 'Проверка процедуры выдачи заказа пройдена';
    RAISE NOTICE 'Проверка изменения статуса товара пройдена';
    RAISE NOTICE 'Проверка освобождения места хранения пройдена';
    RAISE NOTICE 'Проверка записи операции в историю пройдена';

    -- -------------------------------------------------
    -- Проверка итогового состояния второго заказа
    -- -------------------------------------------------

    IF NOT EXISTS (
        SELECT 1
        FROM customer_order
        WHERE order_number = v_second_order_number
          AND storage_location_id IS NULL
    ) THEN
        RAISE EXCEPTION
            'Второй заказ получил некорректное место хранения';
    END IF;

END;
$$;


-- Проверка отчёта за текущий период
SELECT *
FROM get_pvz_report(
    CURRENT_TIMESTAMP - INTERVAL '30 days',
    CURRENT_TIMESTAMP
);


-- Проверка отчёта за период без операций
SELECT *
FROM get_pvz_report(
    '2099-01-01 00:00:00+03',
    '2099-12-31 23:59:59+03'
);


-- Отмена всех тестовых изменений
ROLLBACK;