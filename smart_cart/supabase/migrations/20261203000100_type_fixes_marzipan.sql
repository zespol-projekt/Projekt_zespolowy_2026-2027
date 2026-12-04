-- Rodzaje: poprawki ze zgłoszenia z 3.12.2026 i z przeglądu produktów dodanych importem z 3.12.2026.
-- 1. Nowy rodzaj „Marcepan / chlebek marcepanowy” (chlebki marcepanowe były bez rodzaju albo w „Owoce / orzechy w czekoladzie”,
--    marcepanki w „Karmelki / cukierki twarde”).
-- 2. Wafelki Nutella B-ready były w „Krem czekoladowo-orzechowy (Nutella)” (produkt bazowy z nazwy „Nutella”): korekta do wafelków
--    i wykluczenie „wafel|bready” w regułach kremu.
-- 3. Korekty produktów z gazetek bez rodzaju: „Mamut Bułka wrocławska tarta” (bułka tarta), cynamonki / warkocz / ślimak cynamonowy
--    (drożdżówka, były w przyprawach), mini bułki do burgerów, mieszanka ciastek kruchych, pomidory i bataty na wagę,
--    kukurydza „gold”, makaron łazanki, olej „3 ziarna”.
-- 4. Niespożywcze z gazetek (bokserki, dziadek do orzechów) do „Produkty niespożywcze (poza katalogiem)”; importer pomija je od 3.12.2026.
-- Chleb bezglutenowy Balviten („…BALVITEN25”) i „CHLEB FITNESS STYLE … 360/39” nie mają ilości w uciętej nazwie z półki, więc nie
-- pasowały do rodzaju liczonego w gramach; poprawia to importer (ilość z pełnej nazwy wpisu kodyzbiedry) przy następnym imporcie.

SET statement_timeout = '15min';

-- 4. Niespożywcze (jak w …20261130000200).
CREATE TEMP TABLE niespozywcze_03 ON COMMIT DROP AS
SELECT p.id FROM public.products p
JOIN public.base_products b ON b.id = p.base_product_id AND b.subcategory_id IS NOT NULL
WHERE public.catalog_search_norm(p.canonical_name) ~ '\y(bokserk[a-z]*|dziad[a-z]* do orzechow)\y';
ALTER TABLE public.products DISABLE TRIGGER trg_products_updated_at;
UPDATE public.products p SET base_product_id = (SELECT id FROM public.base_products WHERE name = 'Produkty niespożywcze (poza katalogiem)')
FROM niespozywcze_03 n WHERE n.id = p.id AND EXISTS (SELECT 1 FROM public.base_products WHERE name = 'Produkty niespożywcze (poza katalogiem)');
ALTER TABLE public.products ENABLE TRIGGER trg_products_updated_at;
UPDATE public.comparison_groups g SET base_product_id = p.base_product_id
FROM public.products p JOIN niespozywcze_03 n ON n.id = p.id
WHERE g.group_key = 'product:' || p.id;

-- 1. Nowy rodzaj nadrzędny (reguła: korekta niżej).
INSERT INTO public.product_types(slug, name, subcategory_id, unit, g_ml_equal, display_order, search_aliases)
SELECT 'marcepan', 'Marcepan / chlebek marcepanowy', t.subcategory_id, 'g', t.g_ml_equal, t.display_order,
  ARRAY['marcepan', 'chlebek marcepanowy', 'marcepanki']
FROM public.product_types t WHERE t.name = 'Owoce / orzechy w czekoladzie' AND t.parent_id IS NULL
ON CONFLICT (slug) DO NOTHING;

-- 2. Wykluczenia w regułach rodzaju i jego smaków (tylko reguły zwykłe, nie korekty).
CREATE TEMP TABLE wykluczenia_03(typ text PRIMARY KEY, wzorzec text NOT NULL) ON COMMIT DROP;
INSERT INTO wykluczenia_03 VALUES
  ('Krem czekoladowo-orzechowy (Nutella)', 'wafel|bready'),
  ('Owoce / orzechy w czekoladzie', 'marcepan'),
  ('Karmelki / cukierki twarde', 'marcepan');

DO $$ DECLARE w record;
BEGIN
  FOR w IN SELECT * FROM wykluczenia_03 LOOP
    IF NOT EXISTS (SELECT 1 FROM public.product_types WHERE name = w.typ AND parent_id IS NULL) THEN
      RAISE EXCEPTION 'Wykluczenie: brak rodzaju %', w.typ; END IF;
    UPDATE public.product_type_rules r
    SET exclude_pattern = CASE WHEN r.exclude_pattern IS NULL THEN '(?:' || w.wzorzec || ')' ELSE r.exclude_pattern || '|(?:' || w.wzorzec || ')' END
    FROM public.product_types t
    WHERE t.id = r.product_type_id AND r.priority > 0
      AND (t.name = w.typ AND t.parent_id IS NULL OR t.parent_id = (SELECT id FROM public.product_types WHERE name = w.typ AND parent_id IS NULL))
      AND strpos(coalesce(r.exclude_pattern, ''), '(?:' || w.wzorzec || ')') = 0;
  END LOOP;
END $$;

-- 3. Korekty: priorytety od -98490 (krok 10); produkty bazowe = te, w których dziś są pasujące produkty.
CREATE TEMP TABLE korekty_03(nr integer PRIMARY KEY, typ text NOT NULL, wzorzec text NOT NULL, wykluczenie text) ON COMMIT DROP;
INSERT INTO korekty_03 VALUES
  (1, 'Marcepan / chlebek marcepanowy', 'chlebek marcepan|^marcepan|marcepanki', 'kawa|baton|czekolada|nadzieniem marcepan'),
  (2, 'Wafelek / baton waflowy w czekoladzie (Prince Polo, Grześki, KitKat…)', '^(?=.*nutella).*(wafel|bready)', NULL),
  (3, 'Bułka tarta', '\ybulka\y.*\ytarta\y', NULL),
  (4, 'Drożdżówka', 'cynamonki|warkocz cynamon|slimak cynamon', 'zestaw|przypraw|herbat|ciasto \+'),
  (5, 'Bułki do hamburgerów', '^buleczki burger', NULL),
  (6, 'Herbatniki / ciastka maślane', '^mieszanka ciastek kruchych', NULL),
  (7, 'Pomidory (czerwone)', '^pomidory?$', NULL),
  (8, 'Bataty', '^bataty', 'frytk|chips'),
  (9, 'Kukurydza konserwowa', '^kukurydza gold', NULL),
  (10, 'Makaron – inne kształty (rigatoni, orzo, gwiazdki…)', '^makaron lazanki', NULL),
  (11, 'Olej sezamowy / z pestek winogron / inne', '^olej 3 ziarna', NULL);

DO $$ DECLARE k record; bazy text[]; prio integer := -98490; typ_id bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM public.product_type_rules WHERE priority BETWEEN -98490 AND -98300) THEN
    RAISE EXCEPTION 'Priorytety korekt -98490…-98300 są już zajęte'; END IF;
  FOR k IN SELECT * FROM korekty_03 ORDER BY nr LOOP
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

ALTER TABLE public.products DISABLE TRIGGER trg_products_updated_at;
SELECT public.refresh_product_types();
ALTER TABLE public.products ENABLE TRIGGER trg_products_updated_at;

SELECT (SELECT count(*) FROM niespozywcze_03) AS przeniesione_do_niespozywczych,
  (SELECT count(*) FROM public.product_type_rules WHERE note = 'korekta' AND priority BETWEEN -98490 AND -98300) AS nowe_korekty,
  (SELECT count(*) FROM public.products x JOIN public.product_types c ON c.id = x.product_type_id WHERE c.slug = 'marcepan') AS marcepan;

NOTIFY pgrst, 'reload schema';
