-- Wyszukiwarka: synonimy rodzajów, podstawowe rodzaje wyżej, smaki za rodzajami, produkty niespożywcze poza katalogiem (26.11.2026).
-- Sprawdzone na 244 zapytaniach (popularne produkty, marki, smaki, pisanie w toku; dane z 23.11.2026, po migracjach 20261124000100-000900).
-- 1. Synonimy (product_types.search_aliases): „jajka” -> „Jaja rozmiar M/L”, „mleko roślinne” -> napoje roślinne,
--    „wieprzowina” -> schab, karkówka…, „ser żółty” -> Gouda, Edam…, „kostka rosołowa” -> bulion, „bułki” -> kajzerka.
--    Synonim pasuje, gdy wszystkie słowa zapytania są w nim, a synonim nie ma więcej słów niż zapytanie
--    („mleko roślinne” trafia w napoje roślinne, samo „mleko” już nie).
-- 2. Nawias w nazwie rodzaju to przykłady: „jajka” nie stawia na pierwszym miejscu „Figurki czekoladowe (Mikołaj, zajączek, jajka)”,
--    a „cytryna” — „Ptasie mleczko owocowe (malina, wiśnia, cytryna)”. Taki rodzaj jest pokazywany niżej.
-- 3. Podstawowe rodzaje wyżej (product_types.search_boost): „cukier” -> najpierw „Cukier biały”, „jogurt” -> „Jogurt naturalny”,
--    „kurczak” -> „Filet z piersi kurczaka”, „mleko” -> „Mleko UHT 3,2%”.
-- 4. Smaki (podrodzaje) bez osobnego trafienia stoją za wszystkimi rodzajami nadrzędnymi, a nie zaraz za swoim:
--    „jogurt” nie zaczyna się od sześciu smaków jogurtu owocowego.
-- 5. Odmiana: każde słowo zapytania z co najmniej 5 literami może być początkiem słowa w nazwie, jeśli to co najmniej 70% jego długości
--    („pierś” -> „piersi”, „indyk” -> „indyka”, ale „kasza” nie -> „kaszanka”); dotąd tylko ostatnie słowo zapytania.
--    „do” i „dla” przed słowem oznaczają dodatek: „kurczak” nie daje „Przyprawa do kurczaka”.
--    Rodzaj, w którego nazwie ostatnie słowo zapytania jest tylko początkiem słowa w środku nazwy („sok” -> „Ser Sokół”), stoi niżej.
-- 6. Produkty niespożywcze, które słownik przypisał do produktów spożywczych (maszynki Gillette w wędlinach, woda po goleniu w wodzie,
--    zabawki w owocach), trafiają do produktu bazowego „Produkty niespożywcze (poza katalogiem)” bez podkategorii, więc znikają z katalogu.
--    Importer nie zmienia produktu bazowego już zapisanych produktów.
-- 7. Herbata „20TB” / „x20” bez ilości dostaje liczbę torebek (szt), więc trafia do rodzajów herbat liczonych w torebkach.
-- 8. Funkcje pomocnicze wyszukiwania bez uprawnień anon (jak reszta katalogu).
-- 9. Element-rodzaj (catalog_type_item) szybszy: jedno przejście po ofertach zamiast dwóch.

-- Przeliczenie rodzajów trwa na wspólnej bazie dłużej niż jej domyślny limit czasu polecenia (db push zgłosił „statement timeout”).
SET statement_timeout = '15min';

-- 1-3. Kolumny rodzajów do wyszukiwania.
ALTER TABLE public.product_types
  ADD COLUMN search_main text,
  ADD COLUMN search_aliases text[] NOT NULL DEFAULT '{}',
  ADD COLUMN search_boost smallint NOT NULL DEFAULT 0 CHECK (search_boost BETWEEN -50 AND 50);

COMMENT ON COLUMN public.product_types.search_main IS 'Nazwa do wyszukiwania bez przykładów w nawiasie (wyliczana przez wyzwalacz).';
COMMENT ON COLUMN public.product_types.search_aliases IS 'Synonimy rodzaju w wyszukiwarce (wyzwalacz zapisuje je w postaci znormalizowanej).';
COMMENT ON COLUMN public.product_types.search_boost IS 'Podbicie w wynikach wyszukiwania (podstawowe rodzaje wyżej); 0 = bez zmian.';

CREATE OR REPLACE FUNCTION public.product_types_search_name()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  NEW.search_name := public.catalog_search_glue(public.catalog_search_norm(NEW.name));
  NEW.search_main := public.catalog_search_glue(public.catalog_search_norm(regexp_replace(NEW.name, '\([^)]*\)', ' ', 'g')));
  NEW.search_aliases := coalesce((SELECT array_agg(DISTINCT x ORDER BY x) FROM (
      SELECT btrim(public.catalog_search_glue(public.catalog_search_norm(a))) AS x FROM unnest(NEW.search_aliases) AS a) s
    WHERE x <> ''), '{}');
  RETURN NEW;
END;
$$;

DROP TRIGGER product_types_search_name ON public.product_types;
CREATE TRIGGER product_types_search_name BEFORE INSERT OR UPDATE OF name, search_aliases ON public.product_types
  FOR EACH ROW EXECUTE FUNCTION public.product_types_search_name();

UPDATE public.product_types SET name = name;

-- Synonimy i podbicia. Nazwy rodzajów muszą istnieć (sprawdzenie niżej).
CREATE TEMP TABLE wyszukiwanie_rodzaje(typ text PRIMARY KEY, aliasy text[] NOT NULL, podbicie smallint NOT NULL) ON COMMIT DROP;
INSERT INTO wyszukiwanie_rodzaje VALUES
  -- nabiał
  ('Mleko UHT 3,2%', '{}', 30),
  ('Mleko UHT 1,5–2%', '{}', 25),
  ('Mleko świeże 3,2%', '{}', 20),
  ('Mleko świeże 1,5–2%', '{}', 20),
  ('Mleko bez laktozy', '{}', 15),
  ('Masło 82%', '{masło extra,masło ekstra,masło śmietankowe,masło zwykłe}', 30),
  ('Jaja rozmiar M', '{jajka,jajko,jaj,jajek,jajka m}', 30),
  ('Jaja rozmiar L', '{jajka,jajko,jaj,jajek,jajka l}', 25),
  ('Jaja przepiórcze', '{jajka przepiórcze,jajko przepiórcze}', 0),
  ('Jogurt naturalny', '{}', 30),
  ('Twaróg półtłusty', '{}', 20),
  ('Śmietana 18%', '{}', 20),
  ('Ser Gouda', '{ser żółty,sery żółte}', 20),
  ('Ser Edam / edamski', '{ser żółty,sery żółte}', 10),
  ('Ser Królewski', '{ser żółty,sery żółte}', 0),
  ('Ser Morski', '{ser żółty,sery żółte}', 0),
  ('Ser Podlaski', '{ser żółty,sery żółte}', 0),
  ('Ser Salami', '{ser żółty,sery żółte}', 0),
  ('Ser z dziurami (Radamer / Maasdam / Emmentaler)', '{ser żółty,sery żółte}', 0),
  ('Ser żółty – inny gatunek / bez gatunku', '{}', -10),
  ('Ser z białą pleśnią (camembert / brie)', '{ser pleśniowy,sery pleśniowe}', 10),
  ('Ser z niebieską pleśnią', '{ser pleśniowy,sery pleśniowe}', 0),
  -- napoje roślinne
  ('Napój owsiany', '{mleko owsiane,mleko roślinne,napój roślinny}', 0),
  ('Napój sojowy', '{mleko sojowe,mleko roślinne,napój roślinny}', 0),
  ('Napój migdałowy', '{mleko migdałowe,mleko roślinne,napój roślinny}', 0),
  ('Napój kokosowy', '{mleko roślinne,napój roślinny}', 0),
  ('Napój ryżowy', '{mleko ryżowe,mleko roślinne,napój roślinny}', 0),
  ('Napój roślinny (inne: orzechowy, mieszany)', '{mleko roślinne}', 0),
  ('Napój roślinny barista', '{mleko roślinne}', 0),
  -- pieczywo
  ('Kajzerka / bułka pszenna', '{bułki,bułeczki,bułka zwykła,bułki pszenne}', 20),
  ('Donut / pączek', '{pączki,donuty}', 0),
  ('Croissant / rogalik', '{rogale,rogaliki,croissanty}', 0),
  ('Wafelek w czekoladzie (Prince Polo, Grześki, KitKat…)', '{wafelki,wafle w czekoladzie}', 0),
  -- sypkie
  ('Cukier biały', '{}', 30),
  ('Sól kuchenna (kamienna / jodowana)', '{}', 30),
  ('Mąka pszenna (uniwersalna / chlebowa)', '{}', 30),
  ('Mąka pszenna tortowa', '{}', 15),
  ('Ryż biały długoziarnisty', '{}', 20),
  ('Makaron spaghetti', '{}', 10),
  ('Płatki owsiane górskie', '{}', 10),
  ('Bulion / kostki drobiowe', '{kostka rosołowa,kostki rosołowe,rosół,kostki bulionowe}', 10),
  ('Bulion / kostki wołowe', '{kostka rosołowa,kostki rosołowe,rosół,kostki bulionowe}', 0),
  ('Bulion / kostki warzywne', '{kostka rosołowa,kostki rosołowe,kostki bulionowe}', 0),
  ('Bulion / kostki (inne / mix)', '{kostka rosołowa,kostki rosołowe,kostki bulionowe}', 0),
  -- bakalie
  ('Rodzynki', '{bakalie}', 10),
  ('Żurawina suszona', '{bakalie}', 0),
  ('Daktyle suszone', '{bakalie}', 0),
  ('Morele suszone', '{bakalie}', 0),
  ('Śliwki suszone', '{bakalie}', 0),
  ('Figi suszone', '{bakalie}', 0),
  ('Orzechy włoskie', '{bakalie}', 0),
  ('Orzechy laskowe', '{bakalie}', 0),
  ('Orzechy nerkowca', '{bakalie}', 0),
  -- mięso
  ('Filet z piersi kurczaka', '{pierś z kurczaka,piersi z kurczaka,pierś kurczaka,kurczak filet}', 30),
  ('Udka / ćwiartki z kurczaka', '{}', 15),
  ('Schab wieprzowy (surowy)', '{wieprzowina,mięso wieprzowe}', 10),
  ('Karkówka wieprzowa', '{wieprzowina,mięso wieprzowe}', 5),
  ('Łopatka / szynka wieprzowa (surowa)', '{wieprzowina,mięso wieprzowe}', 0),
  ('Żeberka wieprzowe', '{wieprzowina,mięso wieprzowe}', 0),
  ('Golonka wieprzowa', '{wieprzowina,mięso wieprzowe}', 0),
  ('Polędwiczka wieprzowa', '{wieprzowina,mięso wieprzowe}', 0),
  ('Mięso mielone wieprzowe', '{wieprzowina,mięso wieprzowe}', 0),
  ('Mięso mielone wołowe', '{wołowina,mięso wołowe}', 0),
  ('Wołowina (gulasz / pieczeń / udziec)', '{mięso wołowe}', 10),
  ('Szynka wędzona', '{}', 10),
  -- warzywa i owoce
  ('Ziemniaki', '{kartofle,ziemniak,kartofel}', 20),
  ('Marchew', '{marchewka,marchewki}', 20),
  ('Ogórek zielony (sztuka)', '{ogórki,ogórki zielone,ogórki świeże}', 0),
  ('Ogórek zielony (na wagę)', '{ogórki,ogórki zielone,ogórki świeże}', 0),
  ('Pomidory (czerwone)', '{}', 20),
  ('Jabłka (na wagę)', '{}', 10),
  -- napoje i inne
  ('Herbata czarna ekspresowa', '{herbata ekspresowa,herbata w torebkach}', 20),
  ('Herbata czarna ekspresowa (opakowania liczone w torebkach)', '{herbata ekspresowa,herbata w torebkach}', 10),
  ('Sok pomarańczowy 100%', '{}', 20),
  ('Sok jabłkowy 100%', '{}', 15),
  ('Napój energetyczny', '{energetyk,energetyki}', 0);

DO $$ DECLARE brak text;
BEGIN
  SELECT string_agg(w.typ, ', ') INTO brak FROM wyszukiwanie_rodzaje w
  WHERE NOT EXISTS (SELECT 1 FROM public.product_types t WHERE t.name = w.typ AND t.is_active);
  IF brak IS NOT NULL THEN RAISE EXCEPTION 'Wyszukiwanie 20261126000100: brak rodzajów: %', brak; END IF;
END $$;

UPDATE public.product_types t SET search_aliases = w.aliasy, search_boost = w.podbicie
FROM wyszukiwanie_rodzaje w WHERE t.name = w.typ;

-- 5. Dopasowanie słów: każde słowo z co najmniej 5 literami może być początkiem dłuższego słowa (jak dotąd ostatnie).
CREATE OR REPLACE FUNCTION public.catalog_search_name_match(p_text text, p_tokens text[])
RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT NOT EXISTS (
    SELECT 1 FROM (
      SELECT t.tok, t.nr, CASE WHEN length(s.rdzen) >= 5 AND s.rdzen <> t.tok THEN s.rdzen END AS rdzen
      FROM unnest(p_tokens) WITH ORDINALITY AS t(tok, nr)
      CROSS JOIN LATERAL (SELECT regexp_replace(t.tok, '(ami|ach|ow|om|em|a|y|i|e|o|u)$', '') AS rdzen) s
    ) t
    WHERE NOT EXISTS (
      SELECT 1 FROM unnest(string_to_array(coalesce(p_text, ''), ' ')) AS w(word)
      WHERE w.word = t.tok
         OR (t.nr = cardinality(p_tokens) AND left(w.word, length(t.tok)) = t.tok AND length(t.tok) * 10 >= length(w.word) * 6)
         OR (length(t.tok) >= 5 AND left(w.word, length(t.tok)) = t.tok AND length(t.tok) * 10 >= length(w.word) * 7)
         OR (t.rdzen IS NOT NULL AND left(w.word, length(t.rdzen)) = t.rdzen AND length(t.rdzen) * 10 >= length(w.word) * 6)));
$$;

CREATE OR REPLACE FUNCTION public.catalog_search_primary(p_text text, p_tokens text[])
RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  WITH w AS (SELECT string_to_array(coalesce(p_text, ''), ' ') AS ws),
  t AS (
    SELECT t.tok, t.nr, CASE WHEN length(s.rdzen) >= 5 AND s.rdzen <> t.tok THEN s.rdzen END AS rdzen
    FROM unnest(p_tokens) WITH ORDINALITY AS t(tok, nr)
    CROSS JOIN LATERAL (SELECT regexp_replace(t.tok, '(ami|ach|ow|om|em|a|y|i|e|o|u)$', '') AS rdzen) s
  )
  SELECT EXISTS (
    SELECT 1 FROM w, t, unnest(w.ws) WITH ORDINALITY AS x(word, i)
    CROSS JOIN LATERAL (SELECT CASE
        WHEN x.word = t.tok THEN ''
        WHEN left(x.word, length(t.tok)) = t.tok AND ((t.nr = cardinality(p_tokens) AND length(t.tok) * 10 >= length(x.word) * 6)
          OR (length(t.tok) >= 5 AND length(t.tok) * 10 >= length(x.word) * 7))
          THEN substr(x.word, length(t.tok) + 1)
        WHEN t.rdzen IS NOT NULL AND left(x.word, length(t.rdzen)) = t.rdzen AND length(t.rdzen) * 10 >= length(x.word) * 6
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

-- 1-4. Wyszukiwanie: synonimy, przykłady w nawiasie niżej, podbicie podstawowych rodzajów, smaki za rodzajami nadrzędnymi.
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
    -- za smakami (1055): 50 tylko przykład w nawiasie;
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
  ), pokazane AS (
    -- rodzaje w wynikach razem ze smakami rodzajów nadrzędnych: ich produkty nie są pokazywane osobno
    SELECT y.id FROM typy y
    WHERE y.parent_id IS NULL OR NOT EXISTS (SELECT 1 FROM typy p WHERE p.id = y.parent_id)
       OR (SELECT p.score FROM typy p WHERE p.id = y.parent_id) < y.score OR y.sieci >= 2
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
    -- s1/s2/fam: miejsce na liście; smak bez własnego, lepszego trafienia stoi za wszystkimi rodzajami nadrzędnymi
    -- (1055 = niżej niż każde trafienie rodzaju nadrzędnego), obok innych smaków swojego rodzaju (fam), popularniejsze wyżej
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
      CASE WHEN p.id IS NOT NULL AND y.score <= p.score THEN 1055 ELSE y.score END,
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

-- 9. Element-rodzaj w wynikach: mediana ceny rodzaju nadrzędnego liczona z tych samych ofert co reszta elementu (zamiast drugiego
-- przejścia po catalog_offers). Wynik bez zmian; wyszukiwarka pokazuje teraz więcej rodzajów nadrzędnych, więc to ją przyspiesza.
CREATE OR REPLACE FUNCTION public.catalog_type_item(p_type_id bigint)
RETURNS jsonb
LANGUAGE sql STABLE SET search_path = '' AS $$
  WITH t AS (SELECT * FROM public.product_types WHERE id = p_type_id),
  o AS MATERIALIZED (
    SELECT c.*, public.unit_price(c.single_price, c.quantity_value, c.quantity_unit) AS unit_price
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
    'subtype_count', (SELECT count(*) FROM public.product_types c WHERE c.parent_id = t.id AND c.is_active),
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

-- 8. Funkcje pomocnicze wyszukiwania: jak pozostałe funkcje katalogu (bez anon).
REVOKE ALL ON FUNCTION public.catalog_search_name_match(text, text[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.catalog_search_primary(text, text[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.catalog_search_prefix(text, text[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.catalog_search_stems(text[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.catalog_search_name_match(text, text[]) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.catalog_search_primary(text, text[]) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.catalog_search_prefix(text, text[]) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.catalog_search_stems(text[]) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.product_types_search_name() FROM PUBLIC, anon, authenticated;

-- 6. Produkty niespożywcze: produkt bazowy bez podkategorii (jak piwo), więc nie występują w katalogu ani w wyszukiwarce.
INSERT INTO public.base_products(category_id, name)
SELECT b.category_id, 'Produkty niespożywcze (poza katalogiem)'
FROM public.base_products b WHERE b.name = 'Piwo (klasyczne / bezalkoholowe 0,0%)'
ON CONFLICT (name) DO NOTHING;

CREATE TEMP TABLE niespozywcze ON COMMIT DROP AS
SELECT p.id FROM public.products p
WHERE p.product_type_id IS NULL AND p.canonical_name ~* (
  '(gillette|nivea men|old spice|garnier|maszynk[a-z]* do golenia|woda po goleniu|barbie|hot wheels|polly pocket|magic box|'
  || 'cillit bang|\majax\M|płyn do usuwania|zakreślacz|łopata wader|kwiat bukiet|^monstera$|szklanka do soku|bulionówka|'
  || '^chlebak|torba na cukierki|maska na usta|figurka domek|figurka tekstylna|czapka mikołaja|mikołaj stojący|pokarm dla ryb|'
  || 'kalendarz przygód|subliming maska|galaretka kąpielowa|aqua gelz|herbitussin|moller''s omega|bruno banani)');

UPDATE public.products p SET base_product_id = (SELECT id FROM public.base_products WHERE name = 'Produkty niespożywcze (poza katalogiem)')
FROM niespozywcze n WHERE n.id = p.id;
UPDATE public.comparison_groups g SET base_product_id = p.base_product_id
FROM public.products p JOIN niespozywcze n ON n.id = p.id
WHERE g.group_key = 'product:' || p.id;

-- 7. Herbata bez ilości: liczba torebek z nazwy („20TB”, „25 tb”, „x20”, „20 piramidek”), poza zestawami w gramach.
CREATE TEMP TABLE herbata_torebki ON COMMIT DROP AS
SELECT p.id, m[1]::numeric AS torebki FROM public.products p
CROSS JOIN LATERAL regexp_match(lower(p.canonical_name), '(?:^|[^0-9,.])([0-9]{1,3})\s*(?:tb|t|torebek|torebki|piramidek|piramid)\M') AS m
WHERE p.quantity_value IS NULL AND lower(p.canonical_name) ~ '\m(herbat[a-z]*|her|herb)\M' AND m[1]::numeric BETWEEN 5 AND 300;

INSERT INTO herbata_torebki
SELECT p.id, m[1]::numeric FROM public.products p
CROSS JOIN LATERAL regexp_match(lower(p.canonical_name), '\mx\s?([0-9]{1,3})$') AS m
WHERE p.quantity_value IS NULL AND lower(p.canonical_name) ~ '\mherbat' AND m[1]::numeric BETWEEN 5 AND 300
  AND NOT EXISTS (SELECT 1 FROM herbata_torebki h WHERE h.id = p.id);

UPDATE public.products p SET quantity_value = h.torebki, quantity_unit = 'szt'
FROM herbata_torebki h WHERE h.id = p.id;

ALTER TABLE public.products DISABLE TRIGGER trg_products_updated_at;
SELECT public.refresh_product_types();
ALTER TABLE public.products ENABLE TRIGGER trg_products_updated_at;

SELECT (SELECT count(*) FROM niespozywcze) AS niespozywcze, (SELECT count(*) FROM herbata_torebki) AS herbata_z_torebkami,
  (SELECT count(*) FROM public.product_types WHERE search_aliases <> '{}') AS rodzaje_z_synonimami;

NOTIFY pgrst, 'reload schema';
