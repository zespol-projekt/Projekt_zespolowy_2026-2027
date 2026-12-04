-- Rodzaje: podrodzaje według tłuszczu, typu mąki i marki napoju; poprawki przypisań i gramatury herbat (28.11.2026).
-- Zgłoszenia z testów wyszukiwarki na lokalnej bazie:
-- 1. „Mleko bez laktozy” ma podrodzaje 3,2% i 1,5–2% (jak zwykłe mleko).
-- 2. „Mąka pszenna (uniwersalna / chlebowa)” ma podrodzaje według typu (480–500, 550, 650, 720–850); mąka typ 00 / do pizzy trafia
--    do „Mąka do pizzy (typ 00)”, a typ 405–450 do „Mąka pszenna tortowa”. Typ odczytujemy z nazwy („T480”, „typ 550”, „500T”), a bez numeru z nazwy zwyczajowej
--    (uniwersalna, poznańska, wrocławska -> 480–500, luksusowa -> 550, babuni -> 650, chlebowa -> 720–850).
-- 3. Marki napojów jako podrodzaje, gdy marka ma oferty w co najmniej 3 sieciach: „Pepsi” i „Coca-Cola” (Cola), „Pepsi Zero / Max”
--    i „Coca-Cola Zero” (Cola zero / light), Tiger, Monster, Red Bull, Fanta, Mirinda, Żywiec Zdrój, Nałęczowianka, Cisowianka,
--    Hellena, Schweppes. „pepsi” daje teraz jeden rodzaj z ofertami z 5 sieci zamiast 30 pojedynczych produktów z 1–2 sieci.
--    Podrodzaj działa jak smak: rodzaj nadrzędny („dowolna cola”) zostaje, porównanie wybiera najtańszy produkt w każdej sieci.
-- 4. Licznik podrodzajów (subtype_count) liczy tylko podrodzaje z ofertami, a na ekranie rodzaju z filtrem sieci — z ofertami
--    w tej sieci. Dotąd „Żelki” pokazywały „najtańszy z 3 smaków”, a niżej tylko dwa.
-- 5. Korekty: mieszanka żelująca (Dżemix, Konfiturex) osobno od cukru żelującego, oranżada / lemoniada w proszku osobno od napojów,
--    dorsz w konserwie / po grecku / suszony poza „Filet z dorsza”, czekolada i zestaw z pieprzem poza „Sól morska”,
--    chipsy nori poza „Chipsy ziemniaczane”, herbaty i krewetki przypisane do złego produktu bazowego, ayran jako jogurt pitny.
-- 6. Herbata z gramaturą jednej torebki (np. „LIPTON YL 92TB” = 2 g): liczba torebek albo pełna masa („100TX1,4G” = 140 g);
--    bez liczby torebek gramatura jest usuwana (importer już tego nie wpisuje).

-- Przeliczenie rodzajów trwa na wspólnej bazie dłużej niż jej domyślny limit czasu polecenia (db push zgłosił „statement timeout”).
SET statement_timeout = '15min';

-- 6. Herbata: masa albo liczba torebek zamiast masy jednej torebki.
CREATE TEMP TABLE herbata_poprawka ON COMMIT DROP AS
SELECT p.id, CASE WHEN w.m IS NOT NULL THEN round(w.m[1]::numeric * replace(w.m[2], ',', '.')::numeric, 2)
    WHEN t.m IS NOT NULL THEN t.m[1]::numeric END AS ilosc,
  CASE WHEN w.m IS NOT NULL THEN 'g' WHEN t.m IS NOT NULL THEN 'szt' END AS jednostka
FROM public.products p
CROSS JOIN LATERAL (SELECT regexp_match(lower(p.canonical_name), '([0-9]{1,3})\s*(?:tb|t|torebek)?\s*[x×*]\s*([0-9]+(?:[.,][0-9]+)?)\s*g\M') AS m) w
CROSS JOIN LATERAL (SELECT regexp_match(lower(p.canonical_name), '(?:^|[^0-9,.])([0-9]{1,3})\s*(?:tb|t|torebek|torebki|piramidek|piramid|szt)\M') AS m) t
CROSS JOIN LATERAL (SELECT replace(rtrim(rtrim(p.quantity_value::text, '0'), '.'), '.', '[.,]') AS liczba) l
WHERE p.quantity_unit = 'g' AND p.quantity_value < 5 AND lower(p.canonical_name) ~ '\m(herbat[a-z]*|herb|her)\M'
  -- masa jednej torebki w nazwie („Dilmah … 2 g”) to cała paczka: bez zmian, chyba że to „20TX1,25G” (liczba torebek x masa)
  AND (lower(p.canonical_name) !~ ('(?:^|[^0-9,.])' || l.liczba || '0*\s*g\M') OR w.m IS NOT NULL);

UPDATE public.products p SET quantity_value = h.ilosc, quantity_unit = h.jednostka
FROM herbata_poprawka h WHERE h.id = p.id;

-- 4. Licznik podrodzajów: tylko z ofertami (ekran rodzaju: w wybranej sieci).
CREATE OR REPLACE FUNCTION public.catalog_type_item(p_type_id bigint)
RETURNS jsonb
LANGUAGE sql STABLE SET search_path = '' AS $$
  WITH t AS (SELECT * FROM public.product_types WHERE id = p_type_id),
  o AS MATERIALIZED (
    SELECT c.*, public.unit_price(c.single_price, c.quantity_value, c.quantity_unit) AS unit_price, p.product_type_id
    FROM public.catalog_offers c JOIN public.products p ON p.id = c.product_id
    WHERE p.product_type_id = ANY (public.product_type_family(p_type_id))
  ),
  m AS MATERIALIZED (   -- raz, nie dla każdej oferty; smak: mediana całego rodzaju nadrzędnego (jak product_type_median)
    SELECT CASE WHEN (SELECT parent_id FROM t) IS NOT NULL THEN public.product_type_median(p_type_id)
      ELSE (SELECT CASE WHEN count(*) >= 5 THEN percentile_cont(0.5) WITHIN GROUP (ORDER BY o.unit_price)::numeric END
            FROM o WHERE o.single_price IS NOT NULL AND o.quantity_value > 0) END AS med
  ), best AS (
    SELECT o.* FROM o, m WHERE o.unit_price IS NOT NULL AND NOT public.price_suspicious(o.unit_price, m.med)
    ORDER BY o.unit_price, o.single_price, o.offer_id LIMIT 1
  )
  SELECT jsonb_build_object(
    'kind', 'type', 'type_id', t.id, 'group_id', NULL, 'product_id', NULL, 'name', t.name, 'unit', t.unit,
    'g_ml_equal', t.g_ml_equal,
    'parent', (SELECT jsonb_build_object('type_id', r.id, 'name', r.name) FROM public.product_types r WHERE r.id = t.parent_id),
    -- podrodzaje z ofertami (te same, które pokazuje catalog_type)
    'subtype_count', (SELECT count(DISTINCT o.product_type_id) FROM o JOIN public.product_types c ON c.id = o.product_type_id
                      WHERE c.parent_id = t.id AND c.is_active),
    'default_quantity', coalesce(t.default_quantity, t.typical_package, CASE WHEN t.unit IN ('g', 'ml') THEN 1000 ELSE 1 END),
    'typical_package', t.typical_package,
    'product_count', (SELECT count(DISTINCT product_id) FROM o),
    'offer_count', (SELECT count(*) FROM o),
    'store_count', (SELECT count(DISTINCT store_id) FROM o),
    'stores_with_price_today', (SELECT count(DISTINCT store_id) FROM o WHERE single_price IS NOT NULL),
    'price_from', (SELECT jsonb_build_object('unit_price', b.unit_price, 'unit_price_per', public.catalog_unit_label(t.unit),
        'package_price', b.single_price, 'package_quantity', b.quantity_value, 'package_unit', b.quantity_unit,
        'store', jsonb_build_object('id', b.store_id, 'slug', b.store_slug, 'name', b.store_name), 'offer_id', b.offer_id) FROM best b),
    'image_url', (SELECT image_url FROM o WHERE image_url IS NOT NULL ORDER BY unit_price NULLS LAST, offer_id LIMIT 1))
  FROM t;
$$;

CREATE OR REPLACE FUNCTION public.catalog_type(p_type_id bigint, p_store_id integer DEFAULT NULL, p_limit integer DEFAULT 30, p_offset integer DEFAULT 0)
RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path = '' AS $$
DECLARE item jsonb; sciezka jsonb; med numeric; total bigint; produkty jsonb; smaki jsonb;
  fam bigint[] := public.product_type_family(p_type_id);
  lim integer := greatest(1, least(coalesce(p_limit, 30), 100)); off integer := greatest(coalesce(p_offset, 0), 0);
BEGIN
  PERFORM public.catalog_require_reader();
  IF NOT EXISTS (SELECT 1 FROM public.product_types WHERE id = p_type_id AND is_active) THEN
    RAISE EXCEPTION 'Nie ma takiego rodzaju produktu.' USING ERRCODE = 'PT404'; END IF;
  item := public.catalog_type_item(p_type_id);
  med := public.product_type_median(p_type_id);
  SELECT jsonb_build_object('category', jsonb_build_object('slug', c.slug, 'name', c.name),
    'subcategory', jsonb_build_object('slug', s.slug, 'name', s.name, 'verification_status', s.verification_status))
  INTO sciezka FROM public.product_types t JOIN public.catalog_subcategories s ON s.id = t.subcategory_id
  JOIN public.categories c ON c.id = s.category_id WHERE t.id = p_type_id;
  WITH oferty AS (
    SELECT c.offer_id, c.product_id, c.store_id, public.unit_price(c.single_price, c.quantity_value, c.quantity_unit) AS u
    FROM public.catalog_offers c JOIN public.products p ON p.id = c.product_id
    WHERE p.product_type_id = ANY (fam) AND (p_store_id IS NULL OR c.store_id = p_store_id)
  ), prod AS (
    SELECT product_id, min(u) FILTER (WHERE NOT public.price_suspicious(u, med)) AS najl,
      min(u) AS najl_wszystkie FROM oferty GROUP BY product_id
  ), strona AS (
    SELECT p.*, pr.najl, pr.najl_wszystkie FROM prod pr JOIN public.products p ON p.id = pr.product_id
    ORDER BY pr.najl NULLS LAST, pr.najl_wszystkie NULLS LAST, p.canonical_name, p.id LIMIT lim OFFSET off
  )
  SELECT (SELECT count(*) FROM prod),
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'product_id', s.id, 'name', s.canonical_name, 'ean', s.ean,
      'package', jsonb_build_object('quantity', s.quantity_value, 'unit', s.quantity_unit, 'label', s.gramatura_norm),
      'sale_mode', s.sale_mode, 'image_url', s.image_url,
      'offers', (SELECT coalesce(jsonb_agg(public.catalog_offer(o.offer_id)
            || jsonb_build_object('suspicious', public.price_suspicious(o.u, med)) ORDER BY o.u NULLS LAST, o.store_id), '[]'::jsonb)
         FROM oferty o WHERE o.product_id = s.id))
      ORDER BY s.najl NULLS LAST, s.najl_wszystkie NULLS LAST, s.canonical_name, s.id), '[]'::jsonb) FROM strona s)
  INTO total, produkty;
  -- smaki rodzaju nadrzędnego (tylko te z ofertami w wybranej sieci / w ogóle), od najpopularniejszego (sieci, produkty)
  SELECT coalesce(jsonb_agg(x.it ORDER BY (x.it->>'store_count')::int DESC, (x.it->>'product_count')::int DESC, x.it->>'name'), '[]'::jsonb) INTO smaki
  FROM (SELECT public.catalog_type_item(c.id) AS it FROM public.product_types c WHERE c.parent_id = p_type_id AND c.is_active
    AND EXISTS (SELECT 1 FROM public.catalog_offers o JOIN public.products p ON p.id = o.product_id WHERE p.product_type_id = c.id
      AND (p_store_id IS NULL OR o.store_id = p_store_id))) x;
  -- licznik zgodny z listą podrodzajów (także z filtrem sieci)
  item := item || jsonb_build_object('subtype_count', jsonb_array_length(smaki));
  RETURN jsonb_build_object('version', 1, 'type', item || jsonb_build_object('path', sciezka, 'median_unit_price', round(med, 2)),
    'subtypes', smaki, 'store_id', p_store_id, 'total', total, 'limit', lim, 'offset', off, 'products', produkty);
END;
$$;

-- 5. Nowe rodzaje nadrzędne (korekty niżej kierują do nich produkty).
INSERT INTO public.product_types(slug, name, subcategory_id, unit, g_ml_equal)
SELECT v.slug, v.name, s.id, 'g', false FROM (VALUES
  ('mieszanka-zelujaca', 'Mieszanka żelująca (Dżemix, Konfiturex)', 'przyprawy-i-pieczenie-do-pieczenia-i-deserow'),
  ('napoj-w-proszku', 'Napój w proszku (oranżada, lemoniada)', 'napoje-napoje-gazowane-i-energetyczne')) v(slug, name, pod)
JOIN public.catalog_subcategories s ON s.slug = v.pod;

-- 5. Korekty: reguły przed wszystkimi innymi (priorytet ujemny, od -99300). Produkty bazowe = te, w których dziś są pasujące produkty
-- (jak w migracji …000700). Wzorce na catalog_search_norm(nazwa).
CREATE TEMP TABLE korekty_28(nr integer PRIMARY KEY, typ text NOT NULL, wzorzec text NOT NULL, wykluczenie text) ON COMMIT DROP;
INSERT INTO korekty_28 VALUES
  (1, 'Mieszanka żelująca (Dżemix, Konfiturex)', 'mieszanka zelujac|dzemix|konfiturex', NULL),
  (2, 'Napój w proszku (oranżada, lemoniada)', '(oranzad|lemoniad).*(proszk|proszek)|mokate lemoniada', NULL),
  (3, 'Mąka do pizzy (typ 00)', '\ymaka\y.*(do pizzy|na pizz|pizza wlosk|pizzy neapo|\y00\y)', NULL),
  (11, 'Mąka pszenna tortowa', '\ymaka\y.*((\yt ?|\ytyp ?|\yt yp ?)4[0-5][0-9]\y|\y4[0-5][0-9] ?t\y)', 'krupczat|orkisz|zyt|zytni|zytnia|pelnoziar'),
  (4, 'Suszone mięso / ryba (jerky)', 'paski dorsza.*susz|dorsz.*suszon', NULL),
  (5, 'Ryba po grecku', 'dorsz ?po ?grecku', NULL),
  (6, 'Czekolada gorzka z dodatkami / nadzieniem', 'czekolada.*gorzka.*sol morska', NULL),
  (7, 'Krewetki', 'krewetki vannamei gotowane', NULL),
  (8, 'Jogurt pitny naturalny', '\yayran\y', NULL),
  (9, 'Herbata czarna ekspresowa (opakowania liczone w torebkach)', 'her czarna remsey|herb mango lemon dilmah', NULL),
  (10, 'Herbata zielona / owocowa (opakowania liczone w torebkach)', 'herb adalberts|herbata zimowa adalberts', NULL);

DO $$ DECLARE k record; bazy text[]; prio integer := -99300; typ_id bigint;
BEGIN
  FOR k IN SELECT * FROM korekty_28 ORDER BY nr LOOP
    SELECT id INTO typ_id FROM public.product_types WHERE name = k.typ AND is_active ORDER BY parent_id NULLS FIRST, id LIMIT 1;
    IF typ_id IS NULL THEN RAISE EXCEPTION 'Korekta %: brak rodzaju %', k.nr, k.typ; END IF;
    SELECT array_agg(DISTINCT b.name ORDER BY b.name) INTO bazy FROM public.products p JOIN public.base_products b ON b.id = p.base_product_id
    WHERE public.catalog_search_norm(p.canonical_name) ~ k.wzorzec
      AND (k.wykluczenie IS NULL OR public.catalog_search_norm(p.canonical_name) !~ k.wykluczenie);
    IF bazy IS NULL THEN CONTINUE; END IF;   -- w tej bazie nie ma takich produktów (np. pusta baza testowa)
    INSERT INTO public.product_type_rules(product_type_id, priority, base_product_names, include_pattern, exclude_pattern, note)
    VALUES (typ_id, prio, bazy[1:50], k.wzorzec, k.wykluczenie, 'korekta');
    prio := prio + 10;
  END LOOP;
END $$;

-- 5. Wykluczenia w istniejących rodzajach (produkt bez innej pasującej reguły zostaje bez rodzaju).
UPDATE public.product_type_rules r SET exclude_pattern = coalesce(r.exclude_pattern || '|', '') || x.dodaj
FROM (VALUES ('Filet z dorsza', 'ciecierzyc|z oli\y|oliw|paprykarz|grecku|susz'),
             ('Sól morska', 'czekolad|piep'),
             ('Sól kuchenna (kamienna / jodowana)', 'piep'),
             ('Chipsy ziemniaczane', '\ynori\y'),
             ('Cukier żelujący', 'mieszanka zelujac|dzemix|konfiturex'),
             ('Cukier biały', 'z dodatkami'),
             ('Oranżada', 'proszk|proszek'),
             ('Lemoniada', 'proszk|proszek|mokate')) x(typ, dodaj)
JOIN public.product_types t ON t.name = x.typ AND t.parent_id IS NULL
WHERE r.product_type_id = t.id AND r.priority > 0;

-- 1-3. Podrodzaje. Reguła podrodzaju stoi tuż przed każdą regułą rodzaju nadrzędnego (priorytet o 9…1 mniejszy, kolejność z listy)
-- i wymaga tego samego co ona oraz wzorca podrodzaju (jak smaki z migracji …000400).
CREATE TEMP TABLE podrodzaje_28(nadrzedny text, nr integer, slug text, nazwa text, wzorzec text, wykluczenie text,
  PRIMARY KEY (nadrzedny, nr)) ON COMMIT DROP;
INSERT INTO podrodzaje_28 VALUES
  ('Mleko bez laktozy', 1, 'mleko-bez-laktozy-3-2', 'Mleko bez laktozy 3,2%', '\y3 2\y', NULL),
  ('Mleko bez laktozy', 2, 'mleko-bez-laktozy-1-5-2', 'Mleko bez laktozy 1,5–2%', '\y1 5\y|\y2( 0)? ?%|\y2 0\y|\y2 tl', NULL),
  -- mąka: najpierw numer typu, potem (bez numeru) nazwa zwyczajowa
  ('Mąka pszenna (uniwersalna / chlebowa)', 1, 'maka-pszenna-typ-480-500', 'Mąka pszenna typ 480–500 (uniwersalna, poznańska, wrocławska)',
    '(\yt ?|\ytyp ?|\yt yp ?)(4[6-9]0|5[0-2]0)\y|\y(4[6-9]0|5[0-2]0) ?t\y|^(?!.*((\yt ?|\ytyp ?|\yt yp ?)[0-9]{3}\y|\y[0-9]{3} ?t\y)).*(uniwersaln|poznansk|wroclawsk|puszyst)', NULL),
  ('Mąka pszenna (uniwersalna / chlebowa)', 2, 'maka-pszenna-typ-550', 'Mąka pszenna luksusowa typ 550',
    '(\yt ?|\ytyp ?|\yt yp ?)550\y|\y550 ?t\y|^(?!.*((\yt ?|\ytyp ?|\yt yp ?)[0-9]{3}\y|\y[0-9]{3} ?t\y)).*luksusow', NULL),
  ('Mąka pszenna (uniwersalna / chlebowa)', 3, 'maka-pszenna-typ-650', 'Mąka pszenna typ 650',
    '(\yt ?|\ytyp ?|\yt yp ?)650\y|\y650 ?t\y|^(?!.*((\yt ?|\ytyp ?|\yt yp ?)[0-9]{3}\y|\y[0-9]{3} ?t\y)).*babuni', NULL),
  ('Mąka pszenna (uniwersalna / chlebowa)', 4, 'maka-pszenna-typ-720-850', 'Mąka pszenna chlebowa typ 720–850',
    '(\yt ?|\ytyp ?|\yt yp ?)(7[0-9]0|8[0-5]0)\y|\y(7[0-9]0|8[0-5]0) ?t\y|^(?!.*((\yt ?|\ytyp ?|\yt yp ?)[0-9]{3}\y|\y[0-9]{3} ?t\y)).*chlebow', NULL),
  -- marki napojów (oferty w co najmniej 3 sieciach na danych z 23.11.2026)
  ('Cola', 1, 'cola-coca-cola', 'Coca-Cola', 'coca ?cola', 'pepsi'),
  ('Cola', 2, 'cola-pepsi', 'Pepsi', 'pepsi', 'coca ?cola'),
  ('Cola zero / light', 1, 'cola-zero-coca-cola', 'Coca-Cola Zero', 'coca ?cola', 'pepsi'),
  ('Cola zero / light', 2, 'cola-zero-pepsi', 'Pepsi Zero / Max', 'pepsi', 'coca ?cola'),
  ('Napój energetyczny', 1, 'energetyk-tiger', 'Tiger', '\ytiger', 'monster|red ?bull'),
  ('Napój energetyczny', 2, 'energetyk-monster', 'Monster', 'monster', 'tiger|red ?bull'),
  ('Napój energetyczny', 3, 'energetyk-red-bull', 'Red Bull', 'red ?bull', 'tiger|monster'),
  ('Napój gazowany pomarańczowy (Fanta, Mirinda…)', 1, 'gazowany-fanta', 'Fanta', 'fanta', 'mirinda|pepsi|\ymix\y|\ylub\y'),
  ('Napój gazowany pomarańczowy (Fanta, Mirinda…)', 2, 'gazowany-mirinda', 'Mirinda', 'mirinda', 'fanta|pepsi|7 ?up|\ymix\y|\ylub\y'),
  ('Woda niegazowana', 1, 'woda-niegazowana-zywiec-zdroj', 'Żywiec Zdrój niegazowany', 'zywiec zdroj', NULL),
  ('Woda niegazowana', 2, 'woda-niegazowana-naleczowianka', 'Nałęczowianka niegazowana', 'naleczowianka', NULL),
  ('Woda gazowana', 1, 'woda-gazowana-cisowianka', 'Cisowianka gazowana', 'cisowianka', NULL),
  ('Oranżada', 1, 'oranzada-hellena', 'Oranżada Hellena', 'hellena', NULL),
  ('Napój gazowany (inne smaki: Schweppes, Kinley, Zbyszko…)', 1, 'gazowany-schweppes', 'Schweppes', 'schweppes', NULL);

DO $$ DECLARE p record; r record; nad record; nowy bigint; prio integer;
BEGIN
  FOR p IN SELECT * FROM podrodzaje_28 ORDER BY nadrzedny, nr LOOP
    SELECT * INTO nad FROM public.product_types WHERE name = p.nadrzedny AND parent_id IS NULL AND is_active;
    IF nad.id IS NULL THEN RAISE EXCEPTION 'Podrodzaj %: brak rodzaju nadrzędnego %', p.nazwa, p.nadrzedny; END IF;
    IF EXISTS (SELECT 1 FROM public.product_types c WHERE c.parent_id = nad.id AND c.slug NOT IN (SELECT slug FROM podrodzaje_28)) THEN
      RAISE EXCEPTION 'Rodzaj % ma już smaki — marka / typ nie może być drugim podziałem', nad.name; END IF;
    INSERT INTO public.product_types(slug, name, subcategory_id, unit, g_ml_equal, parent_id, display_order)
    VALUES (p.slug, p.nazwa, nad.subcategory_id, nad.unit, nad.g_ml_equal, nad.id, nad.display_order) RETURNING id INTO nowy;
    FOR r IN SELECT * FROM public.product_type_rules WHERE product_type_id = nad.id ORDER BY priority LOOP
      prio := r.priority - 10 + p.nr;
      IF EXISTS (SELECT 1 FROM public.product_type_rules WHERE priority = prio) THEN
        RAISE EXCEPTION 'Podrodzaj %: priorytet % zajęty (reguła rodzaju % ma %)', p.nazwa, prio, nad.name, r.priority; END IF;
      INSERT INTO public.product_type_rules(product_type_id, priority, base_product_names, include_pattern, exclude_pattern, note)
      VALUES (nowy, prio, r.base_product_names, '^(?=.*(?:' || r.include_pattern || ')).*(?:' || p.wzorzec || ')',
        nullif(concat_ws('|', '(?:' || r.exclude_pattern || ')', '(?:' || p.wykluczenie || ')'), ''), 'podrodzaj: ' || nad.name);
    END LOOP;
  END LOOP;
END $$;

ALTER TABLE public.products DISABLE TRIGGER trg_products_updated_at;
SELECT public.refresh_product_types();
ALTER TABLE public.products ENABLE TRIGGER trg_products_updated_at;

SELECT (SELECT count(*) FROM herbata_poprawka) AS herbata_gramatura,
  (SELECT count(*) FROM public.product_types c JOIN podrodzaje_28 p ON p.slug = c.slug) AS podrodzaje,
  (SELECT count(*) FROM public.products x JOIN public.product_types c ON c.id = x.product_type_id JOIN podrodzaje_28 p ON p.slug = c.slug) AS produkty_w_podrodzajach,
  (SELECT count(*) FROM public.product_type_rules WHERE note = 'korekta' AND priority BETWEEN -99300 AND -99201) AS nowe_korekty;

NOTIFY pgrst, 'reload schema';
