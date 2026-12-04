-- Rodzaje i ceny: poprawki po przeglądzie sensowności rodzajów (30.11.2026).
-- 1. Produkty w złym rodzaju, bo słowo z reguły było w nazwie tylko smakiem, składnikiem albo inną formą produktu
--    (mus i Actimel z cynamonem w „Cynamon”, paprykarz z ryżem w „Ryż biały”, grzanki „o smaku śmietany” w „Śmietana 12%”,
--    chrupki „Groszek owsiany” w „Groszek konserwowy”, herbata Lipton Ice Tea w napojach Ice tea…): korekty od -98790
--    oraz wykluczenia w regułach tych rodzajów i ich smaków (dla przyszłych importów).
-- 2. Rodzaje łączące różne formy produktu: „Flaki” dostają podrodzaje (zupa gotowa / do gotowania); gotowe zupy z „Żurek (instant)”,
--    koncentraty i proszek z „Oranżada”, szejki w proszku z „Napój / jogurt proteinowy” trafiają do właściwych rodzajów.
-- 3. Pusty rodzaj „Guma do żucia (liczona w drażetkach)” jest wyłączony (is_active = false).
-- 4. Stare ceny: cena regularna starsza o co najmniej 60 dni i ponad 2 razy niższa niż potwierdzona cena tego samego produktu
--    w innej sieci (bez cen wyliczonych z promocji) nie jest używana w porównaniu (price_status = 'estymowana').
--    Dotyczy głównie katalogu Biedronki z lutego–marca 2026 (np. kawa Davidoff 4,99 zł, ketchup Tortex 1,49 zł).
--    Funkcja public.mark_stale_offer_prices(); importer wywołuje ją po każdym imporcie (jeśli jest w bazie).

SET statement_timeout = '15min';

-- 4. Stare ceny.
CREATE OR REPLACE FUNCTION public.mark_stale_offer_prices() RETURNS integer
LANGUAGE sql SET search_path = '' AS $$
  WITH stare AS (
    SELECT o.id FROM public.store_offers o
    WHERE o.price_status = 'prawdziwa' AND o.regular_price IS NOT NULL AND o.regular_price_observed_at IS NOT NULL
      AND o.price_source <> 'wyliczona_z_promocji'
      AND o.regular_price < 0.5 * (
        SELECT min(o2.regular_price) FROM public.store_offers o2
        WHERE o2.product_id = o.product_id AND o2.store_id <> o.store_id AND o2.price_status = 'prawdziwa'
          AND o2.price_source <> 'wyliczona_z_promocji'
          AND o2.regular_price_observed_at > o.regular_price_observed_at + interval '60 days')
  ), zmiana AS (
    UPDATE public.store_offers o SET price_status = 'estymowana' FROM stare s WHERE s.id = o.id RETURNING 1
  )
  SELECT count(*)::integer FROM zmiana;
$$;
REVOKE ALL ON FUNCTION public.mark_stale_offer_prices() FROM PUBLIC, anon, authenticated;
COMMENT ON FUNCTION public.mark_stale_offer_prices() IS
  'Cena regularna starsza o >= 60 dni i < 50% potwierdzonej ceny tego samego produktu w innej sieci -> price_status estymowana (poza porównaniem). Wywołuje importer.';

-- 1. Wykluczenia w regułach rodzaju i jego smaków / podrodzajów (tylko reguły zwykłe, nie korekty).
CREATE TEMP TABLE wykluczenia_30(typ text PRIMARY KEY, wzorzec text NOT NULL) ON COMMIT DROP;
INSERT INTO wykluczenia_30 VALUES
  ('Cynamon', '\ymus\y|actimel|kurkuma'),
  ('Ryż biały długoziarnisty', 'paprykarz|sznycel|kotlet|z ryzem'),
  ('Groszek konserwowy', 'owsian|orkisz'),
  ('Kakao ciemne (do pieczenia)', 'kuwertur|krowk'),
  ('Śmietana 12%', 'grzank|smaku'),
  ('Śmietana 18%', 'grzank|smaku'),
  ('Chleb pszenny / mieszany (zwykły)', 'marcepan'),
  ('Jogurt naturalny', 'czek|ritter'),
  ('Buraki czerwone (surowe)', 'bonduelle|kostk'),
  ('Marchew', 'bonduelle'),
  ('Grzyby świeże (boczniaki, shiitake, enoki…)', 'suszon|house of asia'),
  ('Kasza jęczmienna / pęczak', '\yzupa|krupnik'),
  ('Makaron – inne kształty (rigatoni, orzo, gwiazdki…)', 'rosol|pomidorowa|kucharek'),
  ('Mąka orkiszowa', 'tortill|wrap'),
  ('Napój izotoniczny', 'wafel|baton|koncentrat'),
  ('Napój owocowy niegazowany (Tymbark, Kubuś…)', 'koncentrat|napar|\ysusz'),
  ('Orzeszki ziemne w panierce / chrupiącej skorupce', 'owocow|bunny|fruit'),
  ('Paluszki słone', 'z sera|mozzarell|losos|cheesupers'),
  ('Ser Gouda', 'sneco|suszon'),
  ('Suszone pomidory', 'mieszanka przyprawowa'),
  ('Kaczka', 'foie'),
  ('Wołowina (gulasz / pieczeń / udziec)', 'bresaola|dojrzewaj'),
  ('Jabłka (na wagę)', 'polksiez'),
  ('Chipsy z ciecierzycy / warzywne / proteinowe', 'owocow|zabawk'),
  ('Napój / jogurt proteinowy', 'oetker|w proszku'),
  ('Ice tea / napój herbaciany (herbata mrożona)', 'herbata czarna|herbata zielona|herbatka|galaretk'),
  ('Oranżada', 'koncentrat|\ykonc\y|satur|ya soda|\y[0-9]{1,3} ?g\y'),
  ('Żurek (instant / torebka)', 'kielbas|boczk|jemy|profi|szubryt|pudliszki');

DO $$ DECLARE w record; n integer;
BEGIN
  FOR w IN SELECT * FROM wykluczenia_30 LOOP
    UPDATE public.product_type_rules r
    SET exclude_pattern = CASE WHEN r.exclude_pattern IS NULL THEN '(?:' || w.wzorzec || ')' ELSE r.exclude_pattern || '|(?:' || w.wzorzec || ')' END
    FROM public.product_types t
    WHERE t.id = r.product_type_id AND r.priority > 0
      AND (t.name = w.typ AND t.parent_id IS NULL OR t.parent_id = (SELECT id FROM public.product_types WHERE name = w.typ AND parent_id IS NULL))
      AND strpos(coalesce(r.exclude_pattern, ''), '(?:' || w.wzorzec || ')') = 0;
    GET DIAGNOSTICS n = ROW_COUNT;
    IF NOT EXISTS (SELECT 1 FROM public.product_types WHERE name = w.typ AND parent_id IS NULL) THEN
      RAISE EXCEPTION 'Wykluczenie: brak rodzaju %', w.typ; END IF;
  END LOOP;
END $$;

-- 2. „Flaki”: podrodzaje według formy (jak w …20261128000100: reguła podrodzaju tuż przed regułą rodzaju nadrzędnego).
CREATE TEMP TABLE podrodzaje_30b(nadrzedny text, nr integer, slug text, nazwa text, wzorzec text, wykluczenie text,
  PRIMARY KEY (nadrzedny, nr)) ON COMMIT DROP;
INSERT INTO podrodzaje_30b VALUES
  ('Flaki', 1, 'flaki-gotowe', 'Flaki gotowe (zupa: po zamojsku, w rosole)',
    'zamojsk|rosol|\ydan\y|zupa|\ymeal\y|m e a l|pamapol|staropolsk|swojska chata|jadlowiec|culineo|nasze smaki|pudliszki|w sosie', NULL),
  ('Flaki', 2, 'flaki-do-gotowania', 'Flaki do gotowania (surowe, mrożone, krojone)', 'mroz|plat|krojon|gotowan|surow', NULL);

DO $$ DECLARE p record; r record; nad record; nowy bigint; prio integer;
BEGIN
  FOR p IN SELECT * FROM podrodzaje_30b ORDER BY nadrzedny, nr LOOP
    SELECT * INTO nad FROM public.product_types WHERE name = p.nadrzedny AND parent_id IS NULL AND is_active;
    IF nad.id IS NULL THEN RAISE EXCEPTION 'Podrodzaj %: brak rodzaju nadrzędnego %', p.nazwa, p.nadrzedny; END IF;
    IF EXISTS (SELECT 1 FROM public.product_types c WHERE c.parent_id = nad.id AND c.slug NOT IN (SELECT slug FROM podrodzaje_30b)) THEN
      RAISE EXCEPTION 'Rodzaj % ma już smaki — drugi podział nie jest możliwy', nad.name; END IF;
    INSERT INTO public.product_types(slug, name, subcategory_id, unit, g_ml_equal, parent_id, display_order)
    VALUES (p.slug, p.nazwa, nad.subcategory_id, nad.unit, nad.g_ml_equal, nad.id, nad.display_order)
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

-- 1-2. Korekty: priorytety od -98790 (krok 10), przed wszystkimi innymi regułami; produkty bazowe = te, w których dziś są pasujące produkty.
CREATE TEMP TABLE korekty_30b(nr integer PRIMARY KEY, typ text NOT NULL, wzorzec text NOT NULL, wykluczenie text) ON COMMIT DROP;
INSERT INTO korekty_30b VALUES
  (1, 'Mus owocowy w tubce', 'owolovo.*cynamon', NULL),
  (2, 'Jogurt pitny', '^(?=.*actimel).*cynamon', NULL),
  (3, 'Kaszetki / kotlety warzywne', '^(?=.*sznycel)(?=.*wegetar)', NULL),
  (4, 'Płatki wielozbożowe / pełnoziarniste', 'groszek (owsiany|orkiszowy)', NULL),
  (5, 'Czekolada gorzka / deserowa', 'kuwertura', NULL),
  (6, 'Krówki', '^(?=.*krowki).*kakao', NULL),
  (7, 'Bake rolls / grzanki / przekąski chlebowe', '^(?=.*grzank).*smietan', NULL),
  (8, 'Czekolada mleczna nadziewana', '^czek.*\yjog', NULL),
  (9, 'Buraki gotowane', '^(?=.*bonduelle).*burac', NULL),
  (10, 'Marchew gotowana / zasmażana (gotowa)', '^(?=.*bonduelle).*marchew', NULL),
  (11, 'Grzyby suszone (mun, shiitake, leśne)', '^(?=.*house of asia).*grzyby shiitake', NULL),
  (12, 'Zupa gotowa (do podgrzania)', '^(?=.*zupa).*krupnik|^(?=.*zurek).*(kielbas|boczk|jemy ?jemy|profi|szubryt|pudliszki|zupa zurek [0-9]{3})', 'blyskawiczn|instant|amino'),
  (13, 'Zupa / zupka błyskawiczna (instant)', '^(?=.*kucharek).*z makaronem', NULL),
  (14, 'Tortilla pełnoziarnista', '^(?=.*wrap).*orkisz', NULL),
  (15, 'Baton proteinowy', '^(?=.*oshee).*wafel', NULL),
  (16, 'Koncentrat napoju (do rozcieńczania / saturatora)', '^(?=.*(oshee|tymbark)).*koncentrat|^(?=.*oranz).*(koncentrat|\ykonc\y|satur|ya soda)', NULL),
  (17, 'Susz na kompot', 'napar.*kompot', NULL),
  (18, 'Owoce suszone / liofilizowane (chipsy owocowe)', 'bunny ninja fruit|^(?=.*bob snail).*przekask', NULL),
  (19, 'Przekąska słodko-słona / inne', 'cheesupers|^(?=.*sneco).*ser', NULL),
  (20, 'Suszone mięso / ryba (jerky)', 'paluszki z lososiem', NULL),
  (21, 'Przyprawa – mieszanka (do mięs, ciast, kuchnie świata…)', 'mieszanka przyprawowa suszone pomidory', NULL),
  (22, 'Szynka surowa dojrzewająca (serrano / parmeńska)', 'bresaola', NULL),
  (23, 'Drożdżówka', 'polksiezyc z jablk', NULL),
  (24, 'Shake w proszku (Mokate)', '^(?=.*shake).*oetker', NULL),
  (25, 'Herbata czarna aromatyzowana', '^(?=.*ice tea).*herbata czarna', NULL),
  (26, 'Herbata zielona', '^(?=.*ice tea).*herbata zielona', NULL),
  (27, 'Herbata owocowa', '^(?=.*ice tea).*herbatka owocowa', NULL),
  (28, 'Galaretka (w proszku)', '^(?=.*galaretka).*ice tea', NULL),
  (29, 'Napój w proszku (oranżada, lemoniada)', '^(?=.*(oranz|hellena)).*\y[0-9]{1,3} ?g\y', NULL);

DO $$ DECLARE k record; bazy text[]; prio integer := -98790; typ_id bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM public.product_type_rules WHERE priority BETWEEN -98790 AND -98500) THEN
    RAISE EXCEPTION 'Priorytety korekt -98790…-98500 są już zajęte'; END IF;
  FOR k IN SELECT * FROM korekty_30b ORDER BY nr LOOP
    SELECT id INTO typ_id FROM public.product_types WHERE name = k.typ AND is_active ORDER BY parent_id NULLS FIRST, id LIMIT 1;
    IF typ_id IS NULL THEN RAISE EXCEPTION 'Korekta %: brak rodzaju %', k.nr, k.typ; END IF;
    SELECT array_agg(DISTINCT b.name ORDER BY b.name) INTO bazy FROM public.products p JOIN public.base_products b ON b.id = p.base_product_id
    WHERE b.subcategory_id IS NOT NULL AND public.catalog_search_norm(p.canonical_name) ~ k.wzorzec
      AND (k.wykluczenie IS NULL OR public.catalog_search_norm(p.canonical_name) !~ k.wykluczenie);
    IF bazy IS NULL THEN CONTINUE; END IF;   -- w tej bazie nie ma takich produktów (np. pusta baza testowa)
    INSERT INTO public.product_type_rules(product_type_id, priority, base_product_names, include_pattern, exclude_pattern, note)
    VALUES (typ_id, prio, bazy[1:50], k.wzorzec, k.wykluczenie, 'korekta');
    prio := prio + 10;
  END LOOP;
END $$;

-- 3. Pusty rodzaj bez produktów, ulubionych i pozycji list.
UPDATE public.product_types t SET is_active = false
WHERE t.name = 'Guma do żucia (liczona w drażetkach)' AND t.is_active
  AND NOT EXISTS (SELECT 1 FROM public.products p WHERE p.product_type_id = t.id)
  AND NOT EXISTS (SELECT 1 FROM public.favorite_types f WHERE f.product_type_id = t.id)
  AND NOT EXISTS (SELECT 1 FROM public.shopping_list_items i WHERE i.product_type_id = t.id);

ALTER TABLE public.products DISABLE TRIGGER trg_products_updated_at;
SELECT public.refresh_product_types();
ALTER TABLE public.products ENABLE TRIGGER trg_products_updated_at;

SELECT public.mark_stale_offer_prices() AS stare_ceny_poza_porownaniem,
  (SELECT count(*) FROM public.product_type_rules WHERE note = 'korekta' AND priority BETWEEN -98790 AND -98500) AS nowe_korekty,
  (SELECT count(*) FROM public.products x JOIN public.product_types c ON c.id = x.product_type_id
   WHERE c.slug IN ('flaki-gotowe', 'flaki-do-gotowania')) AS flaki_w_podrodzajach;

NOTIFY pgrst, 'reload schema';
