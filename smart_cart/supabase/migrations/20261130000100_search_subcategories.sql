-- Wyszukiwarka i rodzaje: poprawki ze zgłoszeń z 30.11.2026 (czekoladki, przyprawy, bułki, Knoppers, spaghetti, „mleko” w markach).
-- Większość produktów ze zgłoszenia ma rodzaj, ale wyszukiwarka pokazywała je osobno („pojedynczy produkt”), bo nazwa ich rodzaju
-- nie pasuje do zapytania („PRZYPRAWA KURKUMA KAMIS” jest w „Kurkuma”, „Rogal 7 Days KAKAO” w „Croissant z nadzieniem kakaowym”).
-- 1. Odmiana: „bułka” znajduje „Bułki do hamburgerów” i „Bułki do hot dogów” (rdzeń z 4 liter dla słów z co najmniej 5 literami);
--    skróty marek „MLEKOV.” / „Mlekoma” nie pasują do „mleko”.
-- 2. Rodzaj z podkategorii nazwanej zapytaniem, w którym pasuje choć jeden produkt, jest w wynikach (wynik 45, za innymi rodzajami):
--    „przyprawa” daje „Kurkuma”, „Cynamon”, „Majeranek”, „Ziele angielskie”…, „bułka” — „Ciabatta / focaccia”.
-- 3. Pojedynczy produkt w odpowiedzi ma pole product_type (rodzaj, w którym jest), aplikacja może pokazać „w rodzaju: …”.
-- 4. Rodzaje: „Bombonierka / czekoladki / praliny (inne)” (nowa nazwa, „czekoladki” ją znajduje) z podrodzajem „Czekoladki miętowe
--    (After Eight)”; nowy rodzaj „Knoppers (wafelek mleczno-orzechowy)”; podrodzaje „Fix: spaghetti / makaron (…)” i „Danie gotowe
--    z makaronem (spaghetti, penne, łazanki)”; „CZEKOLADA WEDEL SNACK” (był bez rodzaju) w „Czekolada mleczna nadziewana”.

SET statement_timeout = '15min';

-- 1. Odmiana: rdzeń z 4 liter dla słów z co najmniej 5 literami („bułka” -> „bułki”, „kasza” -> „kaszy”); słowo w nazwie może
--    mieć wtedy najwyżej 5 liter („kasza” nie daje „kaszanki”, „oliwa” nie daje „oliwek”). Skróty marek („MLEKOV.” = Mlekovita, „Mlekoma”) nie są odmianą „mleka”.
CREATE OR REPLACE FUNCTION public.catalog_search_stems(p_tokens text[])
RETURNS text[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT coalesce(array_agg(CASE WHEN length(r) >= 5 OR (length(r) = 4 AND length(tok) >= 5) THEN r ELSE tok END ORDER BY nr), '{}')
  FROM unnest(p_tokens) WITH ORDINALITY AS t(tok, nr)
  CROSS JOIN LATERAL (SELECT regexp_replace(tok, '(ami|ach|ow|om|em|a|y|i|e|o|u)$', '') AS r) s;
$$;

CREATE OR REPLACE FUNCTION public.catalog_search_name_match(p_text text, p_tokens text[])
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT NOT EXISTS (
    SELECT 1 FROM (
      SELECT t.tok, t.nr, CASE WHEN (length(s.rdzen) >= 5 OR (length(s.rdzen) = 4 AND length(t.tok) >= 5)) AND s.rdzen <> t.tok
        THEN s.rdzen END AS rdzen
      FROM unnest(p_tokens) WITH ORDINALITY AS t(tok, nr)
      CROSS JOIN LATERAL (SELECT regexp_replace(t.tok, '(ami|ach|ow|om|em|a|y|i|e|o|u)$', '') AS rdzen) s
    ) t
    WHERE NOT EXISTS (
      SELECT 1 FROM unnest(string_to_array(coalesce(p_text, ''), ' ')) AS w(word)
      WHERE w.word = t.tok
         OR (w.word NOT IN ('mlekov', 'mlekoma', 'mlekpol') AND (
               (t.nr = cardinality(p_tokens) AND left(w.word, length(t.tok)) = t.tok AND length(t.tok) * 10 >= length(w.word) * 6)
            OR (length(t.tok) >= 5 AND left(w.word, length(t.tok)) = t.tok AND length(t.tok) * 10 >= length(w.word) * 7)
            OR (t.rdzen IS NOT NULL AND left(w.word, length(t.rdzen)) = t.rdzen AND length(t.rdzen) * 10 >= length(w.word) * 6
                AND (length(t.rdzen) >= 5 OR length(w.word) <= 5))))));
$$;

CREATE OR REPLACE FUNCTION public.catalog_search_primary(p_text text, p_tokens text[])
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  WITH w AS (SELECT string_to_array(coalesce(p_text, ''), ' ') AS ws),
  t AS (
    SELECT t.tok, t.nr, CASE WHEN (length(s.rdzen) >= 5 OR (length(s.rdzen) = 4 AND length(t.tok) >= 5)) AND s.rdzen <> t.tok
      THEN s.rdzen END AS rdzen
    FROM unnest(p_tokens) WITH ORDINALITY AS t(tok, nr)
    CROSS JOIN LATERAL (SELECT regexp_replace(t.tok, '(ami|ach|ow|om|em|a|y|i|e|o|u)$', '') AS rdzen) s
  )
  SELECT EXISTS (
    SELECT 1 FROM w, t, unnest(w.ws) WITH ORDINALITY AS x(word, i)
    CROSS JOIN LATERAL (SELECT CASE
        WHEN x.word = t.tok THEN ''
        WHEN x.word IN ('mlekov', 'mlekoma', 'mlekpol') THEN NULL
        WHEN left(x.word, length(t.tok)) = t.tok AND ((t.nr = cardinality(p_tokens) AND length(t.tok) * 10 >= length(x.word) * 6)
          OR (length(t.tok) >= 5 AND length(t.tok) * 10 >= length(x.word) * 7))
          THEN substr(x.word, length(t.tok) + 1)
        WHEN t.rdzen IS NOT NULL AND left(x.word, length(t.rdzen)) = t.rdzen AND length(t.rdzen) * 10 >= length(x.word) * 6
          AND (length(t.rdzen) >= 5 OR length(x.word) <= 5)
          THEN substr(x.word, length(t.rdzen) + 1) END AS reszta,
      coalesce(w.ws[x.i - 1], '') AS p1, coalesce(w.ws[x.i - 2], '') AS p2) m
    WHERE m.reszta IS NOT NULL
      AND m.reszta !~ '^ow'
      AND m.p1 NOT IN ('w', 'we', 'o', 'do', 'dla', 'sos', 'sosie', 'sosem', 'smaku', 'smak', 'dodatkiem', 'nadzieniem', 'kremem',
                       'polewie', 'zalewie', 'marynacie', 'galarecie')
      AND m.p2 NOT IN ('w', 'we', 'o', 'do', 'dla', 'sos', 'sosie', 'sosem', 'smaku', 'dodatkiem', 'nadzieniem', 'kremem',
                       'polewie', 'zalewie', 'marynacie', 'galarecie')
      AND NOT ((m.p1 IN ('z', 'ze', 'i', 'oraz') OR m.p2 IN ('z', 'ze', 'i', 'oraz')) AND x.word ~ '(ami|mi|em)$'));
$$;

-- 3. Pojedynczy produkt w odpowiedzi ma swój rodzaj (product_type), żeby aplikacja mogła pokazać „w rodzaju: …”.
CREATE OR REPLACE FUNCTION public.catalog_item(p_group_id bigint)
RETURNS jsonb LANGUAGE sql STABLE SET search_path = '' AS $$
  WITH o AS (
    SELECT c.*, CASE WHEN c.single_price IS NOT NULL AND c.quantity_value > 0
      THEN round(c.single_price / c.quantity_value * CASE WHEN c.quantity_unit IN ('g', 'ml') THEN 1000 ELSE 1 END, 2) END AS unit_price
    FROM public.catalog_offers c
    JOIN public.base_products bp ON bp.id = c.base_product_id AND bp.subcategory_id IS NOT NULL
    WHERE c.group_id = p_group_id
  ), best AS (
    SELECT * FROM o WHERE unit_price IS NOT NULL ORDER BY unit_price, single_price, offer_id LIMIT 1
  )
  SELECT jsonb_build_object(
    'kind', CASE WHEN g.group_key LIKE 'product:%' THEN 'product' ELSE 'group' END,
    'group_id', g.id,
    'product_id', CASE WHEN g.group_key LIKE 'product:%' THEN (SELECT min(product_id) FROM o) END,
    'name', g.name,
    'unit', g.unit,
    'default_quantity', CASE WHEN g.unit IN ('g', 'ml') THEN 1000 ELSE 1 END,
    'product_count', (SELECT count(DISTINCT product_id) FROM o),
    'offer_count', (SELECT count(*) FROM o),
    'store_count', (SELECT count(DISTINCT store_id) FROM o),
    'stores_with_price_today', (SELECT count(DISTINCT store_id) FROM o WHERE single_price IS NOT NULL),
    'price_from', (SELECT jsonb_build_object('unit_price', b.unit_price, 'unit_price_per', public.catalog_unit_label(b.quantity_unit),
        'package_price', b.single_price, 'package_quantity', b.quantity_value, 'package_unit', b.quantity_unit,
        'store', jsonb_build_object('id', b.store_id, 'slug', b.store_slug, 'name', b.store_name),
        'offer_id', b.offer_id) FROM best b),
    'image_url', (SELECT image_url FROM o WHERE image_url IS NOT NULL ORDER BY single_price NULLS LAST, offer_id LIMIT 1),
    -- rodzaj produktu (tylko pojedynczy produkt): wyszukiwarka pokazuje produkt osobno, gdy jego rodzaj nie pasuje do zapytania
    'product_type', CASE WHEN g.group_key LIKE 'product:%' THEN (
      SELECT jsonb_build_object('type_id', t.id, 'name', t.name,
        'parent', CASE WHEN pt.id IS NOT NULL THEN jsonb_build_object('type_id', pt.id, 'name', pt.name) END)
      FROM public.products p JOIN public.product_types t ON t.id = p.product_type_id AND t.is_active
      LEFT JOIN public.product_types pt ON pt.id = t.parent_id
      WHERE p.id = (SELECT min(product_id) FROM o)) END)
  FROM public.comparison_groups g WHERE g.id = p_group_id;
$$;

-- 4. Nowa nazwa rodzaju (wyzwalacz przelicza search_name / search_main).
UPDATE public.product_types SET name = 'Bombonierka / czekoladki / praliny (inne)'
WHERE name = 'Bombonierka / praliny (inne)' AND parent_id IS NULL;

-- 4. Nowy rodzaj nadrzędny (reguła: korekta niżej).
INSERT INTO public.product_types(slug, name, subcategory_id, unit, g_ml_equal, display_order, search_aliases)
SELECT 'wafelek-knoppers', 'Knoppers (wafelek mleczno-orzechowy)', t.subcategory_id, t.unit, t.g_ml_equal, t.display_order, ARRAY['knoppers']
FROM public.product_types t WHERE t.name = 'Wafelek / baton waflowy w czekoladzie (Prince Polo, Grześki, KitKat…)' AND t.parent_id IS NULL
ON CONFLICT (slug) DO NOTHING;

-- 4. Podrodzaje (jak w …20261128000100: reguła podrodzaju tuż przed każdą regułą rodzaju nadrzędnego).
CREATE TEMP TABLE podrodzaje_30(nadrzedny text, nr integer, slug text, nazwa text, wzorzec text, wykluczenie text, aliasy text[],
  PRIMARY KEY (nadrzedny, nr)) ON COMMIT DROP;
INSERT INTO podrodzaje_30 VALUES
  ('Bombonierka / czekoladki / praliny (inne)', 1, 'czekoladki-mietowe', 'Czekoladki miętowe (After Eight)', 'mietow|after eight', NULL, NULL),
  ('Fix / mieszanka do dania', 1, 'fix-spaghetti', 'Fix: spaghetti / makaron (bolognese, carbonara, 4 sery)',
    'spagh|bolon|carbonar|napoli|4 sery|cztery sery|mac ?n cheese', '\ymix\y', ARRAY['fix do spaghetti', 'fix spaghetti']),
  ('Danie gotowe (do podgrzania)', 1, 'danie-z-makaronem', 'Danie gotowe z makaronem (spaghetti, penne, łazanki)',
    'spaghetti|penne|fettuccine|tagliatelle|tortellin|lazank|makaron|mac (n |& )?cheese|noodle|pad thai', '\ymix\y|rozne rodzaje', NULL);

DO $$ DECLARE p record; r record; nad record; nowy bigint; prio integer;
BEGIN
  FOR p IN SELECT * FROM podrodzaje_30 ORDER BY nadrzedny, nr LOOP
    SELECT * INTO nad FROM public.product_types WHERE name = p.nadrzedny AND parent_id IS NULL AND is_active;
    IF nad.id IS NULL THEN RAISE EXCEPTION 'Podrodzaj %: brak rodzaju nadrzędnego %', p.nazwa, p.nadrzedny; END IF;
    IF EXISTS (SELECT 1 FROM public.product_types c WHERE c.parent_id = nad.id AND c.slug NOT IN (SELECT slug FROM podrodzaje_30)) THEN
      RAISE EXCEPTION 'Rodzaj % ma już smaki — drugi podział nie jest możliwy', nad.name; END IF;
    INSERT INTO public.product_types(slug, name, subcategory_id, unit, g_ml_equal, parent_id, display_order, search_aliases)
    VALUES (p.slug, p.nazwa, nad.subcategory_id, nad.unit, nad.g_ml_equal, nad.id, nad.display_order, coalesce(p.aliasy, '{}'))
    RETURNING id INTO nowy;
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

-- 4. Korekty: priorytety od -98990 (krok 10), przed wszystkimi innymi regułami; produkty bazowe = te, w których dziś są pasujące produkty.
CREATE TEMP TABLE korekty_30(nr integer PRIMARY KEY, typ text NOT NULL, wzorzec text NOT NULL, wykluczenie text) ON COMMIT DROP;
INSERT INTO korekty_30 VALUES
  (1, 'Knoppers (wafelek mleczno-orzechowy)', '\yknoppers\y', 'baton|\ylody|platki|budyn'),
  (2, 'Czekolada mleczna nadziewana', '^czekolada wedel snack', NULL);

DO $$ DECLARE k record; bazy text[]; prio integer := -98990; typ_id bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM public.product_type_rules WHERE priority BETWEEN -98990 AND -98800) THEN
    RAISE EXCEPTION 'Priorytety korekt -98990…-98800 są już zajęte'; END IF;
  FOR k IN SELECT * FROM korekty_30 ORDER BY nr LOOP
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

-- 2. Wyszukiwanie: rodzaje z podkategorii nazwanej zapytaniem (dopasowanie.podkategoria, wynik 45).
CREATE OR REPLACE FUNCTION public.catalog_search(p_query text, p_limit integer DEFAULT 30, p_offset integer DEFAULT 0, p_with_types boolean DEFAULT false)
RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path = '' AS $$
DECLARE q text := public.catalog_search_glue(public.catalog_search_norm(left(coalesce(p_query, ''), 200))); toks text[];
  lim integer := greatest(1, least(coalesce(p_limit, 30), 100)); off integer := greatest(coalesce(p_offset, 0), 0);
  total bigint; items jsonb; toks_r text[]; st text[]; st_r text[]; q_r text;
BEGIN
  PERFORM public.catalog_require_reader();
  toks := array_remove(string_to_array(q, ' '), '');
  -- rodzaj nie zależy od opakowania: „woda 1,5 l” szuka rodzajów jak „woda” (procenty zostają: „mleko 2%”)
  SELECT coalesce(array_agg(x ORDER BY nr), '{}') INTO toks_r FROM unnest(toks) WITH ORDINALITY AS u(x, nr)
  WHERE x !~ '^[0-9,]+(g|kg|dag|ml|l|szt)?$' AND x NOT IN ('g', 'kg', 'dag', 'ml', 'l', 'szt', 'x');
  st := public.catalog_search_stems(toks); st_r := public.catalog_search_stems(toks_r); q_r := array_to_string(toks_r, ' ');
  IF coalesce(array_length(toks, 1), 0) = 0 THEN
    RETURN jsonb_build_object('version', 1, 'query', q, 'total', 0, 'limit', lim, 'offset', off, 'items', '[]'::jsonb);
  END IF;
  WITH rodzaje AS (
    -- n = produkty rodzaju (z ofertami), m = te z nich, które pasują do zapytania
    SELECT t.id, t.name, t.parent_id, coalesce(t.search_name, '') AS tn, coalesce(t.search_main, '') AS tm, t.search_aliases AS ta,
      t.search_boost AS tb, public.catalog_search_norm(min(sc.name)) AS sn, count(*) AS n,
      count(*) FILTER (WHERE public.catalog_search_prefix(coalesce(t.search_name, '') || ' ' || coalesce(p.search_text, ''), st_r)
        AND public.catalog_search_name_match(coalesce(t.search_name, '') || ' ' || coalesce(p.search_text, ''), toks_r)
        AND public.catalog_search_primary(coalesce(t.search_name, '') || ' ' || coalesce(p.search_text, ''), toks_r)) AS m
    FROM public.product_types t
    JOIN public.product_types tc ON tc.id = t.id OR tc.parent_id = t.id
    JOIN public.products p ON p.product_type_id = tc.id
    LEFT JOIN public.catalog_subcategories sc ON sc.id = t.subcategory_id
    WHERE p_with_types AND cardinality(toks_r) > 0 AND t.is_active
      AND EXISTS (SELECT 1 FROM public.store_offers so JOIN public.stores st ON st.id = so.store_id AND st.is_active WHERE so.product_id = p.id)
    GROUP BY t.id
  ), smaki_sieci AS (
    -- popularny smak = oferty w co najmniej 2 sieciach; taki jest pokazywany jako osobna pozycja
    SELECT p.product_type_id AS id, count(DISTINCT so.store_id) AS sieci
    FROM public.products p
    JOIN public.product_types c ON c.id = p.product_type_id AND c.parent_id IS NOT NULL
    JOIN public.store_offers so ON so.product_id = p.id JOIN public.stores st ON st.id = so.store_id AND st.is_active
    WHERE p_with_types GROUP BY 1
  ), dopasowanie AS (
    -- nazwa = trafienie główne w nazwie bez nawiasu; synonim = całe zapytanie w synonimie (synonim nie dłuższy od zapytania);
    -- przyklad = trafienie tylko w nawiasie („jajka” w „Figurki czekoladowe (Mikołaj, zajączek, jajka)”);
    -- poczatek = ostatnie słowo zapytania jest tylko początkiem słowa w nazwie (pisanie w toku);
    -- podkategoria = zapytanie to nazwa podkategorii rodzaju („przyprawy” -> „Przyprawy”, „bułka” -> „Bułki i bagietki”)
    SELECT r.*, d.nazwa, d.synonim, d.synonim_dokladny,
      public.catalog_search_name_match(r.sn, toks_r) AND public.catalog_search_primary(r.sn, toks_r) AS podkategoria,
      d.nazwa AND NOT public.catalog_search_name_match(r.tm || ' ~', toks_r || '~'::text) AS poczatek,
      NOT d.nazwa AND public.catalog_search_name_match(r.tn, toks_r) AND public.catalog_search_primary(r.tn, toks_r) AS przyklad
    FROM rodzaje r
    CROSS JOIN LATERAL (SELECT public.catalog_search_name_match(r.tm, toks_r) AND public.catalog_search_primary(r.tm, toks_r) AS nazwa,
      EXISTS (SELECT 1 FROM unnest(r.ta) AS a(s)
              WHERE cardinality(string_to_array(a.s, ' ')) <= cardinality(toks_r) AND public.catalog_search_name_match(a.s, toks_r)) AS synonim,
      q_r = ANY (r.ta) AS synonim_dokladny) d
    WHERE r.m > 0 OR r.ta <> '{}'
  ), typy AS (
    -- 200 dokładnie (pełna nazwa), 170 dokładny synonim, 160 nazwa bez nawiasu zaczyna się całymi słowami zapytania („ser” -> „Ser Gouda”,
    -- „galaretka” -> „Galaretka (w proszku)”, więc jej smaki stoją za nią),
    -- 150 początkiem słowa („Serek …”), 140 synonim, 120 nazwa, 110 ostatnie słowo zapytania tylko początkiem słowa w środku nazwy
    -- (pisanie w toku: „kurcz” -> „Filet z piersi kurczaka”, ale też „sok” -> „Ser Sokół”), 60 większość produktów;
    -- 50 tylko przykład w nawiasie; 45 rodzaj z podkategorii o nazwie z zapytania, w którym pasuje choć jeden produkt
    -- („przyprawa” -> „Kurkuma” przez „PRZYPRAWA KURKUMA KAMIS”; bez tego taki produkt był pokazywany osobno);
    -- do nazwy i synonimu dochodzi podbicie podstawowego rodzaju (search_boost)
    SELECT r.id, r.name, r.n, r.parent_id, coalesce(ss.sieci, 0) AS sieci, (CASE WHEN r.tn = q_r THEN 200
        WHEN r.synonim_dokladny THEN 170
        WHEN r.nazwa AND (r.tm = q_r OR r.tm LIKE q_r || ' %') THEN 160
        WHEN r.nazwa AND (r.tm LIKE q_r || '%' OR r.tm LIKE array_to_string(st_r, ' ') || '%') THEN 150
        WHEN r.synonim THEN 140
        WHEN r.nazwa AND NOT r.poczatek THEN 120
        WHEN r.nazwa THEN 110
        WHEN r.przyklad THEN 50
        WHEN r.m * 2 >= r.n THEN 60
        ELSE 45 END) + CASE WHEN r.nazwa OR r.synonim THEN r.tb ELSE 0 END + 1000 AS score
    FROM dopasowanie r
    LEFT JOIN smaki_sieci ss ON ss.id = r.id
    WHERE r.synonim OR (r.m > 0 AND (r.nazwa OR r.przyklad OR (r.parent_id IS NULL AND (r.m * 2 >= r.n OR r.podkategoria))))
  ), popularne AS (
    -- smaki / podrodzaje bez lepszego trafienia niż rodzaj nadrzędny: pod nim stoją najwyżej 4 popularne (oferty w co najmniej 2 sieciach),
    -- reszta jest na ekranie rodzaju nadrzędnego
    SELECT y.id, row_number() OVER (PARTITION BY y.parent_id ORDER BY y.sieci DESC, y.n DESC, y.id) AS nr
    FROM typy y JOIN typy p ON p.id = y.parent_id
    WHERE y.sieci >= 2 AND y.score <= p.score
  ), pokazane AS (
    -- rodzaje w wynikach razem ze smakami rodzajów nadrzędnych: ich produkty nie są pokazywane osobno
    SELECT y.id FROM typy y
    WHERE y.parent_id IS NULL OR NOT EXISTS (SELECT 1 FROM typy p WHERE p.id = y.parent_id)
       OR (SELECT p.score FROM typy p WHERE p.id = y.parent_id) < y.score
       -- przy 1–2 trafionych rodzajach nadrzędnych („jogurt pitny”) bez limitu: nie ma czego spychać
       OR EXISTS (SELECT 1 FROM popularne x WHERE x.id = y.id
                  AND (x.nr <= 4 OR (SELECT count(*) FROM typy z WHERE z.parent_id IS NULL) <= 2))
  ), pokryte AS (
    SELECT id FROM pokazane
    UNION
    SELECT c.id FROM public.product_types c JOIN pokazane s ON s.id = c.parent_id
  ), kandydaci AS (
    SELECT g.id, g.name, g.group_key, coalesce(g.search_name, '') AS gn, count(*) AS n,
      -- produkt z rodzajem (wyszukiwanie z rodzajami): tylko jego nazwa, całymi słowami. Produkt bazowy („Rodzynki / Żurawina /
      -- Daktyle”) i początek marki („mleko” w „Mlekovita”) nie wystarczą: taki produkt jest już w swoim rodzaju.
      bool_or(CASE WHEN p_with_types AND p.product_type_id IS NOT NULL THEN
          public.catalog_search_prefix(coalesce(g.search_name, '') || ' ' || coalesce(p.search_text, ''), st)
          AND public.catalog_search_name_match(coalesce(g.search_name, '') || ' ' || coalesce(p.search_text, ''), toks)
          AND public.catalog_search_primary(coalesce(g.search_name, '') || ' ' || coalesce(p.search_text, ''), toks)
        ELSE public.catalog_search_match(coalesce(g.search_name, '') || ' ' || coalesce(p.search_text, '')
          || CASE WHEN g.group_key LIKE 'product:%' THEN ' ' || coalesce(bp.search_name, '') ELSE '' END, toks) END) AS w_produkcie,
      bool_and(pk.id IS NOT NULL) AS w_pokazanych
    FROM public.comparison_groups g
    JOIN public.products p ON p.comparison_group_id = g.id
    JOIN public.base_products bp ON bp.id = p.base_product_id AND bp.subcategory_id IS NOT NULL
    LEFT JOIN pokryte pk ON pk.id = p.product_type_id
    WHERE EXISTS (SELECT 1 FROM public.store_offers so JOIN public.stores st ON st.id = so.store_id AND st.is_active WHERE so.product_id = p.id)
    GROUP BY g.id
  ), trafienia AS (
    -- s1/s2/fam: miejsce na liście; smak / podrodzaj bez własnego, lepszego trafienia stoi tuż pod swoim rodzajem nadrzędnym
    -- (ten sam s1 i s2, pod = 1), obok innych smaków tego rodzaju (fam), popularniejsze wyżej
    SELECT 'group'::text AS rodzaj, k.id, k.name, k.n, s.score AS s1, k.n AS s2, k.id AS fam, 0 AS pod
    FROM kandydaci k
    CROSS JOIN LATERAL (SELECT public.catalog_search_name_match(k.gn, toks) AS nazwa) nm
    CROSS JOIN LATERAL (SELECT (CASE WHEN k.gn = q THEN 200 WHEN nm.nazwa AND k.gn LIKE q || ' %' THEN 160
        WHEN nm.nazwa AND (k.gn LIKE q || '%' OR k.gn LIKE array_to_string(st, ' ') || '%') THEN 150
        WHEN nm.nazwa THEN 120 ELSE 60 END
      + CASE WHEN k.group_key LIKE 'product:%' THEN 0 ELSE 40 END) AS score) s
    WHERE k.w_produkcie AND NOT (p_with_types AND k.w_pokazanych)
    UNION ALL
    SELECT 'type', y.id, y.name, y.n,
      CASE WHEN p.id IS NOT NULL AND y.score <= p.score THEN p.score ELSE y.score END,
      CASE WHEN p.id IS NOT NULL AND y.score <= p.score THEN p.n ELSE y.n END,
      CASE WHEN p.id IS NOT NULL AND y.score <= p.score THEN p.id ELSE y.id END,
      CASE WHEN p.id IS NOT NULL AND y.score <= p.score THEN 1 ELSE 0 END
    FROM typy y JOIN pokazane z ON z.id = y.id LEFT JOIN typy p ON p.id = y.parent_id
  )
  SELECT (SELECT count(*) FROM trafienia),
    (SELECT coalesce(jsonb_agg(CASE WHEN x.rodzaj = 'type' THEN public.catalog_type_item(x.id) ELSE public.catalog_item(x.id) END
       ORDER BY x.s1 DESC, x.s2 DESC, x.rodzaj, x.fam, x.pod, x.n DESC, x.name, x.id), '[]'::jsonb)
     FROM (SELECT * FROM trafienia ORDER BY s1 DESC, s2 DESC, rodzaj, fam, pod, n DESC, name, id LIMIT lim OFFSET off) x)
  INTO total, items;
  RETURN jsonb_build_object('version', 1, 'query', q, 'total', total, 'limit', lim, 'offset', off, 'items', items);
END;
$$;

ALTER TABLE public.products DISABLE TRIGGER trg_products_updated_at;
SELECT public.refresh_product_types();
ALTER TABLE public.products ENABLE TRIGGER trg_products_updated_at;

SELECT (SELECT count(*) FROM public.products x JOIN public.product_types c ON c.id = x.product_type_id
        WHERE c.slug IN ('wafelek-knoppers', 'czekoladki-mietowe', 'fix-spaghetti', 'danie-z-makaronem')) AS produkty_w_nowych_rodzajach,
  (SELECT count(*) FROM public.product_type_rules WHERE note = 'korekta' AND priority BETWEEN -98990 AND -98800) AS nowe_korekty;

NOTIFY pgrst, 'reload schema';
