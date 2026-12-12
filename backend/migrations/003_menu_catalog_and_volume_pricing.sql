BEGIN;

CREATE TABLE IF NOT EXISTS menu_categories (
    id BIGSERIAL PRIMARY KEY,
    slug VARCHAR(100) NOT NULL UNIQUE,
    name VARCHAR(150) NOT NULL,
    parent_id BIGINT NULL REFERENCES menu_categories(id) ON DELETE RESTRICT,
    sort_order INTEGER NOT NULL DEFAULT 0 CHECK (sort_order >= 0),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE menu_items
    ADD COLUMN IF NOT EXISTS category_id BIGINT NULL,
    ADD COLUMN IF NOT EXISTS pricing_mode VARCHAR(20) NOT NULL DEFAULT 'fixed',
    ADD COLUMN IF NOT EXISTS seed_key VARCHAR(100) NULL,
    ADD COLUMN IF NOT EXISTS sort_order INTEGER NOT NULL DEFAULT 0;
ALTER TABLE menu_variants ADD COLUMN IF NOT EXISTS seed_key VARCHAR(120) NULL;
ALTER TABLE bill_items
    ADD COLUMN IF NOT EXISTS pricing_mode VARCHAR(20) NOT NULL DEFAULT 'fixed',
    ADD COLUMN IF NOT EXISTS volume_ml INTEGER NULL,
    ADD COLUMN IF NOT EXISTS price_per_50ml NUMERIC(10, 2) NULL;
ALTER TABLE order_items
    ADD COLUMN IF NOT EXISTS pricing_mode VARCHAR(20) NOT NULL DEFAULT 'fixed',
    ADD COLUMN IF NOT EXISTS volume_ml INTEGER NULL;

CREATE UNIQUE INDEX IF NOT EXISTS menu_items_seed_key_key ON menu_items(seed_key);
CREATE UNIQUE INDEX IF NOT EXISTS menu_variants_seed_key_key ON menu_variants(seed_key);

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'menu_items_category_id_fkey') THEN
        ALTER TABLE menu_items ADD CONSTRAINT menu_items_category_id_fkey
            FOREIGN KEY (category_id) REFERENCES menu_categories(id) ON DELETE RESTRICT;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'menu_items_pricing_mode_check') THEN
        ALTER TABLE menu_items ADD CONSTRAINT menu_items_pricing_mode_check
            CHECK (pricing_mode IN ('fixed', 'per_50ml'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'menu_items_sort_order_check') THEN
        ALTER TABLE menu_items ADD CONSTRAINT menu_items_sort_order_check
            CHECK (sort_order >= 0);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'bill_items_pricing_mode_check') THEN
        ALTER TABLE bill_items ADD CONSTRAINT bill_items_pricing_mode_check
            CHECK (pricing_mode IN ('fixed', 'per_50ml'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'bill_items_volume_price_check') THEN
        ALTER TABLE bill_items ADD CONSTRAINT bill_items_volume_price_check CHECK (
            (pricing_mode = 'fixed' AND volume_ml IS NULL AND price_per_50ml IS NULL)
            OR (pricing_mode = 'per_50ml' AND volume_ml IS NOT NULL AND volume_ml > 0
                AND price_per_50ml IS NOT NULL AND price_per_50ml >= 0)
        );
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'order_items_pricing_mode_check') THEN
        ALTER TABLE order_items ADD CONSTRAINT order_items_pricing_mode_check
            CHECK (pricing_mode IN ('fixed', 'per_50ml'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'order_items_volume_check') THEN
        ALTER TABLE order_items ADD CONSTRAINT order_items_volume_check CHECK (
            (pricing_mode = 'fixed' AND volume_ml IS NULL)
            OR (pricing_mode = 'per_50ml' AND volume_ml IS NOT NULL AND volume_ml > 0)
        );
    END IF;
END $$;

-- Stable category slugs make this catalog seed safely repeatable.
INSERT INTO menu_categories (slug, name, parent_id, sort_order) VALUES
    ('uzkodas-un-plates', 'UZKODAS UN PLATES', NULL, 10),
    ('zupas', 'ZUPAS', NULL, 20),
    ('pastas-un-risoto', 'PASTAS UN RISOTO', NULL, 30),
    ('piedevas', 'PIEDEVAS', NULL, 40),
    ('burgeri', 'BURGERI', NULL, 50),
    ('bernu-edienkarte', 'BĒRNU ĒDIENKARTE', NULL, 60),
    ('pamatedieni', 'PAMATĒDIENI', NULL, 70),
    ('deserti', 'DESERTI', NULL, 80),
    ('drinks-alcohol', 'DRINKS MENU (ALKOHOLISKIE DZĒRIENI)', NULL, 100),
    ('drinks-hot-refresh', 'DRINKS MENU (KARSTIE UN ATSPRIDZINOŠIE DZĒRIENI)', NULL, 110),
    ('vinu-karte', 'VĪNU KARTE (150 ML / 750 ML)', NULL, 120),
    ('cocktails-menu', 'COCKTAILS MENU', NULL, 130),
    ('metrs-menu', 'METRS MENU (ŠOTI)', NULL, 140)
ON CONFLICT (slug) DO NOTHING;

INSERT INTO menu_categories (slug, name, parent_id, sort_order)
SELECT c.slug, c.name, p.id, c.sort_order
FROM (VALUES
    ('alc-whiskey', 'WHISKEY', 'drinks-alcohol', 10),
    ('alc-liqueur', 'LIQUEUR', 'drinks-alcohol', 20),
    ('alc-balsam', 'BALSAM', 'drinks-alcohol', 30),
    ('alc-gin', 'GIN', 'drinks-alcohol', 40),
    ('alc-vermouth', 'VERMOUTH', 'drinks-alcohol', 50),
    ('alc-cognac', 'COGNAC', 'drinks-alcohol', 60),
    ('alc-rum', 'RUM', 'drinks-alcohol', 70),
    ('alc-tequila', 'TEQUILA', 'drinks-alcohol', 80),
    ('alc-vodka', 'VODKA', 'drinks-alcohol', 90),
    ('alc-bourbon', 'BOURBON', 'drinks-alcohol', 100),
    ('alc-beer', 'BEER', 'drinks-alcohol', 110),
    ('alc-cider', 'CIDER', 'drinks-alcohol', 120),
    ('alc-moonshine', 'KAZANOVA MOONSHINE', 'drinks-alcohol', 130),
    ('hot-coffee', 'KAFIJA', 'drinks-hot-refresh', 10),
    ('hot-tea', 'TĒJA', 'drinks-hot-refresh', 20),
    ('cold-refreshments', 'ATSPRIDZINOŠIE DZĒRIENI', 'drinks-hot-refresh', 30),
    ('wine-sparkling', 'DZIRKSTOŠAIS VĪNS', 'vinu-karte', 10),
    ('wine-white', 'BALTVĪNS', 'vinu-karte', 20),
    ('wine-red', 'SARKANVĪNS', 'vinu-karte', 30),
    ('cocktail-alcoholic', 'ALKOHOLISKIE KOKTEIĻI', 'cocktails-menu', 10),
    ('cocktail-nonalcoholic', 'NON ALCOHOLIC', 'cocktails-menu', 20)
) AS c(slug, name, parent_slug, sort_order)
JOIN menu_categories p ON p.slug = c.parent_slug
ON CONFLICT (slug) DO NOTHING;

-- All catalog rows are inserted by stable seed_key; existing rows are never overwritten.
INSERT INTO menu_items (seed_key, name, price, item_type, category_id, pricing_mode, sort_order)
SELECT x.seed_key, x.name, x.price, x.item_type, c.id, x.pricing_mode, x.sort_order
FROM (VALUES
    ('food-wine-plate', 'VĪNA PLATE', 15.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 1),
    ('food-beer-plate', 'ALUS PLATE', 12.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 2),
    ('food-meat-pickles-plate', 'GAĻAS UN MARINĒTO UZKODU PLATE', 14.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 3),
    ('food-herring', 'SIĻĶE', 10.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 4),
    ('food-beet-carpaccio', 'BIEŠU KARPAČO', 7.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 5),
    ('food-beef-tartare', 'LIELLOPA TARTARS', 10.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 6),
    ('food-salmon-tartare', 'LAŠA TARTARS', 9.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 7),
    ('food-caesar', 'CĒZARA SALĀTI', 7.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 8),
    ('food-hot-seafood-salad', 'KARSTIE JŪRAS VELŠU SALĀTI', 10.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 9),
    ('food-caprese', 'KAPREZE SALĀTI', 7.00, 'kitchen', 'uzkodas-un-plates', 'fixed', 10),
    ('soup-borscht', 'BORŠČS', 6.00, 'kitchen', 'zupas', 'fixed', 1),
    ('soup-solyanka', 'MĀJAS SOĻANKA', 6.00, 'kitchen', 'zupas', 'fixed', 2),
    ('soup-tom-yam', 'TOM-YAM JŪRAS VELŠU ZUPA', 8.00, 'kitchen', 'zupas', 'fixed', 3),
    ('soup-cold-belarusian', 'AUKSTĀ "BALTKRIEVU" ZUPA', 6.00, 'kitchen', 'zupas', 'fixed', 4),
    ('soup-okroshka', 'OKROŠKA', 6.00, 'kitchen', 'zupas', 'fixed', 5),
    ('soup-cream', 'KRĒMZUPA', 6.00, 'kitchen', 'zupas', 'fixed', 6),
    ('pasta-gamberetti', 'GAMBERETTI PASTA', 12.00, 'kitchen', 'pastas-un-risoto', 'fixed', 1),
    ('pasta-con-pollo', 'CON POLLO PASTA', 10.00, 'kitchen', 'pastas-un-risoto', 'fixed', 2),
    ('pasta-de-mare', 'DE MARE PASTA', 14.00, 'kitchen', 'pastas-un-risoto', 'fixed', 3),
    ('pasta-carbonara', 'CARBONARA PASTA', 11.00, 'kitchen', 'pastas-un-risoto', 'fixed', 4),
    ('pasta-amatriano', 'AMATRIANO PASTA', 11.00, 'kitchen', 'pastas-un-risoto', 'fixed', 5),
    ('pasta-salciccia', 'SALCICCIA PASTA', 10.00, 'kitchen', 'pastas-un-risoto', 'fixed', 6),
    ('risotto-seafood', 'RISOTTO AR JŪRAS VELTĒM', 14.00, 'kitchen', 'pastas-un-risoto', 'fixed', 7),
    ('pelmeni-opera', 'Pelmeņi OPERA', 7.00, 'kitchen', 'pastas-un-risoto', 'fixed', 8),
    ('side-rice', 'Rīsi', 2.00, 'kitchen', 'piedevas', 'fixed', 1),
    ('side-grilled-vegetables', 'Grilēti dārzeņi', 3.50, 'kitchen', 'piedevas', 'fixed', 2),
    ('side-fries', 'Frī kartupeļi', 3.00, 'kitchen', 'piedevas', 'fixed', 3),
    ('side-sweet-potato-fries', 'Saldie frī kartupeļi', 3.50, 'kitchen', 'piedevas', 'fixed', 4),
    ('side-fried-potatoes', 'Cepti kartupeļi', 2.50, 'kitchen', 'piedevas', 'fixed', 5),
    ('side-fresh-salad', 'Svaigi salāti', 1.50, 'kitchen', 'piedevas', 'fixed', 6),
    ('side-garnish-change', 'Garnējuma maiņa', 0.50, 'kitchen', 'piedevas', 'fixed', 7),
    ('burger-beef', 'LIELLOPA BURGERS', 11.00, 'kitchen', 'burgeri', 'fixed', 1),
    ('burger-chicken-bacon', 'VISTAS BURGERS AR BEKONU', 10.00, 'kitchen', 'burgeri', 'fixed', 2),
    ('kids-chip-dale', 'ČIPA UN DEILA KARTUPEĻU PANKŪKAS', 3.00, 'kitchen', 'bernu-edienkarte', 'fixed', 1),
    ('kids-minions-pasta', 'MINJONU PASTA', 3.50, 'kitchen', 'bernu-edienkarte', 'fixed', 2),
    ('kids-sponge-bob', 'SŪKLĪŠA BOBA KRAUKŠĶĪŠI', 4.50, 'kitchen', 'bernu-edienkarte', 'fixed', 3),
    ('kids-luntik-soup', 'LUNTIKA ZUPIŅA', 3.00, 'kitchen', 'bernu-edienkarte', 'fixed', 4),
    ('kids-berry-cloud', 'OGU MĀKONĪTIS', 3.00, 'kitchen', 'bernu-edienkarte', 'fixed', 5),
    ('main-lamb-ribs', 'JĒRA RIBIŅAS', 22.00, 'kitchen', 'pamatedieni', 'fixed', 1),
    ('main-grilled-salmon', 'GRILĒTS LASIS', 15.00, 'kitchen', 'pamatedieni', 'fixed', 2),
    ('main-duck-breast', 'PĪLES KRŪTIŅA AR ĶIRŠU PILDĪJUMU', 18.00, 'kitchen', 'pamatedieni', 'fixed', 3),
    ('main-beef-steak', 'LIELLOPA STEIKS', 25.00, 'kitchen', 'pamatedieni', 'fixed', 4),
    ('main-chicken-shashlik', 'VISTAS ŠAŠLIKS', 13.00, 'kitchen', 'pamatedieni', 'fixed', 5),
    ('main-pork-shashlik', 'CŪKGAĻAS ŠAŠLIKS', 15.00, 'kitchen', 'pamatedieni', 'fixed', 6),
    ('main-beef-cheeks', 'LIELLOPA VAIGI SARKANVĪNĀ', 18.00, 'kitchen', 'pamatedieni', 'fixed', 7),
    ('main-potato-pancakes', 'KARTUPEĻU PANKŪKAS', 7.00, 'kitchen', 'pamatedieni', 'fixed', 8),
    ('main-belgian-waffles-bacon', 'BEĻĢU VAFELES AR BEKONU', 7.00, 'kitchen', 'pamatedieni', 'fixed', 9),
    ('dessert-apple-strudel', 'Ābolu štūdelis (īpašā versija)', 6.00, 'kitchen', 'deserti', 'fixed', 1),
    ('dessert-tangerine-cheesecake', 'Mandarīnu siera kūka', 6.00, 'kitchen', 'deserti', 'fixed', 2),
    ('dessert-creme-brulee', 'Krēms brulē', 6.00, 'kitchen', 'deserti', 'fixed', 3),
    ('dessert-icecream', 'Saldējums ar ogām un šokolādes mērci', 5.00, 'kitchen', 'deserti', 'fixed', 4),
    ('dessert-honey-parfait', 'Medus parfē ar ķirbju sēklām', 6.00, 'kitchen', 'deserti', 'fixed', 5),
    ('dessert-strawberry-panna-cotta', 'Zemeņu panna cotta', 6.00, 'kitchen', 'deserti', 'fixed', 6),
    ('dessert-peach-melba', 'Persiks "Melba"', 6.00, 'kitchen', 'deserti', 'fixed', 7),
    ('dessert-belgian-waffles', 'Beļģu vafeles', 6.00, 'kitchen', 'deserti', 'fixed', 8),
    ('dessert-chocolate-fondant', 'Šokolādes fondants', 7.00, 'kitchen', 'deserti', 'fixed', 9),

    ('alc-jameson', 'JAMESON', 3.50, 'bar', 'alc-whiskey', 'per_50ml', 1),
    ('alc-jack-daniels', 'JACK DANIELS', 3.50, 'bar', 'alc-whiskey', 'per_50ml', 2),
    ('alc-bushmills', 'BUSHMILLS', 4.50, 'bar', 'alc-whiskey', 'per_50ml', 3),
    ('alc-red-label', 'RED LABEL', 4.00, 'bar', 'alc-whiskey', 'per_50ml', 4),
    ('alc-black-label', 'BLACK LABEL', 4.50, 'bar', 'alc-whiskey', 'per_50ml', 5),
    ('alc-jagermeister', 'JAGERMEISTER', 3.00, 'bar', 'alc-liqueur', 'per_50ml', 1),
    ('alc-baileys', 'BAILEYS', 3.00, 'bar', 'alc-liqueur', 'per_50ml', 2),
    ('alc-balsam-classic', 'CLASSIC', 3.00, 'bar', 'alc-balsam', 'per_50ml', 1),
    ('alc-balsam-black-currant', 'BLACK CURRANT', 3.00, 'bar', 'alc-balsam', 'per_50ml', 2),
    ('alc-gordons-dry', 'GORDON''S DRY', 4.50, 'bar', 'alc-gin', 'per_50ml', 1),
    ('alc-gin-pink', 'PINK', 4.00, 'bar', 'alc-gin', 'per_50ml', 2),
    ('alc-gin-lemon', 'LEMON', 4.00, 'bar', 'alc-gin', 'per_50ml', 3),
    ('alc-martini-bianko', 'MARTINI BIANKO', 3.00, 'bar', 'alc-vermouth', 'per_50ml', 1),
    ('alc-fierro', 'FIERRO', 3.00, 'bar', 'alc-vermouth', 'per_50ml', 2),
    ('alc-extra-dry', 'EXTRA DRY', 3.00, 'bar', 'alc-vermouth', 'per_50ml', 3),
    ('alc-hennessy-vs', 'HENNESSY VS', 5.00, 'bar', 'alc-cognac', 'per_50ml', 1),
    ('alc-hennessy-vsop', 'HENNESSY VSOP', 7.00, 'bar', 'alc-cognac', 'per_50ml', 2),
    ('alc-hennessy-xo', 'HENNESSY XO', 20.00, 'bar', 'alc-cognac', 'per_50ml', 3),
    ('alc-bumbu', 'BUMBU', 6.00, 'bar', 'alc-rum', 'per_50ml', 1),
    ('alc-capitan-morgan', 'CAPITAN MORGAN', 3.50, 'bar', 'alc-rum', 'per_50ml', 2),
    ('alc-don-papa', 'DON PAPA', 7.00, 'bar', 'alc-rum', 'per_50ml', 3),
    ('alc-tequila-silver', 'SILVER', 3.00, 'bar', 'alc-tequila', 'per_50ml', 1),
    ('alc-tequila-gold', 'GOLD', 3.00, 'bar', 'alc-tequila', 'per_50ml', 2),
    ('alc-absolut-classic', 'ABSOLUT CLASSIC', 3.00, 'bar', 'alc-vodka', 'per_50ml', 1),
    ('alc-absolut-vanilla', 'ABSOLUT VANILLA', 3.00, 'bar', 'alc-vodka', 'per_50ml', 2),
    ('alc-finlandia', 'FINLANDIA', 2.50, 'bar', 'alc-vodka', 'per_50ml', 3),
    ('alc-four-roses', 'FOUR ROZES', 3.50, 'bar', 'alc-bourbon', 'per_50ml', 1),
    ('alc-corona-extra', 'CORONA EXTRA', 3.50, 'bar', 'alc-beer', 'fixed', 1),
    ('alc-corona-extra-ba', 'CORONA EXTRA B/A', 3.50, 'bar', 'alc-beer', 'fixed', 2),
    ('alc-leffe-blond', 'LEFFE BLOND', 5.00, 'bar', 'alc-beer', 'fixed', 3),
    ('alc-piebalga-blond', 'PIEBALGA BLOND', 5.00, 'bar', 'alc-beer', 'fixed', 4),
    ('alc-piebalga-dark', 'PIEBALGA DARK', 5.00, 'bar', 'alc-beer', 'fixed', 5),
    ('alc-pooka-lager', 'POOKA LAGER', 5.00, 'bar', 'alc-beer', 'fixed', 6),
    ('alc-cider-rhubarb', 'RHUBARB', 3.50, 'bar', 'alc-cider', 'fixed', 1),
    ('alc-cider-barberry', 'BARBERRY', 3.50, 'bar', 'alc-cider', 'fixed', 2),
    ('alc-moonshine-horseradish', 'HORSERADISH', 3.00, 'bar', 'alc-moonshine', 'per_50ml', 1),
    ('alc-moonshine-mens-restor', 'MEN''S RESTOR', 3.00, 'bar', 'alc-moonshine', 'per_50ml', 2),
    ('alc-moonshine-medus', 'MEDUS DESTILĀTS', 3.00, 'bar', 'alc-moonshine', 'per_50ml', 3),
    ('alc-moonshine-herbal', 'HERBAL BITTER JGAN', 3.00, 'bar', 'alc-moonshine', 'per_50ml', 4),
    ('alc-moonshine-blue-lake-gin', 'BLUE LAKE GIN', 3.00, 'bar', 'alc-moonshine', 'per_50ml', 5),

    ('coffee-espresso', 'ESPRESSO', 2.00, 'bar', 'hot-coffee', 'fixed', 1),
    ('coffee-black', 'MELNA', 2.00, 'bar', 'hot-coffee', 'fixed', 2),
    ('coffee-white', 'BALTA', 2.50, 'bar', 'hot-coffee', 'fixed', 3),
    ('coffee-latte', 'LATTE', 3.00, 'bar', 'hot-coffee', 'fixed', 4),
    ('coffee-capuccino', 'CAPUCCINO', 3.00, 'bar', 'hot-coffee', 'fixed', 5),
    ('coffee-flat-white', 'FLAT WHITE', 4.00, 'bar', 'hot-coffee', 'fixed', 6),
    ('coffee-americano', 'AMERICANO', 3.00, 'bar', 'hot-coffee', 'fixed', 7),
    ('coffee-decaf', 'BEZKOFEĪNA', 2.50, 'bar', 'hot-coffee', 'fixed', 8),
    ('coffee-hot-chocolate', 'KARSTĀ ŠOKOLĀDE', 3.50, 'bar', 'hot-coffee', 'fixed', 9),
    ('tea-teapot', 'TĒJA TĒJKANNA', 4.00, 'bar', 'hot-tea', 'fixed', 1),
    ('tea-black', 'MELNA TĒJA', 2.50, 'bar', 'hot-tea', 'fixed', 2),
    ('tea-green', 'ZAĻA TĒJA', 2.50, 'bar', 'hot-tea', 'fixed', 3),
    ('tea-fruit', 'AUGĻU TĒJA', 2.50, 'bar', 'hot-tea', 'fixed', 4),
    ('refresh-water', 'ŪDENS', 2.00, 'bar', 'cold-refreshments', 'fixed', 1),
    ('refresh-cola-herbs', 'COLA&HERBS', 2.00, 'bar', 'cold-refreshments', 'fixed', 2),
    ('refresh-pure-lemon', 'PURE LEMON', 2.00, 'bar', 'cold-refreshments', 'fixed', 3),
    ('refresh-coca-cola', 'COCA-COLA', 2.00, 'bar', 'cold-refreshments', 'fixed', 4),
    ('refresh-fanta', 'FANTA', 2.00, 'bar', 'cold-refreshments', 'fixed', 5),
    ('refresh-sprite', 'SPRITE', 2.00, 'bar', 'cold-refreshments', 'fixed', 6),
    ('refresh-kvass-lido', 'KVASS LIDO', 3.00, 'bar', 'cold-refreshments', 'fixed', 7),
    ('refresh-tonic-classic', 'TONIC CLASSIC', 2.50, 'bar', 'cold-refreshments', 'fixed', 8),
    ('refresh-tonic-rose', 'TONIC ROSE', 2.50, 'bar', 'cold-refreshments', 'fixed', 9),
    ('refresh-energy-dynamyt', 'ENERĢIJAS DZĒRIENS DYNAMYT', 2.50, 'bar', 'cold-refreshments', 'fixed', 10),
    ('refresh-garden-lemonade', 'DĀRZA LIMONĀDE', 3.00, 'bar', 'cold-refreshments', 'fixed', 11),
    ('refresh-fever-tree', 'FEVER-TREE', 3.00, 'bar', 'cold-refreshments', 'fixed', 12),
    ('refresh-juices', 'SULAS', 2.00, 'bar', 'cold-refreshments', 'fixed', 13),
    ('refresh-milkshake', 'PIENA KOKTEILIS', 5.00, 'bar', 'cold-refreshments', 'fixed', 14),

    ('wine-diamant-brut-cremant-blanc', 'DIAMANT LOIRE BRUT CREMANT BLANC (Francija)', 6.50, 'bar', 'wine-sparkling', 'fixed', 1),
    ('wine-diamant-brut-cremant-rose', 'DIAMANT LOIRE BRUT CREMANT ROSE (Francija)', 6.50, 'bar', 'wine-sparkling', 'fixed', 2),
    ('wine-caduto-prosecco', 'CADUTO PROSECCO EXTRA DRY (Itālija)', 5.00, 'bar', 'wine-sparkling', 'fixed', 3),
    ('wine-gancia-asti', 'GANCIA ASTI (Itālija)', 6.00, 'bar', 'wine-sparkling', 'fixed', 4),
    ('wine-ambroisie-rose-danjou', 'AMBROISIE ROSE D''ANJOU (Francija)', 6.00, 'bar', 'wine-white', 'fixed', 1),
    ('wine-aragosta-vermentini', 'ARAGOSTA VERMENTINI DI SARDEGNA (Itālija)', 6.50, 'bar', 'wine-white', 'fixed', 2),
    ('wine-terre-del-noce-pinot-grigio', 'TERRE DEL NOCE PINOT GRIGIO (Itālija)', 6.00, 'bar', 'wine-white', 'fixed', 3),
    ('wine-whistling-track-sauvignon-blanc', 'WHISTLING TRACK SAUVIGNON BLANC (Jaunzēlande)', 6.50, 'bar', 'wine-white', 'fixed', 4),
    ('wine-peter-mertes-gold-edition', 'PETER MERTES GOLD EDITION (Vācija)', 6.00, 'bar', 'wine-white', 'fixed', 5),
    ('wine-la-belle-angele-pinot-noir', 'LA BELLE ANGELE PINOT NOIR (Francija)', 6.00, 'bar', 'wine-red', 'fixed', 1),
    ('wine-contessa-carola-primitivo', 'CONTESSA CAROLA PRIMITIVO DI (Itālija)', 6.50, 'bar', 'wine-red', 'fixed', 2),
    ('wine-santa-julia-reserva-malbec', 'SANTA JULIA RESERVA MALBEC (Argentīna)', 6.50, 'bar', 'wine-red', 'fixed', 3),
    ('wine-tbiliso-alazani-valley-red', 'TBILISO ALAZANI VALLEY RED (Gruzija)', 6.00, 'bar', 'wine-red', 'fixed', 4),

    -- Keep cocktail and shot prices fixed pending confirmation of their serving-volume policy.
    ('cocktail-mojito', 'MOJITO', 9.00, 'bar', 'cocktail-alcoholic', 'fixed', 1),
    ('cocktail-pina-colada', 'PINA COLADA', 9.00, 'bar', 'cocktail-alcoholic', 'fixed', 2),
    ('cocktail-long-island', 'LONG ISLAND', 9.00, 'bar', 'cocktail-alcoholic', 'fixed', 3),
    ('cocktail-tequila-sunrise', 'TEQUILA SUNRISE', 8.00, 'bar', 'cocktail-alcoholic', 'fixed', 4),
    ('cocktail-negroni', 'NEGRONI', 7.00, 'bar', 'cocktail-alcoholic', 'fixed', 5),
    ('cocktail-aperol-spritz', 'APEROL SPRITZ', 7.00, 'bar', 'cocktail-alcoholic', 'fixed', 6),
    ('cocktail-pornstar-martini', 'PORNSTAR MARTINI', 10.00, 'bar', 'cocktail-alcoholic', 'fixed', 7),
    ('cocktail-opera-special', 'OPERA SPECIAL', 10.00, 'bar', 'cocktail-alcoholic', 'fixed', 8),
    ('cocktail-raspberry-cloud', 'RASPBERRY CLOUD', 7.00, 'bar', 'cocktail-alcoholic', 'fixed', 9),
    ('cocktail-margarita', 'MARGARITA', 7.00, 'bar', 'cocktail-alcoholic', 'fixed', 10),
    ('cocktail-bloody-mary', 'BLOODY MARY', 8.00, 'bar', 'cocktail-alcoholic', 'fixed', 11),
    ('cocktail-water-de-valencia', 'WATER DE VALENCIA', 10.00, 'bar', 'cocktail-alcoholic', 'fixed', 12),
    ('cocktail-coffee-jazz', 'COFFEE JAZZ', 8.00, 'bar', 'cocktail-alcoholic', 'fixed', 13),
    ('cocktail-cosmopolitan', 'COSMOPOLITAN', 8.00, 'bar', 'cocktail-alcoholic', 'fixed', 14),
    ('cocktail-mojito-nonalcoholic', 'MOJITO', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed', 1),
    ('cocktail-mojito-strawberry-nonalcoholic', 'MOJITO STRAWBERRY', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed', 2),
    ('cocktail-mojito-passion-nonalcoholic', 'MOJITO PASSION', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed', 3),
    ('cocktail-aperol-nonalcoholic', 'APEROL', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed', 4),
    ('cocktail-pina-colada-nonalcoholic', 'PINA COLADA', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed', 5),
    ('cocktail-she-is-fresh', 'SHE IS FRESH', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed', 6),
    ('cocktail-gin-tonik', 'GIN TONIK', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed', 7),
    ('shot-tequila-silver', 'TEQUILA SILVER', 3.00, 'bar', 'metrs-menu', 'fixed', 1),
    ('shot-tequila-gold', 'TEQUILA GOLD', 3.00, 'bar', 'metrs-menu', 'fixed', 2),
    ('shot-jagermeister', 'JAGERMEISTER', 3.00, 'bar', 'metrs-menu', 'fixed', 3),
    ('shot-apple-pie', 'APPLE PIE', 2.50, 'bar', 'metrs-menu', 'fixed', 4),
    ('shot-hiroshima', 'HIROSIMA', 4.00, 'bar', 'metrs-menu', 'fixed', 5),
    ('shot-tequila-sunrise', 'TEQUILA SUNRISE', 2.50, 'bar', 'metrs-menu', 'fixed', 6),
    ('shot-silver-bullet', 'SILVER BULLET', 3.00, 'bar', 'metrs-menu', 'fixed', 7),
    ('shot-cloud-shot', 'CLOUD SHOT', 3.00, 'bar', 'metrs-menu', 'fixed', 8),
    ('shot-b-52', 'B-52', 4.00, 'bar', 'metrs-menu', 'fixed', 9)
) AS x(seed_key, name, price, item_type, category_slug, pricing_mode, sort_order)
JOIN menu_categories c ON c.slug = x.category_slug
ON CONFLICT (seed_key) DO NOTHING;

INSERT INTO menu_variants (seed_key, menu_item_id, name, price_override)
SELECT v.seed_key, i.id, v.name, v.price_override
FROM (VALUES
    ('var-caesar-chicken', 'food-caesar', 'Ar vistu', 7.00),
    ('var-caesar-bacon', 'food-caesar', 'Ar bekonu', 8.00),
    ('var-caesar-shrimp', 'food-caesar', 'Ar garnelēm', 9.00),
    ('var-potato-pancakes-herbs', 'main-potato-pancakes', 'Ar zaļumiem', 7.00),
    ('var-potato-pancakes-bacon', 'main-potato-pancakes', 'Ar bekonu', 8.00),
    ('var-potato-pancakes-salmon', 'main-potato-pancakes', 'Ar lasi', 9.00),
    ('var-belgian-waffles-nutella-banana', 'dessert-belgian-waffles', 'Ar Nutellu un banāniem', NULL),
    ('var-belgian-waffles-icecream-berries', 'dessert-belgian-waffles', 'Ar saldējumu un ogām', NULL),
    ('var-black-tea-asam', 'tea-black', 'ASAM', NULL),
    ('var-black-tea-italian-passion', 'tea-black', 'ITĀĻU KAISLE', NULL),
    ('var-green-tea-sencha', 'tea-green', 'SENCHA', NULL),
    ('var-green-tea-strawberry-champagne', 'tea-green', 'ZEMENES AR ŠAMPANIETI', NULL),
    ('var-green-tea-mango-mambo', 'tea-green', 'MANGO MAMBO', NULL),
    ('var-green-tea-siltums', 'tea-green', 'SILTUMS', NULL),
    ('var-green-tea-chamomile', 'tea-green', 'KUMELĪŠU', NULL),
    ('var-fruit-tea-romantika', 'tea-fruit', 'ROMANTIKA', NULL),
    ('var-water-carafe-1l', 'refresh-water', 'KARAFE 1L', 4.00),
    ('var-water-still-sparkling', 'refresh-water', 'NEGĀZĒTS/GĀZĒTS', 2.00),
    ('var-garden-lemonade-quince-rhubarb', 'refresh-garden-lemonade', 'CIDONIJU-RABARBERU', NULL),
    ('var-garden-lemonade-strawberry-mint', 'refresh-garden-lemonade', 'ZEMEŅU-PIPARMĒTRU', NULL),
    ('var-fever-tree-ginger-ale', 'refresh-fever-tree', 'GINGER ALE', NULL),
    ('var-fever-tree-pineapple-soda', 'refresh-fever-tree', 'PINEAPPLE SODA', NULL),
    ('var-fever-tree-mandarin-bergamot', 'refresh-fever-tree', 'MANDARIN&BERGAMOT', NULL),
    ('var-juice-orange', 'refresh-juices', 'APELSĪNU', NULL),
    ('var-juice-apple', 'refresh-juices', 'ĀBOLU', NULL),
    ('var-juice-multifruit', 'refresh-juices', 'MULTIAUGĻU', NULL),
    ('var-juice-grape', 'refresh-juices', 'VĪNOGU', NULL),
    ('var-juice-pineapple', 'refresh-juices', 'ANANĀSU', NULL),
    ('var-juice-cranberry', 'refresh-juices', 'DZĒRVEŅU', NULL),
    ('var-juice-tomato', 'refresh-juices', 'TOMĀTU', NULL),
    ('var-wine-diamant-blanc-150', 'wine-diamant-brut-cremant-blanc', '150 ml', NULL),
    ('var-wine-diamant-blanc-750', 'wine-diamant-brut-cremant-blanc', '750 ml', 30.00),
    ('var-wine-diamant-rose-150', 'wine-diamant-brut-cremant-rose', '150 ml', NULL),
    ('var-wine-diamant-rose-750', 'wine-diamant-brut-cremant-rose', '750 ml', 30.00),
    ('var-wine-caduto-150', 'wine-caduto-prosecco', '150 ml', NULL),
    ('var-wine-caduto-750', 'wine-caduto-prosecco', '750 ml', 20.00),
    ('var-wine-gancia-150', 'wine-gancia-asti', '150 ml', NULL),
    ('var-wine-gancia-750', 'wine-gancia-asti', '750 ml', 25.00),
    ('var-wine-ambroisie-150', 'wine-ambroisie-rose-danjou', '150 ml', NULL),
    ('var-wine-ambroisie-750', 'wine-ambroisie-rose-danjou', '750 ml', 25.00),
    ('var-wine-aragosta-150', 'wine-aragosta-vermentini', '150 ml', NULL),
    ('var-wine-aragosta-750', 'wine-aragosta-vermentini', '750 ml', 30.00),
    ('var-wine-terre-150', 'wine-terre-del-noce-pinot-grigio', '150 ml', NULL),
    ('var-wine-terre-750', 'wine-terre-del-noce-pinot-grigio', '750 ml', 25.00),
    ('var-wine-whistling-150', 'wine-whistling-track-sauvignon-blanc', '150 ml', NULL),
    ('var-wine-whistling-750', 'wine-whistling-track-sauvignon-blanc', '750 ml', 30.00),
    ('var-wine-peter-150', 'wine-peter-mertes-gold-edition', '150 ml', NULL),
    ('var-wine-peter-750', 'wine-peter-mertes-gold-edition', '750 ml', 25.00),
    ('var-wine-belle-150', 'wine-la-belle-angele-pinot-noir', '150 ml', NULL),
    ('var-wine-belle-750', 'wine-la-belle-angele-pinot-noir', '750 ml', 25.00),
    ('var-wine-contessa-150', 'wine-contessa-carola-primitivo', '150 ml', NULL),
    ('var-wine-contessa-750', 'wine-contessa-carola-primitivo', '750 ml', 30.00),
    ('var-wine-santa-julia-150', 'wine-santa-julia-reserva-malbec', '150 ml', NULL),
    ('var-wine-santa-julia-750', 'wine-santa-julia-reserva-malbec', '750 ml', 30.00),
    ('var-wine-tbiliso-150', 'wine-tbiliso-alazani-valley-red', '150 ml', NULL),
    ('var-wine-tbiliso-750', 'wine-tbiliso-alazani-valley-red', '750 ml', 25.00),
    ('var-mojito-strawberry', 'cocktail-mojito', 'STRAWBERRY', NULL),
    ('var-mojito-passion', 'cocktail-mojito', 'PASSION', NULL),
    ('var-beer-corona-extra-05l', 'alc-corona-extra', '0.5 L', 5.00),
    ('var-beer-corona-extra-03l', 'alc-corona-extra', '0.3 L', 3.50),
    ('var-beer-corona-extra-ba-05l', 'alc-corona-extra-ba', '0.5 L', 5.00),
    ('var-beer-corona-extra-ba-03l', 'alc-corona-extra-ba', '0.3 L', 3.50),
    ('var-beer-leffe-blond-05l', 'alc-leffe-blond', '0.5 L', 5.00),
    ('var-beer-leffe-blond-03l', 'alc-leffe-blond', '0.3 L', 3.50),
    ('var-beer-piebalga-blond-05l', 'alc-piebalga-blond', '0.5 L', 5.00),
    ('var-beer-piebalga-blond-03l', 'alc-piebalga-blond', '0.3 L', 3.50),
    ('var-beer-piebalga-dark-05l', 'alc-piebalga-dark', '0.5 L', 5.00),
    ('var-beer-piebalga-dark-03l', 'alc-piebalga-dark', '0.3 L', 3.50),
    ('var-beer-pooka-lager-05l', 'alc-pooka-lager', '0.5 L', 5.00),
    ('var-beer-pooka-lager-03l', 'alc-pooka-lager', '0.3 L', 3.50),
    ('var-cider-rhubarb-05l', 'alc-cider-rhubarb', '0.5 L', 5.00),
    ('var-cider-rhubarb-03l', 'alc-cider-rhubarb', '0.3 L', 3.50),
    ('var-cider-barberry-05l', 'alc-cider-barberry', '0.5 L', 5.00),
    ('var-cider-barberry-03l', 'alc-cider-barberry', '0.3 L', 3.50)
) AS v(seed_key, item_seed_key, name, price_override)
JOIN menu_items i ON i.seed_key = v.item_seed_key
ON CONFLICT (seed_key) DO NOTHING;

COMMIT;
