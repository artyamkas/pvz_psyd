-- =====================================================
-- 1. Функция формирования отчёта за выбранный период
-- =====================================================

DROP FUNCTION IF EXISTS get_pvz_report(TIMESTAMPTZ, TIMESTAMPTZ);

CREATE OR REPLACE FUNCTION get_pvz_report(
    p_date_from TIMESTAMPTZ,
    p_date_to TIMESTAMPTZ
)
RETURNS TABLE (
    received_orders BIGINT,
    issued_orders BIGINT,
    returned_orders BIGINT,
    stored_orders BIGINT,
    occupied_locations BIGINT,
    free_locations BIGINT
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        COUNT(DISTINCT o.order_number)
            FILTER (WHERE ot.name = 'Приёмка'),

        COUNT(DISTINCT o.order_number)
            FILTER (WHERE ot.name = 'Выдача'),

        COUNT(DISTINCT o.order_number)
            FILTER (WHERE ot.name = 'Возврат'),

        (
            SELECT COUNT(*)
            FROM customer_order co
            JOIN order_status os
                ON os.order_status_id = co.order_status_id
            WHERE co.storage_location_id IS NOT NULL
              AND os.name IN (
                  'принят на хранение',
                  'готов к выдаче'
              )
        ),

        (
            SELECT COUNT(*)
            FROM storage_location
            WHERE is_occupied = TRUE
        ),

        (
            SELECT COUNT(*)
            FROM storage_location
            WHERE is_occupied = FALSE
        )

    FROM operation o
    JOIN operation_type ot
        ON ot.operation_type_id = o.operation_type_id
    WHERE o.operated_at >= p_date_from
      AND o.operated_at <= p_date_to;
$$;


-- =====================================================
-- 2. Процедура выдачи заказа
-- =====================================================

DROP PROCEDURE IF EXISTS issue_pvz_order(VARCHAR, VARCHAR);

CREATE OR REPLACE PROCEDURE issue_pvz_order(
    p_order_number VARCHAR(50),
    p_employee_login VARCHAR(100)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_previous_status_id BIGINT;
    v_issued_status_id BIGINT;
    v_employee_id BIGINT;
    v_operation_type_id BIGINT;
    v_current_status_name VARCHAR(100);
BEGIN
    -- Проверка существования заказа и получение его статуса
    SELECT co.order_status_id, os.name
    INTO v_previous_status_id, v_current_status_name
    FROM customer_order co
    JOIN order_status os
        ON os.order_status_id = co.order_status_id
    WHERE co.order_number = p_order_number
    FOR UPDATE OF co;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Заказ % не найден', p_order_number;
    END IF;

    -- Выдавать можно только подготовленный заказ
    IF v_current_status_name <> 'готов к выдаче' THEN
        RAISE EXCEPTION
            'Нельзя выдать заказ %. Текущий статус: %',
            p_order_number, v_current_status_name;
    END IF;

    -- Проверка статусов товаров в заказе
    IF EXISTS (
        SELECT 1
        FROM product p
        JOIN product_status ps
            ON ps.product_status_id = p.product_status_id
        WHERE p.order_number = p_order_number
          AND ps.name <> 'готов к выдаче'
    ) THEN
        RAISE EXCEPTION
            'Не все товары заказа % готовы к выдаче',
            p_order_number;
    END IF;

    -- Получение идентификатора активного сотрудника
    SELECT employee_id
    INTO v_employee_id
    FROM employee
    WHERE login = p_employee_login
      AND is_active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Активный сотрудник с логином % не найден',
            p_employee_login;
    END IF;

    -- Получение статуса "выдан"
    SELECT order_status_id
    INTO v_issued_status_id
    FROM order_status
    WHERE name = 'выдан';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Статус "выдан" не найден';
    END IF;

    -- Получение типа операции "Выдача"
    SELECT operation_type_id
    INTO v_operation_type_id
    FROM operation_type
    WHERE name = 'Выдача';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Тип операции "Выдача" не найден';
    END IF;

    -- Изменение статуса заказа и фиксация времени выдачи
    UPDATE customer_order
    SET order_status_id = v_issued_status_id,
        issued_at = CURRENT_TIMESTAMP,
        storage_location_id = NULL
    WHERE order_number = p_order_number;

    -- Изменение статусов всех товаров заказа
    UPDATE product
    SET product_status_id = (
        SELECT product_status_id
        FROM product_status
        WHERE name = 'выдан'
    )
    WHERE order_number = p_order_number;

    -- Запись операции в историю
    INSERT INTO operation (
        order_number,
        employee_id,
        operation_type_id,
        previous_order_status_id,
        new_order_status_id,
        description
    )
    VALUES (
        p_order_number,
        v_employee_id,
        v_operation_type_id,
        v_previous_status_id,
        v_issued_status_id,
        'Выдача заказа'
    );
END;
$$;


-- =====================================================
-- 3. Общая триггерная функция
-- =====================================================

CREATE OR REPLACE FUNCTION pvz_order_trigger_function()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_status_name VARCHAR(100);
    v_new_status_name VARCHAR(100);
    v_location_id BIGINT;
    v_location_exists BOOLEAN;
BEGIN

    -- Проверка последовательности изменения статуса заказа
    IF TG_ARGV[0] = 'status' THEN

        IF NEW.order_status_id IS DISTINCT FROM OLD.order_status_id THEN

            SELECT name
            INTO v_old_status_name
            FROM order_status
            WHERE order_status_id = OLD.order_status_id;

            SELECT name
            INTO v_new_status_name
            FROM order_status
            WHERE order_status_id = NEW.order_status_id;

            IF NOT (
                (v_old_status_name = 'поступил'
                    AND v_new_status_name = 'принят на хранение')
                OR
                (v_old_status_name = 'принят на хранение'
                    AND v_new_status_name = 'готов к выдаче')
                OR
                (v_old_status_name = 'готов к выдаче'
                    AND v_new_status_name = 'выдан')
                OR
                (v_old_status_name = 'готов к выдаче'
                    AND v_new_status_name = 'возвращен')
                OR
                (v_old_status_name = 'выдан'
                    AND v_new_status_name = 'возвращен')
            ) THEN
                RAISE EXCEPTION
                    'Недопустимый переход статуса заказа: % -> %',
                    v_old_status_name,
                    v_new_status_name;
            END IF;
        END IF;

    -- Контроль размещения и освобождения мест хранения
    ELSIF TG_ARGV[0] = 'storage' THEN

        IF TG_OP = 'UPDATE' THEN
			IF NEW.storage_location_id
       			IS NOT DISTINCT FROM OLD.storage_location_id THEN
        			RETURN NEW;
    		END IF;
		END IF;

        -- Проверка и блокировка нового места хранения
        IF NEW.storage_location_id IS NOT NULL THEN

            SELECT storage_location_id
            INTO v_location_id
            FROM storage_location
            WHERE storage_location_id = NEW.storage_location_id
            FOR UPDATE;

            IF NOT FOUND THEN
                RAISE EXCEPTION
                    'Указанное место хранения не существует';
            END IF;

            -- Проверка, не размещён ли там другой заказ
            IF EXISTS (
                SELECT 1
                FROM customer_order
                WHERE storage_location_id = NEW.storage_location_id
                  AND order_number <> NEW.order_number
            ) THEN
                RAISE EXCEPTION
                    'Место хранения уже занято другим заказом';
            END IF;
        END IF;

        -- Освобождение прежнего места
		IF TG_OP = 'UPDATE' THEN
		    IF OLD.storage_location_id IS NOT NULL THEN
		        UPDATE storage_location
		        SET is_occupied = FALSE
		        WHERE storage_location_id = OLD.storage_location_id;
		    END IF;
		END IF;

        -- Занятие нового места
        IF NEW.storage_location_id IS NOT NULL THEN

            UPDATE storage_location
            SET is_occupied = TRUE
            WHERE storage_location_id = NEW.storage_location_id;
        END IF;

    END IF;

    RETURN NEW;
END;
$$;


-- =====================================================
-- 4. Триггер проверки изменения статуса заказа
-- =====================================================

DROP TRIGGER IF EXISTS trg_check_order_status
ON customer_order;

CREATE TRIGGER trg_check_order_status
BEFORE UPDATE OF order_status_id
ON customer_order
FOR EACH ROW
EXECUTE FUNCTION pvz_order_trigger_function('status');


-- =====================================================
-- 5. Триггер контроля мест хранения
-- =====================================================

DROP TRIGGER IF EXISTS trg_control_storage_location
ON customer_order;

CREATE TRIGGER trg_control_storage_location
BEFORE INSERT OR UPDATE OF storage_location_id
ON customer_order
FOR EACH ROW
EXECUTE FUNCTION pvz_order_trigger_function('storage');
