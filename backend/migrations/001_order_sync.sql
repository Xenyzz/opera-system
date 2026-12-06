
BEGIN;

-- 1. Время ожидания в меню
ALTER TABLE menu_items
ADD COLUMN IF NOT EXISTS wait_minutes INTEGER;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'menu_items_wait_minutes_check'
    ) THEN
        ALTER TABLE menu_items
        ADD CONSTRAINT menu_items_wait_minutes_check
        CHECK (wait_minutes IS NULL OR wait_minutes >= 0);
    END IF;
END $$;


-- 2. Мягкое удаление позиций из чека
ALTER TABLE bill_items
ADD COLUMN IF NOT EXISTS is_deleted BOOLEAN NOT NULL DEFAULT FALSE;


-- 3. Убираем статусы приготовления
ALTER TABLE production_orders
DROP CONSTRAINT IF EXISTS production_orders_status_check;

ALTER TABLE production_orders
DROP COLUMN IF EXISTS status,
DROP COLUMN IF EXISTS accepted_at,
DROP COLUMN IF EXISTS ready_at,
DROP COLUMN IF EXISTS completed_at;


-- 4. Локальное скрытие позиции на кухне/баре
ALTER TABLE order_items
ADD COLUMN IF NOT EXISTS is_hidden BOOLEAN NOT NULL DEFAULT FALSE;


-- 5. Один заказ на одну станцию в рамках чека
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'production_orders_bill_station_key'
    ) THEN
        ALTER TABLE production_orders
        ADD CONSTRAINT production_orders_bill_station_key
        UNIQUE (bill_id, order_type);
    END IF;
END $$;


-- 6. Одна копия позиции чека в производственном заказе
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'order_items_bill_item_id_key'
    ) THEN
        ALTER TABLE order_items
        ADD CONSTRAINT order_items_bill_item_id_key
        UNIQUE (bill_item_id);
    END IF;
END $$;

COMMIT;
