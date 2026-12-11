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
    ADD COLUMN IF NOT EXISTS seed_key VARCHAR(100) NULL;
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
INSERT INTO menu_items (seed_key, name, price, item_type, category_id, pricing_mode)
SELECT x.seed_key, x.name, x.price, x.item_type, c.id, x.pricing_mode
FROM (VALUES
    ('food-wine-plate', 'VĪNA PLATE', 15.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('food-beer-plate', 'ALUS PLATE', 12.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('food-meat-pickles-plate', 'GAĻAS UN MARINĒTO UZKODU PLATE', 14.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('food-herring', 'SIĻĶE', 10.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('food-beet-carpaccio', 'BIEŠU KARPAČO', 7.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('food-beef-tartare', 'LIELLOPA TARTARS', 10.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('food-salmon-tartare', 'LAŠA TARTARS', 9.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('food-caesar', 'CĒZARA SALĀTI', 7.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('food-hot-seafood-salad', 'KARSTIE JŪRAS VELŠU SALĀTI', 10.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('food-caprese', 'KAPREZE SALĀTI', 7.00, 'kitchen', 'uzkodas-un-plates', 'fixed'),
    ('soup-borscht', 'BORŠČS', 6.00, 'kitchen', 'zupas', 'fixed'),
    ('soup-solyanka', 'MĀJAS SOĻANKA', 6.00, 'kitchen', 'zupas', 'fixed'),
    ('soup-tom-yam', 'TOM-YAM JŪRAS VELŠU ZUPA', 8.00, 'kitchen', 'zupas', 'fixed'),
    ('soup-cold-belarusian', 'AUKSTĀ "BALTKRIEVU" ZUPA', 6.00, 'kitchen', 'zupas', 'fixed'),
    ('soup-okroshka', 'OKROŠKA', 6.00, 'kitchen', 'zupas', 'fixed'),
    ('soup-cream', 'KRĒMZUPA', 6.00, 'kitchen', 'zupas', 'fixed'),
    ('pasta-gamberetti', 'GAMBERETTI PASTA', 12.00, 'kitchen', 'pastas-un-risoto', 'fixed'),
    ('pasta-con-pollo', 'CON POLLO PASTA', 10.00, 'kitchen', 'pastas-un-risoto', 'fixed'),
    ('pasta-de-mare', 'DE MARE PASTA', 14.00, 'kitchen', 'pastas-un-risoto', 'fixed'),
    ('pasta-carbonara', 'CARBONARA PASTA', 11.00, 'kitchen', 'pastas-un-risoto', 'fixed'),
    ('pasta-amatriano', 'AMATRIANO PASTA', 11.00, 'kitchen', 'pastas-un-risoto', 'fixed'),
    ('pasta-salciccia', 'SALCICCIA PASTA', 10.00, 'kitchen', 'pastas-un-risoto', 'fixed'),
    ('risotto-seafood', 'RISOTTO AR JŪRAS VELTĒM', 14.00, 'kitchen', 'pastas-un-risoto', 'fixed'),
    ('pelmeni-opera', 'Pelmeņi OPERA', 7.00, 'kitchen', 'pastas-un-risoto', 'fixed'),
    ('side-rice', 'Rīsi', 2.00, 'kitchen', 'piedevas', 'fixed'),
    ('side-grilled-vegetables', 'Grilēti dārzeņi', 3.50, 'kitchen', 'piedevas', 'fixed'),
    ('side-fries', 'Frī kartupeļi', 3.00, 'kitchen', 'piedevas', 'fixed'),
    ('side-sweet-potato-fries', 'Saldie frī kartupeļi', 3.50, 'kitchen', 'piedevas', 'fixed'),
    ('side-fried-potatoes', 'Cepti kartupeļi', 2.50, 'kitchen', 'piedevas', 'fixed'),
    ('side-fresh-salad', 'Svaigi salāti', 1.50, 'kitchen', 'piedevas', 'fixed'),
    ('side-garnish-change', 'Garnējuma maiņa', 0.50, 'kitchen', 'piedevas', 'fixed'),
    ('burger-beef', 'LIELLOPA BURGERS', 11.00, 'kitchen', 'burgeri', 'fixed'),
    ('burger-chicken-bacon', 'VISTAS BURGERS AR BEKONU', 10.00, 'kitchen', 'burgeri', 'fixed'),
    ('kids-chip-dale', 'ČIPA UN DEILA KARTUPEĻU PANKŪKAS', 3.00, 'kitchen', 'bernu-edienkarte', 'fixed'),
    ('kids-minions-pasta', 'MINJONU PASTA', 3.50, 'kitchen', 'bernu-edienkarte', 'fixed'),
    ('kids-sponge-bob', 'SŪKLĪŠA BOBA KRAUKŠĶĪŠI', 4.50, 'kitchen', 'bernu-edienkarte', 'fixed'),
    ('kids-luntik-soup', 'LUNTIKA ZUPIŅA', 3.00, 'kitchen', 'bernu-edienkarte', 'fixed'),
    ('kids-berry-cloud', 'OGU MĀKONĪTIS', 3.00, 'kitchen', 'bernu-edienkarte', 'fixed'),
    ('main-lamb-ribs', 'JĒRA RIBIŅAS', 22.00, 'kitchen', 'pamatedieni', 'fixed'),
    ('main-grilled-salmon', 'GRILĒTS LASIS', 15.00, 'kitchen', 'pamatedieni', 'fixed'),
    ('main-duck-breast', 'PĪLES KRŪTIŅA AR ĶIRŠU PILDĪJUMU', 18.00, 'kitchen', 'pamatedieni', 'fixed'),
    ('main-beef-steak', 'LIELLOPA STEIKS', 25.00, 'kitchen', 'pamatedieni', 'fixed'),
    ('main-chicken-shashlik', 'VISTAS ŠAŠLIKS', 13.00, 'kitchen', 'pamatedieni', 'fixed'),
    ('main-pork-shashlik', 'CŪKGAĻAS ŠAŠLIKS', 15.00, 'kitchen', 'pamatedieni', 'fixed'),
    ('main-beef-cheeks', 'LIELLOPA VAIGI SARKANVĪNĀ', 18.00, 'kitchen', 'pamatedieni', 'fixed'),
    ('main-potato-pancakes', 'KARTUPEĻU PANKŪKAS', 7.00, 'kitchen', 'pamatedieni', 'fixed'),
    ('main-belgian-waffles-bacon', 'BEĻĢU VAFELES AR BEKONU', 7.00, 'kitchen', 'pamatedieni', 'fixed'),
    ('dessert-apple-strudel', 'Ābolu štūdelis (īpašā versija)', 6.00, 'kitchen', 'deserti', 'fixed'),
    ('dessert-tangerine-cheesecake', 'Mandarīnu siera kūka', 6.00, 'kitchen', 'deserti', 'fixed'),
    ('dessert-creme-brulee', 'Krēms brulē', 6.00, 'kitchen', 'deserti', 'fixed'),
    ('dessert-icecream', 'Saldējums ar ogām un šokolādes mērci', 5.00, 'kitchen', 'deserti', 'fixed'),
    ('dessert-honey-parfait', 'Medus parfē ar ķirbju sēklām', 6.00, 'kitchen', 'deserti', 'fixed'),
    ('dessert-strawberry-panna-cotta', 'Zemeņu panna cotta', 6.00, 'kitchen', 'deserti', 'fixed'),
    ('dessert-peach-melba', 'Persiks "Melba"', 6.00, 'kitchen', 'deserti', 'fixed'),
    ('dessert-belgian-waffles', 'Beļģu vafeles', 6.00, 'kitchen', 'deserti', 'fixed'),
    ('dessert-chocolate-fondant', 'Šokolādes fondants', 7.00, 'kitchen', 'deserti', 'fixed'),

    ('alc-jameson', 'JAMESON', 3.50, 'bar', 'alc-whiskey', 'per_50ml'),
    ('alc-jack-daniels', 'JACK DANIELS', 3.50, 'bar', 'alc-whiskey', 'per_50ml'),
    ('alc-bushmills', 'BUSHMILLS', 4.50, 'bar', 'alc-whiskey', 'per_50ml'),
    ('alc-red-label', 'RED LABEL', 4.00, 'bar', 'alc-whiskey', 'per_50ml'),
    ('alc-black-label', 'BLACK LABEL', 4.50, 'bar', 'alc-whiskey', 'per_50ml'),
    ('alc-jagermeister', 'JAGERMEISTER', 3.00, 'bar', 'alc-liqueur', 'per_50ml'),
    ('alc-baileys', 'BAILEYS', 3.00, 'bar', 'alc-liqueur', 'per_50ml'),
    ('alc-balsam-classic', 'CLASSIC', 3.00, 'bar', 'alc-balsam', 'per_50ml'),
    ('alc-balsam-black-currant', 'BLACK CURRANT', 3.00, 'bar', 'alc-balsam', 'per_50ml'),
    ('alc-gordons-dry', 'GORDON''S DRY', 4.50, 'bar', 'alc-gin', 'per_50ml'),
    ('alc-gin-pink', 'PINK', 4.00, 'bar', 'alc-gin', 'per_50ml'),
    ('alc-gin-lemon', 'LEMON', 4.00, 'bar', 'alc-gin', 'per_50ml'),
    ('alc-martini-bianko', 'MARTINI BIANKO', 3.00, 'bar', 'alc-vermouth', 'per_50ml'),
    ('alc-fierro', 'FIERRO', 3.00, 'bar', 'alc-vermouth', 'per_50ml'),
    ('alc-extra-dry', 'EXTRA DRY', 3.00, 'bar', 'alc-vermouth', 'per_50ml'),
    ('alc-hennessy-vs', 'HENNESSY VS', 5.00, 'bar', 'alc-cognac', 'per_50ml'),
    ('alc-hennessy-vsop', 'HENNESSY VSOP', 7.00, 'bar', 'alc-cognac', 'per_50ml'),
    ('alc-hennessy-xo', 'HENNESSY XO', 20.00, 'bar', 'alc-cognac', 'per_50ml'),
    ('alc-bumbu', 'BUMBU', 6.00, 'bar', 'alc-rum', 'per_50ml'),
    ('alc-capitan-morgan', 'CAPITAN MORGAN', 3.50, 'bar', 'alc-rum', 'per_50ml'),
    ('alc-don-papa', 'DON PAPA', 7.00, 'bar', 'alc-rum', 'per_50ml'),
    ('alc-tequila-silver', 'SILVER', 3.00, 'bar', 'alc-tequila', 'per_50ml'),
    ('alc-tequila-gold', 'GOLD', 3.00, 'bar', 'alc-tequila', 'per_50ml'),
    ('alc-absolut-classic', 'ABSOLUT CLASSIC', 3.00, 'bar', 'alc-vodka', 'per_50ml'),
    ('alc-absolut-vanilla', 'ABSOLUT VANILLA', 3.00, 'bar', 'alc-vodka', 'per_50ml'),
    ('alc-finlandia', 'FINLANDIA', 2.50, 'bar', 'alc-vodka', 'per_50ml'),
    ('alc-four-roses', 'FOUR ROZES', 3.50, 'bar', 'alc-bourbon', 'per_50ml'),
    ('alc-corona-extra', 'CORONA EXTRA', 3.50, 'bar', 'alc-beer', 'fixed'),
    ('alc-corona-extra-ba', 'CORONA EXTRA B/A', 3.50, 'bar', 'alc-beer', 'fixed'),
    ('alc-leffe-blond', 'LEFFE BLOND', 5.00, 'bar', 'alc-beer', 'fixed'),
    ('alc-piebalga-blond', 'PIEBALGA BLOND', 5.00, 'bar', 'alc-beer', 'fixed'),
    ('alc-piebalga-dark', 'PIEBALGA DARK', 5.00, 'bar', 'alc-beer', 'fixed'),
    ('alc-pooka-lager', 'POOKA LAGER', 5.00, 'bar', 'alc-beer', 'fixed'),
    ('alc-cider-rhubarb', 'RHUBARB', 3.50, 'bar', 'alc-cider', 'fixed'),
    ('alc-cider-barberry', 'BARBERRY', 3.50, 'bar', 'alc-cider', 'fixed'),
    ('alc-moonshine-horseradish', 'HORSERADISH', 3.00, 'bar', 'alc-moonshine', 'per_50ml'),
    ('alc-moonshine-mens-restor', 'MEN''S RESTOR', 3.00, 'bar', 'alc-moonshine', 'per_50ml'),
    ('alc-moonshine-medus', 'MEDUS DESTILĀTS', 3.00, 'bar', 'alc-moonshine', 'per_50ml'),
    ('alc-moonshine-herbal', 'HERBAL BITTER JGAN', 3.00, 'bar', 'alc-moonshine', 'per_50ml'),
    ('alc-moonshine-blue-lake-gin', 'BLUE LAKE GIN', 3.00, 'bar', 'alc-moonshine', 'per_50ml'),

    ('coffee-espresso', 'ESPRESSO', 2.00, 'bar', 'hot-coffee', 'fixed'),
    ('coffee-black', 'MELNA', 2.00, 'bar', 'hot-coffee', 'fixed'),
    ('coffee-white', 'BALTA', 2.50, 'bar', 'hot-coffee', 'fixed'),
    ('coffee-latte', 'LATTE', 3.00, 'bar', 'hot-coffee', 'fixed'),
    ('coffee-capuccino', 'CAPUCCINO', 3.00, 'bar', 'hot-coffee', 'fixed'),
    ('coffee-flat-white', 'FLAT WHITE', 4.00, 'bar', 'hot-coffee', 'fixed'),
    ('coffee-americano', 'AMERICANO', 3.00, 'bar', 'hot-coffee', 'fixed'),
    ('coffee-decaf', 'BEZKOFEĪNA', 2.50, 'bar', 'hot-coffee', 'fixed'),
    ('coffee-hot-chocolate', 'KARSTĀ ŠOKOLĀDE', 3.50, 'bar', 'hot-coffee', 'fixed'),
    ('tea-teapot', 'TĒJA TĒJKANNA', 4.00, 'bar', 'hot-tea', 'fixed'),
    ('tea-black', 'MELNA TĒJA', 2.50, 'bar', 'hot-tea', 'fixed'),
    ('tea-green', 'ZAĻA TĒJA', 2.50, 'bar', 'hot-tea', 'fixed'),
    ('tea-fruit', 'AUGĻU TĒJA', 2.50, 'bar', 'hot-tea', 'fixed'),
    ('refresh-water', 'ŪDENS', 2.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-cola-herbs', 'COLA&HERBS', 2.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-pure-lemon', 'PURE LEMON', 2.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-coca-cola', 'COCA-COLA', 2.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-fanta', 'FANTA', 2.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-sprite', 'SPRITE', 2.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-kvass-lido', 'KVASS LIDO', 3.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-tonic-classic', 'TONIC CLASSIC', 2.50, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-tonic-rose', 'TONIC ROSE', 2.50, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-energy-dynamyt', 'ENERĢIJAS DZĒRIENS DYNAMYT', 2.50, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-garden-lemonade', 'DĀRZA LIMONĀDE', 3.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-fever-tree', 'FEVER-TREE', 3.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-juices', 'SULAS', 2.00, 'bar', 'cold-refreshments', 'fixed'),
    ('refresh-milkshake', 'PIENA KOKTEILIS', 5.00, 'bar', 'cold-refreshments', 'fixed'),

    ('wine-diamant-brut-cremant-blanc', 'DIAMANT LOIRE BRUT CREMANT BLANC (Francija)', 6.50, 'bar', 'wine-sparkling', 'fixed'),
    ('wine-diamant-brut-cremant-rose', 'DIAMANT LOIRE BRUT CREMANT ROSE (Francija)', 6.50, 'bar', 'wine-sparkling', 'fixed'),
    ('wine-caduto-prosecco', 'CADUTO PROSECCO EXTRA DRY (Itālija)', 5.00, 'bar', 'wine-sparkling', 'fixed'),
    ('wine-gancia-asti', 'GANCIA ASTI (Itālija)', 6.00, 'bar', 'wine-sparkling', 'fixed'),
    ('wine-ambroisie-rose-danjou', 'AMBROISIE ROSE D''ANJOU (Francija)', 6.00, 'bar', 'wine-white', 'fixed'),
    ('wine-aragosta-vermentini', 'ARAGOSTA VERMENTINI DI SARDEGNA (Itālija)', 6.50, 'bar', 'wine-white', 'fixed'),
    ('wine-terre-del-noce-pinot-grigio', 'TERRE DEL NOCE PINOT GRIGIO (Itālija)', 6.00, 'bar', 'wine-white', 'fixed'),
    ('wine-whistling-track-sauvignon-blanc', 'WHISTLING TRACK SAUVIGNON BLANC (Jaunzēlande)', 6.50, 'bar', 'wine-white', 'fixed'),
    ('wine-peter-mertes-gold-edition', 'PETER MERTES GOLD EDITION (Vācija)', 6.00, 'bar', 'wine-white', 'fixed'),
    ('wine-la-belle-angele-pinot-noir', 'LA BELLE ANGELE PINOT NOIR (Francija)', 6.00, 'bar', 'wine-red', 'fixed'),
    ('wine-contessa-carola-primitivo', 'CONTESSA CAROLA PRIMITIVO DI (Itālija)', 6.50, 'bar', 'wine-red', 'fixed'),
    ('wine-santa-julia-reserva-malbec', 'SANTA JULIA RESERVA MALBEC (Argentīna)', 6.50, 'bar', 'wine-red', 'fixed'),
    ('wine-tbiliso-alazani-valley-red', 'TBILISO ALAZANI VALLEY RED (Gruzija)', 6.00, 'bar', 'wine-red', 'fixed'),

    -- Keep cocktail and shot prices fixed pending confirmation of their serving-volume policy.
    ('cocktail-mojito', 'MOJITO', 9.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-pina-colada', 'PINA COLADA', 9.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-long-island', 'LONG ISLAND', 9.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-tequila-sunrise', 'TEQUILA SUNRISE', 8.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-negroni', 'NEGRONI', 7.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-aperol-spritz', 'APEROL SPRITZ', 7.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-pornstar-martini', 'PORNSTAR MARTINI', 10.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-opera-special', 'OPERA SPECIAL', 10.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-raspberry-cloud', 'RASPBERRY CLOUD', 7.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-margarita', 'MARGARITA', 7.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-bloody-mary', 'BLOODY MARY', 8.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-water-de-valencia', 'WATER DE VALENCIA', 10.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-coffee-jazz', 'COFFEE JAZZ', 8.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-cosmopolitan', 'COSMOPOLITAN', 8.00, 'bar', 'cocktail-alcoholic', 'fixed'),
    ('cocktail-mojito-nonalcoholic', 'MOJITO', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed'),
    ('cocktail-mojito-strawberry-nonalcoholic', 'MOJITO STRAWBERRY', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed'),
    ('cocktail-mojito-passion-nonalcoholic', 'MOJITO PASSION', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed'),
    ('cocktail-aperol-nonalcoholic', 'APEROL', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed'),
    ('cocktail-pina-colada-nonalcoholic', 'PINA COLADA', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed'),
    ('cocktail-she-is-fresh', 'SHE IS FRESH', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed'),
    ('cocktail-gin-tonik', 'GIN TONIK', 6.00, 'bar', 'cocktail-nonalcoholic', 'fixed'),
    ('shot-tequila-silver', 'TEQUILA SILVER', 3.00, 'bar', 'metrs-menu', 'fixed'),
    ('shot-tequila-gold', 'TEQUILA GOLD', 3.00, 'bar', 'metrs-menu', 'fixed'),
    ('shot-jagermeister', 'JAGERMEISTER', 3.00, 'bar', 'metrs-menu', 'fixed'),
    ('shot-apple-pie', 'APPLE PIE', 2.50, 'bar', 'metrs-menu', 'fixed'),
    ('shot-hiroshima', 'HIROSIMA', 4.00, 'bar', 'metrs-menu', 'fixed'),
    ('shot-tequila-sunrise', 'TEQUILA SUNRISE', 2.50, 'bar', 'metrs-menu', 'fixed'),
    ('shot-silver-bullet', 'SILVER BULLET', 3.00, 'bar', 'metrs-menu', 'fixed'),
    ('shot-cloud-shot', 'CLOUD SHOT', 3.00, 'bar', 'metrs-menu', 'fixed'),
    ('shot-b-52', 'B-52', 4.00, 'bar', 'metrs-menu', 'fixed')
) AS x(seed_key, name, price, item_type, category_slug, pricing_mode)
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
