-- Wyszukiwarka (migracja 20261130000100): rodzaj z podkategorii nazwanej zapytaniem, odmiana z 4-literowym rdzeniem,
-- skróty marek „mleka”, product_type pojedynczego produktu, nowe podrodzaje. Dane są wycofywane.
BEGIN;
INSERT INTO auth.users(id, email, email_confirmed_at, is_anonymous) VALUES
  ('99500000-0000-4000-8000-000000000001', 'podkategorie@example.invalid', now(), false);
INSERT INTO public.stores(slug, name) VALUES ('biedronka', 'Biedronka'), ('lidl', 'Lidl') ON CONFLICT (slug) DO NOTHING;
INSERT INTO public.base_products(category_id, subcategory_id, name)
SELECT s.category_id, s.id, v.n FROM public.catalog_subcategories s
CROSS JOIN (VALUES ('Pozostałe przyprawy i mieszanki'), ('Bombonierka / Czekoladki (np. Merci / Raffaello)')) v(n)
WHERE s.slug = 'przyprawy-i-pieczenie-przyprawy' ON CONFLICT (name) DO NOTHING;

DO $$ DECLARE wynik text;
BEGIN
  -- odmiana: rdzeń z 4 liter („bułka” -> „bułki”), ale słowo w nazwie najwyżej 5-literowe; skróty marek nie są „mlekiem”
  IF NOT public.catalog_search_name_match('bulki do hamburgerow', ARRAY['bulka'])
    OR NOT public.catalog_search_primary('bulki do hamburgerow', ARRAY['bulka'])
    OR NOT public.catalog_search_name_match('kasza gryczana', ARRAY['kaszy'])
    OR public.catalog_search_name_match('oliwki zielone', ARRAY['oliwa'])
    OR public.catalog_search_name_match('kaszanka gryczana', ARRAY['kasza', 'gryczana'])
    OR public.catalog_search_name_match('jog skyr trusk mlekov 500g', ARRAY['mleko'])
    OR public.catalog_search_name_match('serek mascarpone mlekoma 250g', ARRAY['mleko'])
    OR public.catalog_search_primary('jog skyr trusk mlekov 500g', ARRAY['mleko']) THEN
    RAISE EXCEPTION 'Odmiana / skróty marek'; END IF;
  -- podrodzaje i nowa nazwa z migracji
  SELECT t.name INTO wynik FROM public.product_types t WHERE t.id = public.product_type_match('FIX SPAGHETTI NAPOLI KNORR 45 g',
    (SELECT id FROM public.base_products WHERE name = 'Pozostałe przyprawy i mieszanki'), 'g', 45);
  IF wynik IS DISTINCT FROM 'Fix: spaghetti / makaron (bolognese, carbonara, 4 sery)' THEN RAISE EXCEPTION 'Fix do spaghetti: %', wynik; END IF;
  SELECT t.name INTO wynik FROM public.product_types t WHERE t.id = public.product_type_match('CZEKOLADKI AFTER EIGHT 200 g',
    (SELECT id FROM public.base_products WHERE name = 'Bombonierka / Czekoladki (np. Merci / Raffaello)'), 'g', 200);
  IF wynik IS DISTINCT FROM 'Czekoladki miętowe (After Eight)' THEN RAISE EXCEPTION 'Czekoladki miętowe: %', wynik; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.product_types WHERE name = 'Bombonierka / czekoladki / praliny (inne)' AND parent_id IS NULL)
    OR NOT EXISTS (SELECT 1 FROM public.product_types WHERE slug = 'wafelek-knoppers' AND 'knoppers' = ANY (search_aliases))
    OR NOT EXISTS (SELECT 1 FROM public.product_types WHERE slug = 'danie-z-makaronem' AND parent_id IS NOT NULL) THEN
    RAISE EXCEPTION 'Rodzaje z migracji'; END IF;
END $$;

-- Rodzaj „Kwazik testowy” w podkategorii „Przyprawy”: jego nazwa nie pasuje do „przyprawy”, ale produkt „Przyprawa kwazik” tak.
INSERT INTO public.base_products(id, category_id, subcategory_id, name)
SELECT 99501, s.category_id, s.id, 'Podkategoria Test' FROM public.catalog_subcategories s WHERE s.slug = 'przyprawy-i-pieczenie-przyprawy';
INSERT INTO public.product_types(slug, name, subcategory_id, unit)
SELECT v.slug, v.name, s.id, 'g' FROM public.catalog_subcategories s
CROSS JOIN (VALUES ('test-kwazik', 'Kwazik testowy'), ('test-kwazik-b', 'Kwazik drugi')) v(slug, name)
WHERE s.slug = 'przyprawy-i-pieczenie-przyprawy';
INSERT INTO public.product_type_rules(product_type_id, priority, base_product_names, include_pattern)
SELECT t.id, v.p, ARRAY['Podkategoria Test'], v.wz FROM public.product_types t
JOIN (VALUES ('test-kwazik', -32, 'kwazik(?!.*drugi)'), ('test-kwazik-b', -31, 'kwazik drugi')) v(slug, p, wz) ON v.slug = t.slug;
INSERT INTO public.products(id, product_key, base_product_id, canonical_name, quantity_value, quantity_unit, sale_mode)
SELECT v.id, 'podkat:' || v.id, 99501, v.name, 20, 'g', 'package' FROM (VALUES
  (99511, 'Przyprawa kwazik 20 g'), (99512, 'Kwazik mielony 20 g'), (99513, 'Kwazik drugi 20 g')) v(id, name);
INSERT INTO public.store_offers(offer_key, store_id, product_id, store_product_name, regular_price, price_status, price_source, regular_price_observed_at)
SELECT 'podkat:o' || p.id || ':' || s.slug, s.id, p.id, p.canonical_name, 2.49, 'prawdziwa', 'tanszykoszyk', now()
FROM public.products p CROSS JOIN public.stores s WHERE p.id BETWEEN 99511 AND 99513 AND s.slug IN ('biedronka', 'lidl');

SELECT set_config('request.jwt.claims', '{"sub":"99500000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
DO $$ DECLARE x jsonb; nazwy text[]; typ jsonb;
BEGIN
  -- „przyprawy”: „Kwazik testowy” (1 z 2 produktów pasuje) jest w wynikach, „Kwazik drugi” (żaden produkt nie pasuje) nie
  x := public.catalog_search('przyprawy', 30, 0, true);
  SELECT array_agg(e->>'name') INTO nazwy FROM jsonb_array_elements(x->'items') e WHERE e->>'kind' = 'type';
  IF NOT 'Kwazik testowy' = ANY (coalesce(nazwy, '{}')) OR 'Kwazik drugi' = ANY (coalesce(nazwy, '{}')) THEN
    RAISE EXCEPTION 'Rodzaj z podkategorii: %', nazwy; END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(x->'items') e WHERE e->>'name' = 'Przyprawa kwazik 20 g') THEN
    RAISE EXCEPTION 'Produkt rodzaju z podkategorii pokazany osobno'; END IF;
  -- bez rodzajów (aplikacja): pojedynczy produkt ma swój rodzaj w product_type
  x := public.catalog_search('kwazik mielony', 30, 0, false);
  SELECT e->'product_type' INTO typ FROM jsonb_array_elements(x->'items') e WHERE e->>'kind' = 'product' AND e->>'name' = 'Kwazik mielony 20 g';
  IF typ->>'name' IS DISTINCT FROM 'Kwazik testowy' OR typ ? 'parent' AND typ->'parent' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'product_type produktu: %', typ; END IF;
END $$;
RESET ROLE;
ROLLBACK;
SELECT 'Search by subcategory, 4-letter stems, brand abbreviations, product_type of single products passed.' AS result;
