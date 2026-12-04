-- Wyszukiwarka (migracja 20261126000100): synonimy rodzajów, przykłady w nawiasie niżej, podbicie podstawowych rodzajów,
-- smaki za rodzajami nadrzędnymi, odmiana słów, „do”/„dla” jako dodatek, uprawnienia funkcji pomocniczych. Dane są wycofywane.
BEGIN;
INSERT INTO auth.users(id, email, email_confirmed_at, is_anonymous) VALUES
  ('99200000-0000-4000-8000-000000000001', 'szukaj@example.invalid', now(), false);
INSERT INTO public.stores(slug, name) VALUES ('biedronka', 'Biedronka'), ('lidl', 'Lidl') ON CONFLICT (slug) DO NOTHING;
INSERT INTO public.base_products(id, category_id, subcategory_id, name)
SELECT 99201, s.category_id, s.id, 'Szukaj Test' FROM public.catalog_subcategories s WHERE s.slug = 'nabial-jaja';

-- Rodzaje testowe: „Kwazary” (synonim „kwazki”, podbicie), „Kwazary smakowe” ze smakiem, „Figurki (kwazki)” (przykład w nawiasie).
INSERT INTO public.product_types(slug, name, subcategory_id, unit, search_aliases, search_boost)
SELECT v.slug, v.name, s.id, 'g', v.aliasy, v.podbicie FROM public.catalog_subcategories s
CROSS JOIN (VALUES ('test-kwazary', 'Kwazary zwykłe', ARRAY['Kwazki', ' kwazki zwykłe '], 20::smallint),
  ('test-kwazary-smak', 'Kwazary smakowe', '{}'::text[], 0::smallint),
  ('test-figurki', 'Figurki testowe (Mikołaj, kwazki)', '{}'::text[], 0::smallint)) v(slug, name, aliasy, podbicie)
WHERE s.slug = 'nabial-jaja';
INSERT INTO public.product_types(slug, name, subcategory_id, unit, parent_id)
SELECT 'test-kwazary-malina', 'Kwazary smakowe malinowe', subcategory_id, 'g', id FROM public.product_types WHERE slug = 'test-kwazary-smak';
INSERT INTO public.product_type_rules(product_type_id, priority, base_product_names, include_pattern, exclude_pattern)
SELECT t.id, v.p, ARRAY['Szukaj Test'], v.wz, NULL FROM public.product_types t
JOIN (VALUES ('test-kwazary-malina', -14, 'kwazar.*malin'), ('test-kwazary', -13, 'kwazar zwykl'), ('test-kwazary-smak', -12, 'kwazar'),
  ('test-figurki', -11, 'figurk')) v(slug, p, wz) ON v.slug = t.slug;

-- Wyzwalacz: nazwa bez nawiasu i znormalizowane synonimy (bez powtórzeń).
DO $$ BEGIN
  IF (SELECT search_aliases FROM public.product_types WHERE slug = 'test-kwazary') <> ARRAY['kwazki', 'kwazki zwykle'] THEN
    RAISE EXCEPTION 'Synonimy nieznormalizowane: %', (SELECT search_aliases FROM public.product_types WHERE slug = 'test-kwazary'); END IF;
  IF (SELECT search_main FROM public.product_types WHERE slug = 'test-figurki') <> 'figurki testowe' THEN
    RAISE EXCEPTION 'Nazwa bez nawiasu: %', (SELECT search_main FROM public.product_types WHERE slug = 'test-figurki'); END IF;
END $$;

INSERT INTO public.products(id, product_key, base_product_id, canonical_name, quantity_value, quantity_unit, sale_mode)
SELECT v.id, 'szukaj:' || v.id, 99201, v.name, 100, 'g', 'package' FROM (VALUES
  (99211, 'Kwazar zwykły Alfa 100 g'), (99212, 'Kwazar zwykły Beta 100 g'),
  (99213, 'Kwazar smakowy wiśnia 100 g'), (99214, 'Kwazar smakowy malina 100 g'), (99215, 'Kwazar smakowy malinowy Beta 100 g'),
  (99216, 'Figurka Mikołaj 100 g')) v(id, name);
INSERT INTO public.store_offers(offer_key, store_id, product_id, store_product_name, regular_price, price_status, price_source, regular_price_observed_at)
SELECT 'szukaj:o' || p.id || ':' || s.slug, s.id, p.id, p.canonical_name, 3.99, 'prawdziwa', 'tanszykoszyk', now()
FROM public.products p CROSS JOIN public.stores s WHERE p.id BETWEEN 99211 AND 99216 AND s.slug IN ('biedronka', 'lidl');

DO $$ BEGIN
  IF (SELECT count(*) FROM public.products WHERE id BETWEEN 99211 AND 99216 AND product_type_id IS NOT NULL) <> 6 THEN
    RAISE EXCEPTION 'Produkty testowe bez rodzaju'; END IF;
  -- odmiana: każde słowo z co najmniej 5 literami może być początkiem dłuższego słowa (co najmniej 70% długości)
  IF NOT public.catalog_search_name_match('filet z piersi kurczaka', ARRAY['piers', 'z', 'kurczaka'])
    OR NOT public.catalog_search_name_match('filet z indyka', ARRAY['indyk', 'filet'])
    OR public.catalog_search_name_match('kaszanka gryczana', ARRAY['kasza', 'gryczana'])
    OR public.catalog_search_name_match('mlekovita ser gouda', ARRAY['mleko', 'ser']) THEN RAISE EXCEPTION 'Odmiana (wszystkie słowa)'; END IF;
  -- „do” / „dla” przed słowem = dodatek
  IF public.catalog_search_primary('przyprawa do kurczaka drobiu', ARRAY['kurczak'])
    OR public.catalog_search_primary('karma dla kota', ARRAY['kot'])
    OR NOT public.catalog_search_primary('filet z piersi kurczaka', ARRAY['kurczak']) THEN RAISE EXCEPTION 'Dodatek po do/dla'; END IF;
  -- funkcje pomocnicze bez anon
  IF has_function_privilege('anon', 'public.catalog_search_primary(text,text[])', 'EXECUTE')
    OR has_function_privilege('anon', 'public.catalog_search_prefix(text,text[])', 'EXECUTE')
    OR NOT has_function_privilege('authenticated', 'public.catalog_search_name_match(text,text[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'Uprawnienia funkcji wyszukiwania'; END IF;
END $$;

SELECT set_config('request.jwt.claims', '{"sub":"99200000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
DO $$ DECLARE x jsonb; nazwy text[];
BEGIN
  -- synonim: „kwazki” trafia w „Kwazary zwykłe”; przykład w nawiasie („Figurki testowe (Mikołaj, kwazki)”) jest niżej
  x := public.catalog_search('kwazki', 30, 0, true);
  SELECT array_agg(e->>'name' ORDER BY n) INTO nazwy FROM jsonb_array_elements(x->'items') WITH ORDINALITY AS a(e, n) WHERE e->>'kind' = 'type';
  IF nazwy[1] IS DISTINCT FROM 'Kwazary zwykłe' OR NOT 'Figurki testowe (Mikołaj, kwazki)' = ANY (nazwy) THEN
    RAISE EXCEPTION 'Synonim / przykład w nawiasie: %', nazwy; END IF;
  -- kolejność słów w synonimie bez znaczenia („zwykłe kwazki” -> synonim „kwazki zwykłe”)
  x := public.catalog_search('zwykle kwazki', 30, 0, true);
  IF (x->'items'->0->>'name') IS DISTINCT FROM 'Kwazary zwykłe' THEN RAISE EXCEPTION 'Dokładny synonim: %', x->'items'->0; END IF;
  -- podbicie: przy „kwazary” rodzaj z podbiciem przed rodzajem z większą liczbą produktów; smak (2 sieci) pod swoim rodzajem nadrzędnym
  -- (od migracji 20261129000100 tuż pod nim; tu rodzaj nadrzędny smaku jest ostatni, więc kolejność ta sama)
  x := public.catalog_search('kwazary', 30, 0, true);
  SELECT array_agg(e->>'name' ORDER BY n) INTO nazwy FROM jsonb_array_elements(x->'items') WITH ORDINALITY AS a(e, n) WHERE e->>'kind' = 'type';
  IF nazwy[1:3] IS DISTINCT FROM ARRAY['Kwazary zwykłe', 'Kwazary smakowe', 'Kwazary smakowe malinowe'] THEN
    RAISE EXCEPTION 'Kolejność rodzajów i smaków: %', nazwy; END IF;
  -- zapytanie o smak: smak przed rodzajem nadrzędnym
  x := public.catalog_search('kwazary smakowe malinowe', 30, 0, true);
  IF (x->'items'->0->>'name') IS DISTINCT FROM 'Kwazary smakowe malinowe' THEN RAISE EXCEPTION 'Smak z zapytania: %', x->'items'->0; END IF;
END $$;
RESET ROLE;
ROLLBACK;
SELECT 'Search aliases: synonyms, examples in parentheses, boost, flavors after parents, word forms, add-on words and privileges passed.' AS result;
