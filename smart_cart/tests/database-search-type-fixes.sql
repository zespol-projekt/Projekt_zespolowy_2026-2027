-- Poprawki rodzajów i wyszukiwarki (migracja 20261129000100): podrodzaje „do wyboru”, Dzik, marchewka z groszkiem, Oreo,
-- skróty w nazwach soków, nowa nazwa rodzaju wafelków, synonimy, smak tuż pod rodzajem nadrzędnym (najwyżej 4). Dane są wycofywane.
BEGIN;
INSERT INTO auth.users(id, email, email_confirmed_at, is_anonymous) VALUES
  ('99400000-0000-4000-8000-000000000001', 'poprawki@example.invalid', now(), false);
INSERT INTO public.stores(slug, name) VALUES ('biedronka', 'Biedronka'), ('lidl', 'Lidl') ON CONFLICT (slug) DO NOTHING;
-- produkty bazowe z reguł migracji (w pustej bazie testowej ich nie ma)
INSERT INTO public.base_products(category_id, subcategory_id, name)
SELECT s.category_id, s.id, v.n FROM public.catalog_subcategories s
CROSS JOIN (VALUES ('Napój gazowany typu Cola'), ('Herbatniki / Ciastka / Biszkopty'), ('Pozostałe warzywa świeże'),
  ('Pozostałe napoje gazowane i niegazowane'), ('Sok pomarańczowy 100%')) v(n)
WHERE s.slug = 'nabial-mleko' ON CONFLICT (name) DO NOTHING;

-- Przypisanie regułami.
DO $$ DECLARE
  f text := 'SELECT t.name FROM public.product_types t WHERE t.id = public.product_type_match($1, (SELECT id FROM public.base_products WHERE name = $2), $3, $4)';
  x text;
BEGIN
  FOR x IN SELECT unnest(ARRAY[
    'Coca-Cola Zero, Fanta lub Sprite|Napój gazowany typu Cola|ml|1000|Coca-Cola, Fanta lub Sprite (do wyboru)',
    'Pepsi Zero, Mirinda lub 7UP|Napój gazowany typu Cola|ml|1000|Pepsi, Mirinda lub 7UP (do wyboru)',
    'NAPÓJ GAZ PEPSI 0,5 l|Napój gazowany typu Cola|ml|500|Pepsi',
    'CIASTKA OREO ORIGINAL 154 g|Herbatniki / Ciastka / Biszkopty|g|154|Oreo',
    'MARCHEWKA Z GROSZKIEM MROŹNA KRAIN 450 g|Pozostałe warzywa świeże|g|450|Marchewka z groszkiem mrożona',
    'Dzik Energy Napój energetyzujący o smaku kwaśnego jabłka bez cukru 500 ml|Pozostałe napoje gazowane i niegazowane|ml|500|Napój Dzik (energy / zero)',
    'SOK TYMBARK POMARAŃ.100% 1l KAR|Sok pomarańczowy 100%|ml|1000|Sok pomarańczowy 100%']) LOOP
    DECLARE c text[] := string_to_array(x, '|'); wynik text;
    BEGIN
      EXECUTE f INTO wynik USING c[1], c[2], c[3], c[4]::numeric;
      IF wynik IS DISTINCT FROM c[5] THEN RAISE EXCEPTION 'Rodzaj „%”: % (oczekiwano %)', c[1], wynik, c[5]; END IF;
    END;
  END LOOP;
  IF NOT EXISTS (SELECT 1 FROM public.product_types WHERE name = 'Wafelek / baton waflowy w czekoladzie (Prince Polo, Grześki, KitKat…)'
                 AND search_main = 'wafelek baton waflowy w czekoladzie' AND 'kit kat' = ANY (search_aliases))
    OR NOT EXISTS (SELECT 1 FROM public.product_types WHERE name = 'Zupa / zupka błyskawiczna (instant)' AND 'zupka chinska' = ANY (search_aliases))
    OR (SELECT count(*) FROM public.product_types c JOIN public.product_types p ON p.id = c.parent_id
        WHERE c.slug IN ('do-wyboru-pepsi', 'do-wyboru-coca-cola', 'energetyk-zero-dzik', 'mrozonka-marchewka-z-groszkiem',
                         'puszka-marchewka-z-groszkiem', 'ciastka-oreo') AND c.unit = p.unit) <> 6 THEN
    RAISE EXCEPTION 'Nazwa rodzaju wafelków / synonimy / podrodzaje z migracji'; END IF;
END $$;

-- Kolejność w wynikach: smak tuż pod swoim rodzajem nadrzędnym, najwyżej 4 popularne (przy co najmniej 3 rodzajach nadrzędnych).
INSERT INTO public.base_products(id, category_id, subcategory_id, name)
SELECT 99401, s.category_id, s.id, 'Kwarki Test' FROM public.catalog_subcategories s WHERE s.slug = 'nabial-jaja';
INSERT INTO public.product_types(slug, name, subcategory_id, unit)
SELECT v.slug, v.name, s.id, 'g' FROM public.catalog_subcategories s
CROSS JOIN (VALUES ('test-kwarki-a', 'Kwarki alfa'), ('test-kwarki-b', 'Kwarki beta'), ('test-kwarki-c', 'Kwarki gamma')) v(slug, name)
WHERE s.slug = 'nabial-jaja';
INSERT INTO public.product_types(slug, name, subcategory_id, unit, parent_id)
SELECT 'test-kwarki-a' || v.nr, 'Kwarki alfa ' || v.smak, p.subcategory_id, 'g', p.id
FROM public.product_types p
CROSS JOIN (VALUES (1, 'ananasowe'), (2, 'borówkowe'), (3, 'cytrynowe'), (4, 'daktylowe'), (5, 'estragonowe')) v(nr, smak)
WHERE p.slug = 'test-kwarki-a' ORDER BY v.nr;
INSERT INTO public.product_type_rules(product_type_id, priority, base_product_names, include_pattern)
SELECT t.id, v.p, ARRAY['Kwarki Test'], v.wz FROM public.product_types t
JOIN (VALUES ('test-kwarki-a1', -28, 'alfa ananas'), ('test-kwarki-a2', -27, 'alfa borowk'), ('test-kwarki-a3', -26, 'alfa cytryn'),
  ('test-kwarki-a4', -25, 'alfa daktyl'), ('test-kwarki-a5', -24, 'alfa estragon'), ('test-kwarki-a', -23, 'alfa'),
  ('test-kwarki-b', -22, 'beta'), ('test-kwarki-c', -21, 'gamma')) v(slug, p, wz) ON v.slug = t.slug;
INSERT INTO public.products(id, product_key, base_product_id, canonical_name, quantity_value, quantity_unit, sale_mode)
SELECT v.id, 'kwarki:' || v.id, 99401, v.name, 100, 'g', 'package' FROM (VALUES
  (99411, 'Kwark alfa ananasowy 100 g'), (99412, 'Kwark alfa borówkowy 100 g'), (99413, 'Kwark alfa cytrynowy 100 g'),
  (99414, 'Kwark alfa daktylowy 100 g'), (99415, 'Kwark alfa estragonowy 100 g'), (99416, 'Kwark alfa zwykły 100 g'),
  (99417, 'Kwark beta 100 g'), (99418, 'Kwark beta duży 200 g'), (99419, 'Kwark gamma 100 g')) v(id, name);
INSERT INTO public.store_offers(offer_key, store_id, product_id, store_product_name, regular_price, price_status, price_source, regular_price_observed_at)
SELECT 'kwarki:o' || p.id || ':' || s.slug, s.id, p.id, p.canonical_name, 3.99, 'prawdziwa', 'tanszykoszyk', now()
FROM public.products p CROSS JOIN public.stores s WHERE p.id BETWEEN 99411 AND 99419 AND s.slug IN ('biedronka', 'lidl');

SELECT set_config('request.jwt.claims', '{"sub":"99400000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
DO $$ DECLARE x jsonb; nazwy text[];
BEGIN
  x := public.catalog_search('kwarki', 30, 0, true);
  SELECT array_agg(e->>'name' ORDER BY n) INTO nazwy FROM jsonb_array_elements(x->'items') WITH ORDINALITY AS a(e, n) WHERE e->>'kind' = 'type';
  IF nazwy IS DISTINCT FROM ARRAY['Kwarki alfa', 'Kwarki alfa ananasowe', 'Kwarki alfa borówkowe', 'Kwarki alfa cytrynowe', 'Kwarki alfa daktylowe',
                                  'Kwarki beta', 'Kwarki gamma'] THEN
    RAISE EXCEPTION 'Smaki pod rodzajem nadrzędnym (najwyżej 4): %', nazwy; END IF;
  -- piąty smak nie jest pokazany osobno, ale jego produkt też nie (jest w rodzaju „Kwarki alfa”)
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(x->'items') e WHERE e->>'kind' <> 'type') THEN
    RAISE EXCEPTION 'Produkt ukrytego smaku pokazany osobno: %', x->'items'; END IF;
  -- zapytanie o smak: smak na górze
  x := public.catalog_search('kwarki alfa estragonowe', 30, 0, true);
  IF (x->'items'->0->>'name') IS DISTINCT FROM 'Kwarki alfa estragonowe' THEN RAISE EXCEPTION 'Smak z zapytania: %', x->'items'->0; END IF;
END $$;
RESET ROLE;
ROLLBACK;
SELECT 'Search and type fixes: drink choice subtypes, brand subtypes, juice abbreviations, subtype order under parent passed.' AS result;
