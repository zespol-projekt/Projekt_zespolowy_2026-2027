-- Podrodzaje (migracja 20261128000100): tłuszcz mleka bez laktozy, typ mąki, marki napojów; licznik podrodzajów z ofertami.
-- Dane są wycofywane.
BEGIN;
INSERT INTO auth.users(id, email, email_confirmed_at, is_anonymous) VALUES
  ('99300000-0000-4000-8000-000000000001', 'warianty@example.invalid', now(), false);
INSERT INTO public.stores(slug, name) VALUES ('biedronka', 'Biedronka'), ('lidl', 'Lidl') ON CONFLICT (slug) DO NOTHING;
-- produkty bazowe z reguł migracji (w pustej bazie testowej ich nie ma)
INSERT INTO public.base_products(category_id, subcategory_id, name)
SELECT s.category_id, s.id, v.n FROM public.catalog_subcategories s
CROSS JOIN (VALUES ('Napój gazowany typu Cola'), ('Mąka pszenna uniwersalna'), ('Mleko bez laktozy')) v(n)
WHERE s.slug = 'nabial-mleko' ON CONFLICT (name) DO NOTHING;

-- Przypisanie regułami: podrodzaj przed rodzajem nadrzędnym.
DO $$ DECLARE
  f text := 'SELECT t.name FROM public.product_types t WHERE t.id = public.product_type_match($1, (SELECT id FROM public.base_products WHERE name = $2), $3, $4)';
  x text;
BEGIN
  FOR x IN SELECT unnest(ARRAY[
    'NAPÓJ GAZ PEPSI 0,5 l|Napój gazowany typu Cola|ml|500|Pepsi',
    'Pepsi Zero|Napój gazowany typu Cola|ml|500|Pepsi Zero / Max',
    'Coca-Cola Napój gazowany 1 l|Napój gazowany typu Cola|ml|1000|Coca-Cola',
    'Coca-Cola zero cukru 500 ml|Napój gazowany typu Cola|ml|500|Coca-Cola Zero',
    'Napój Cola Freeway 2 l|Napój gazowany typu Cola|ml|2000|Cola',
    'MĄKA T550 LUKSUSOWA PLONY NATURY 1kg|Mąka pszenna uniwersalna|g|1000|Mąka pszenna luksusowa typ 550',
    'MĄKA PSZENNA 500T POZNAŃSKA 1KG|Mąka pszenna uniwersalna|g|1000|Mąka pszenna typ 480–500 (uniwersalna, poznańska, wrocławska)',
    'To ta! Mąka uniwersalna pszenna typ 650 1 kg|Mąka pszenna uniwersalna|g|1000|Mąka pszenna typ 650',
    'MĄKA CHLEBOWA T750 TOTA 1 kg|Mąka pszenna uniwersalna|g|1000|Mąka pszenna chlebowa typ 720–850',
    'MĄKA UNIWERSALNA LUBELLA 1 KG|Mąka pszenna uniwersalna|g|1000|Mąka pszenna typ 480–500 (uniwersalna, poznańska, wrocławska)',
    'Mąka Szymanowska różne rodzaje 1 kg|Mąka pszenna uniwersalna|g|1000|Mąka pszenna (uniwersalna / chlebowa)',
    'Łaciate Mleko UHT bez laktozy 3,2 % 1 l|Mleko bez laktozy|ml|1000|Mleko bez laktozy 3,2%',
    'MLEKO BEZ LAKT. 1,5%MLECZNA DOLINA 1 l|Mleko bez laktozy|ml|1000|Mleko bez laktozy 1,5–2%',
    'Mleko spożywcze świeże 2% bez laktozy Mlekpol 1l|Mleko bez laktozy|ml|1000|Mleko bez laktozy 1,5–2%']) LOOP
    DECLARE c text[] := string_to_array(x, '|'); wynik text;
    BEGIN
      EXECUTE f INTO wynik USING c[1], c[2], c[3], c[4]::numeric;
      IF wynik IS DISTINCT FROM c[5] THEN RAISE EXCEPTION 'Rodzaj „%”: % (oczekiwano %)', c[1], wynik, c[5]; END IF;
    END;
  END LOOP;
  -- podrodzaje mają rodzaj nadrzędny i jego jednostkę
  IF EXISTS (SELECT 1 FROM public.product_types c JOIN public.product_types p ON p.id = c.parent_id
             WHERE c.slug IN ('cola-pepsi', 'maka-pszenna-typ-550', 'mleko-bez-laktozy-3-2') AND (c.unit <> p.unit OR c.subcategory_id <> p.subcategory_id))
    OR (SELECT count(*) FROM public.product_types WHERE slug IN ('cola-pepsi', 'cola-zero-pepsi', 'maka-pszenna-typ-550', 'mleko-bez-laktozy-3-2')) <> 4 THEN
    RAISE EXCEPTION 'Podrodzaje z migracji'; END IF;
END $$;

-- Licznik podrodzajów: tylko z ofertami; ekran rodzaju z filtrem sieci liczy podrodzaje z ofertami w tej sieci.
INSERT INTO public.base_products(id, category_id, subcategory_id, name)
SELECT 99301, s.category_id, s.id, 'Warianty Test' FROM public.catalog_subcategories s WHERE s.slug = 'nabial-mleko';
INSERT INTO public.product_types(slug, name, subcategory_id, unit)
SELECT 'test-warianty', 'Warianty testowe', id, 'g' FROM public.catalog_subcategories WHERE slug = 'nabial-mleko';
INSERT INTO public.product_types(slug, name, subcategory_id, unit, parent_id)
SELECT v.slug, v.name, p.subcategory_id, 'g', p.id FROM public.product_types p
CROSS JOIN (VALUES ('test-warianty-a', 'Warianty testowe A'), ('test-warianty-b', 'Warianty testowe B'), ('test-warianty-c', 'Warianty testowe C')) v(slug, name)
WHERE p.slug = 'test-warianty';
INSERT INTO public.product_type_rules(product_type_id, priority, base_product_names, include_pattern)
SELECT t.id, v.p, ARRAY['Warianty Test'], v.wz FROM public.product_types t
JOIN (VALUES ('test-warianty-a', -4, 'wariant a'), ('test-warianty-b', -3, 'wariant b'), ('test-warianty-c', -2, 'wariant c'),
  ('test-warianty', -1, 'wariant')) v(slug, p, wz) ON v.slug = t.slug;
INSERT INTO public.products(id, product_key, base_product_id, canonical_name, quantity_value, quantity_unit, sale_mode)
VALUES (99311, 'warianty:1', 99301, 'Wariant A 100 g', 100, 'g', 'package'),
       (99312, 'warianty:2', 99301, 'Wariant B 100 g', 100, 'g', 'package'),
       (99313, 'warianty:3', 99301, 'Wariant C 100 g', 100, 'g', 'package');   -- C bez ofert
INSERT INTO public.store_offers(offer_key, store_id, product_id, store_product_name, regular_price, price_status, price_source, regular_price_observed_at)
SELECT 'warianty:o' || p.id || ':' || s.slug, s.id, p.id, p.canonical_name, 3.99, 'prawdziwa', 'tanszykoszyk', now()
FROM public.products p JOIN public.stores s ON (p.id = 99311 AND s.slug IN ('biedronka', 'lidl')) OR (p.id = 99312 AND s.slug = 'lidl');

SELECT set_config('request.jwt.claims', '{"sub":"99300000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
DO $$ DECLARE typ bigint := (SELECT id FROM public.product_types WHERE slug = 'test-warianty');
  biedronka integer := (SELECT id FROM public.stores WHERE slug = 'biedronka'); x jsonb;
BEGIN
  IF (public.catalog_type_item(typ)->>'subtype_count')::int <> 2 THEN
    RAISE EXCEPTION 'Licznik podrodzajów (bez ofert się nie liczą): %', public.catalog_type_item(typ)->'subtype_count'; END IF;
  x := public.catalog_type(typ, NULL, 30, 0);
  IF (x->'type'->>'subtype_count')::int <> jsonb_array_length(x->'subtypes') OR jsonb_array_length(x->'subtypes') <> 2 THEN
    RAISE EXCEPTION 'Ekran rodzaju: licznik % / lista %', x->'type'->'subtype_count', jsonb_array_length(x->'subtypes'); END IF;
  x := public.catalog_type(typ, biedronka, 30, 0);
  IF (x->'type'->>'subtype_count')::int <> 1 OR jsonb_array_length(x->'subtypes') <> 1 THEN
    RAISE EXCEPTION 'Ekran rodzaju z filtrem sieci: licznik % / lista %', x->'type'->'subtype_count', jsonb_array_length(x->'subtypes'); END IF;
END $$;
RESET ROLE;
ROLLBACK;
SELECT 'Product type variants: milk fat, flour type and drink brand subtypes, subtype counts with offers passed.' AS result;
