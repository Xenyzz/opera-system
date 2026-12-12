BEGIN;

-- Upgrade databases where 003_menu_catalog_and_volume_pricing.sql was applied
-- before menu item ordering was added. This migration does not reseed menu
-- data or change prices.
DO $$
DECLARE
    had_sort_order BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = current_schema()
          AND table_name = 'menu_items'
          AND column_name = 'sort_order'
    ) INTO had_sort_order;

    ALTER TABLE menu_items
        ADD COLUMN IF NOT EXISTS sort_order INTEGER NOT NULL DEFAULT 0;

    -- Initialize ordering only when this migration adds the column. This
    -- leaves an already configured menu order untouched on reruns/upgrades.
    IF NOT had_sort_order THEN
        WITH ordered_items AS (
            SELECT id,
                   ROW_NUMBER() OVER (
                       PARTITION BY category_id
                       ORDER BY id
                   ) - 1 AS new_sort_order
            FROM menu_items
        )
        UPDATE menu_items AS item
        SET sort_order = ordered_items.new_sort_order
        FROM ordered_items
        WHERE item.id = ordered_items.id;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'menu_items_sort_order_check'
          AND conrelid = 'menu_items'::regclass
    ) THEN
        ALTER TABLE menu_items
            ADD CONSTRAINT menu_items_sort_order_check
            CHECK (sort_order >= 0);
    END IF;
END $$;

COMMIT;
