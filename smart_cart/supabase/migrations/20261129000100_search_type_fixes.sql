-- Rodzaje i wyszukiwarka: poprawki ze zgłoszeń z testów na lokalnej bazie (29.11.2026).
-- 1. Smak / podrodzaj stoi w wynikach tuż pod swoim rodzajem nadrzędnym (dotąd za wszystkimi rodzajami: przy „mleko” podrodzaje
--    „Mleko bez laktozy 3,2%” i „1,5–2%” stały pod „Mleko w proszku” i wyglądały jak jego warianty). Pod rodzajem stoją najwyżej
--    4 popularne smaki (oferty w co najmniej 2 sieciach), żeby np. „chipsy” nie spychały innych rodzajów chipsów na drugą stronę
--    (przy 1–2 trafionych rodzajach nadrzędnych, np. „jogurt pitny”, wszystkie popularne).
-- 2. Oferty „kilka napojów do wyboru” („PEPSI, PEPSI ZERO, MIRINDA, 7UP…”, „Pepsi, Pepsi Zero lub Pepsi Twist”) trafiają do
--    „Napój gazowany do wyboru” z podrodzajami „Pepsi, Mirinda lub 7UP (do wyboru)” i „Coca-Cola, Fanta lub Sprite (do wyboru)”,
--    a nie do „Pepsi Zero / Max” czy „Mirinda”.
-- 3. Nowe podrodzaje: „Napój Dzik (energy / zero)”, „Marchewka z groszkiem mrożona”, „Marchewka z groszkiem (słoik / puszka)”, „Oreo”.
-- 4. Soki: skrót „POMARAŃ.” i „KAR” (karton) w nazwach Biedronki — „SOK TYMBARK POMARAŃ.100% 1l KAR” i „SOK POMARAŃ. Z CZĄSTKAMI
--    RIVIVA” to „Sok pomarańczowy 100%”; „SOK HORTEX 100% JABŁKOWY MIX”, „SOK JABŁKOWY Z KAŁĘCZEWA MIX” to „Sok jabłkowy 100%”
--    (MIX = kilka wariantów tego samego soku), „Bracia Sadownicy … JABŁKO … MIX” to „Sok jabłkowy z dodatkiem”.
-- 5. KitKat w jednym rodzaju; rodzaj nazywa się teraz „Wafelek / baton waflowy w czekoladzie (…)”, więc „baton” go znajduje.
--    Milka Oreo (czekolada, cukierki, zestaw) i lody Oreo poza „Ciastka z kremem”.
-- 6. Synonimy: „zupka chińska”, „zupa chińska”, „ramen”; „kit kat”; „dzik”; „groszek z marchewką”.

SET statement_timeout = '15min';

-- 5. Nowa nazwa rodzaju (wyzwalacz przelicza search_name / search_main).
UPDATE public.product_types SET name = 'Wafelek / baton waflowy w czekoladzie (Prince Polo, Grześki, KitKat…)'
WHERE name = 'Wafelek w czekoladzie (Prince Polo, Grześki, KitKat…)' AND parent_id IS NULL;

-- 4-5. Zmiany w istniejących regułach rodzajów nadrzędnych.
-- „KAR” w nazwach Biedronki to karton, nie marchew (Kubuś): z „Sok marchwiowo-owocowy” i z wykluczeń „Sok pomarańczowy 100%”.
UPDATE public.product_type_rules r SET include_pattern = replace(r.include_pattern, '|\ykar\y', '')
FROM public.product_types t WHERE t.id = r.product_type_id AND t.name = 'Sok marchwiowo-owocowy' AND strpos(r.include_pattern, '|\ykar\y') > 0;
UPDATE public.product_type_rules r SET include_pattern = replace(r.include_pattern, 'pomarancz', 'pomarancz|\ypomaran\y'),
  exclude_pattern = replace(r.exclude_pattern, '|\ykar\y', '')
FROM public.product_types t WHERE t.id = r.product_type_id AND t.name = 'Sok pomarańczowy 100%' AND t.parent_id IS NULL
  AND r.priority > 0 AND r.include_pattern !~ 'pomaran\\y';
-- Milka Oreo i lody Oreo to nie ciastka.
UPDATE public.product_type_rules r SET exclude_pattern = coalesce(r.exclude_pattern || '|', '') || 'milka|\ylody|lodow'
FROM public.product_types t WHERE t.id = r.product_type_id AND t.name = 'Ciastka z kremem (Oreo, Markizy…)' AND t.parent_id IS NULL
  AND r.priority > 0 AND r.include_pattern ~ 'oreo';

-- 6. Synonimy (wyzwalacz normalizuje je jak nazwę).
UPDATE public.product_types t SET search_aliases = (SELECT array_agg(DISTINCT a) FROM unnest(t.search_aliases || w.aliasy) a)
FROM (VALUES
  ('Zupa / zupka błyskawiczna (instant)', ARRAY['zupka chińska', 'zupa chińska', 'chińska zupka', 'zupki chińskie', 'zupka instant', 'zupa instant', 'ramen']),
  ('Wafelek / baton waflowy w czekoladzie (Prince Polo, Grześki, KitKat…)', ARRAY['kit kat', 'kitkat', 'batonik waflowy'])) w(typ, aliasy)
WHERE t.name = w.typ AND t.parent_id IS NULL;


-- 2-3. Podrodzaje (jak w migracji …20261128000100: reguła podrodzaju tuż przed każdą regułą rodzaju nadrzędnego).
CREATE TEMP TABLE podrodzaje_29(nadrzedny text, nr integer, slug text, nazwa text, wzorzec text, wykluczenie text, aliasy text[],
  PRIMARY KEY (nadrzedny, nr)) ON COMMIT DROP;
INSERT INTO podrodzaje_29 VALUES
  ('Napój gazowany do wyboru (Cola / Zero / Fanta / Sprite)', 1, 'do-wyboru-pepsi', 'Pepsi, Mirinda lub 7UP (do wyboru)',
    'pepsi|mirinda|7 ?up', 'coca|fanta|sprite', NULL),
  ('Napój gazowany do wyboru (Cola / Zero / Fanta / Sprite)', 2, 'do-wyboru-coca-cola', 'Coca-Cola, Fanta lub Sprite (do wyboru)',
    'coca|fanta|sprite', 'pepsi|mirinda|7 ?up', NULL),
  ('Napój energetyczny zero / bez cukru', 1, 'energetyk-zero-dzik', 'Napój Dzik (energy / zero)', '\ydzik\y', NULL,
    ARRAY['dzik', 'dzik energy', 'energetyk dzik']),
  ('Mieszanka warzywna mrożona', 1, 'mrozonka-marchewka-z-groszkiem', 'Marchewka z groszkiem mrożona',
    'march[a-z]* (z |i )?grosz|grosz[a-z]* (z |i )?march', NULL, ARRAY['groszek z marchewką', 'marchew z groszkiem']),
  ('Mieszanka warzywna w puszce (kukurydza z fasolą, groszkiem)', 1, 'puszka-marchewka-z-groszkiem', 'Marchewka z groszkiem (słoik / puszka)',
    'march[a-z]* (z |i )?grosz|grosz[a-z]* (z |i )?march', 'kukurydz|fasol', ARRAY['groszek z marchewką', 'marchew z groszkiem']),
  ('Ciastka z kremem (Oreo, Markizy…)', 1, 'ciastka-oreo', 'Oreo', '\yoreo\y', NULL, ARRAY['ciastka oreo']);

DO $$ DECLARE p record; r record; nad record; nowy bigint; prio integer;
BEGIN
  FOR p IN SELECT * FROM podrodzaje_29 ORDER BY nadrzedny, nr LOOP
    SELECT * INTO nad FROM public.product_types WHERE name = p.nadrzedny AND parent_id IS NULL AND is_active;
    IF nad.id IS NULL THEN RAISE EXCEPTION 'Podrodzaj %: brak rodzaju nadrzędnego %', p.nazwa, p.nadrzedny; END IF;
    IF EXISTS (SELECT 1 FROM public.product_types c WHERE c.parent_id = nad.id AND c.slug NOT IN (SELECT slug FROM podrodzaje_29)) THEN
      RAISE EXCEPTION 'Rodzaj % ma już smaki — marka / typ nie może być drugim podziałem', nad.name; END IF;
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

-- 2-5. Korekty: reguły przed wszystkimi innymi (priorytet ujemny, od -99190; pierwsza pasująca wygrywa, więc kolejność z listy).
-- Produkty bazowe = te, w których dziś są pasujące produkty. Wzorce na catalog_search_norm(nazwa).
CREATE TEMP TABLE korekty_29(nr integer PRIMARY KEY, typ text NOT NULL, wzorzec text NOT NULL, wykluczenie text) ON COMMIT DROP;
INSERT INTO korekty_29 VALUES
  (1, 'Figurki czekoladowe (Mikołaj, zajączek, jajka)', 'kit ?kat.*figurk|figurk.*kit ?kat', NULL),
  (2, 'Wafelek / baton waflowy w czekoladzie (Prince Polo, Grześki, KitKat…)', 'kit ?kat', '\ylody|budyn|platki|jogurt|deser'),
  (3, 'Czekolada mleczna nadziewana', '^(?=.*milka)(?=.*oreo).*(czekolad|baton)', 'zestaw|bonbon|jajk|cukierk|\ylody|ciastk'),
  (4, 'Cukierki czekoladowe (Michałki…)', '^(?=.*oreo).*(bonbon|cukierk)', NULL),
  (5, 'Bombonierka / praliny (inne)', '^(?=.*milka)(?=.*oreo).*zestaw', NULL),
  (6, 'Lody waniliowe', '^(?=.*oreo).*(masa lodow|\ylody\y|lodow)', '\ymix\y|milka'),
  (7, 'Pepsi, Mirinda lub 7UP (do wyboru)', '\ypepsi .*(\ypepsi\y|mirinda|7 ?up)|(mirinda|7 ?up).*\ypepsi\y', 'czekol|\ylody'),
  (13, 'Coca-Cola, Fanta lub Sprite (do wyboru)', 'coca ?cola.*(fanta|sprite)|(fanta|sprite).*coca ?cola', 'czekol|\ylody|pepsi'),
  (8, 'Napój Dzik (energy / zero)', '^(?=.*\ydzik\y).*(napoj|\ynap\y|energ|\yene\y)', 'baton|wafl|ketchup'),
  (9, 'Marchewka z groszkiem (słoik / puszka)',
    '^(?!.*(mroz|kotlet|danie|pure|salat|tunczyk|kukurydz|mieszank)).*(marchewka i groszek|marchewka z groszkiem|groszek z marchewk)', NULL),
  (10, 'Marchewka z groszkiem mrożona', '(march[a-z]* (z |i )?grosz|grosz[a-z]* (z |i )?march).*mroz', 'kotlet|danie|pure'),
  (11, 'Sok jabłkowy 100%', '^(?=.*\ysok\y).*\yjablkowy\y.*\ymix\y',
    'marchew|banan|burak|mango|miet|truskaw|brzoskw|pomarancz|malin|wisn|grusz|aronia|porzecz|kiwi|ananas|cytryn|nektar|napoj|\ynap\y'),
  (12, 'Sok jabłkowy z dodatkiem (jabłko-mięta, jabłko-wiśnia…)', '^(?=.*\ysok\y)(?=.*(bracia sad|brac sad)).*jabl.*\ymix\y', NULL);

DO $$ DECLARE k record; bazy text[]; prio integer := -99190; typ_id bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM public.product_type_rules WHERE priority BETWEEN -99190 AND -99000) THEN
    RAISE EXCEPTION 'Priorytety korekt -99190…-99000 są już zajęte'; END IF;
  FOR k IN SELECT * FROM korekty_29 ORDER BY nr LOOP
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

-- 1. Wyszukiwanie: smak / podrodzaj tuż pod rodzajem nadrzędnym (s1 = wynik rodzaju nadrzędnego zamiast 1055), najwyżej 4 popularne (popularne).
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
      t.search_boost AS tb, count(*) AS n,
      count(*) FILTER (WHERE public.catalog_search_prefix(coalesce(t.search_name, '') || ' ' || coalesce(p.search_text, ''), st_r)
        AND public.catalog_search_name_match(coalesce(t.search_name, '') || ' ' || coalesce(p.search_text, ''), toks_r)
        AND public.catalog_search_primary(coalesce(t.search_name, '') || ' ' || coalesce(p.search_text, ''), toks_r)) AS m
    FROM public.product_types t
    JOIN public.product_types tc ON tc.id = t.id OR tc.parent_id = t.id
    JOIN public.products p ON p.product_type_id = tc.id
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
    -- poczatek = ostatnie słowo zapytania jest tylko początkiem słowa w nazwie (pisanie w toku)
    SELECT r.*, d.nazwa, d.synonim, d.synonim_dokladny,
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
    -- 50 tylko przykład w nawiasie;
    -- do nazwy i synonimu dochodzi podbicie podstawowego rodzaju (search_boost)
    SELECT r.id, r.name, r.n, r.parent_id, coalesce(ss.sieci, 0) AS sieci, (CASE WHEN r.tn = q_r THEN 200
        WHEN r.synonim_dokladny THEN 170
        WHEN r.nazwa AND (r.tm = q_r OR r.tm LIKE q_r || ' %') THEN 160
        WHEN r.nazwa AND (r.tm LIKE q_r || '%' OR r.tm LIKE array_to_string(st_r, ' ') || '%') THEN 150
        WHEN r.synonim THEN 140
        WHEN r.nazwa AND NOT r.poczatek THEN 120
        WHEN r.nazwa THEN 110
        WHEN r.przyklad THEN 50
        ELSE 60 END) + CASE WHEN r.nazwa OR r.synonim THEN r.tb ELSE 0 END + 1000 AS score
    FROM dopasowanie r
    LEFT JOIN smaki_sieci ss ON ss.id = r.id
    WHERE r.synonim OR (r.m > 0 AND (r.nazwa OR r.przyklad OR (r.parent_id IS NULL AND r.m * 2 >= r.n)))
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

SELECT (SELECT count(*) FROM public.product_types c JOIN podrodzaje_29 p ON p.slug = c.slug) AS podrodzaje,
  (SELECT count(*) FROM public.products x JOIN public.product_types c ON c.id = x.product_type_id JOIN podrodzaje_29 p ON p.slug = c.slug) AS produkty_w_podrodzajach,
  (SELECT count(*) FROM public.product_type_rules WHERE note = 'korekta' AND priority BETWEEN -99190 AND -99000) AS nowe_korekty;

NOTIFY pgrst, 'reload schema';
