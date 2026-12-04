-- Poprawki rodzajów i stare ceny (migracja 20261130000300): podrodzaje „Flaki”, wykluczenia w regułach (żurek gotowy,
-- koncentrat oranżady; „!X” = rodzaj inny niż X), wyłączona guma w drażetkach, mark_stale_offer_prices(). Dane są wycofywane.
BEGIN;
INSERT INTO public.stores(slug, name) VALUES ('biedronka', 'Biedronka'), ('carrefour', 'Carrefour'), ('dino', 'Dino')
ON CONFLICT (slug) DO NOTHING;
-- produkty bazowe z reguł (w pustej bazie testowej ich nie ma)
INSERT INTO public.base_products(category_id, subcategory_id, name)
SELECT s.category_id, s.id, v.n FROM public.catalog_subcategories s
CROSS JOIN (VALUES ('Fasolka po bretońsku / Gołąbki / Flaki / Dania w słoiku'), ('Żurek / Barszcz biały (w butelce / zakwas / torebce)'),
  ('Napój gazowany owocowy (Fanta / Sprite / Mirinda / 7Up / Tonik)')) v(n)
WHERE s.slug = 'nabial-mleko' ON CONFLICT (name) DO NOTHING;

-- Rodzaje i reguły.
DO $$ DECLARE
  f text := 'SELECT t.name FROM public.product_types t WHERE t.id = public.product_type_match($1, (SELECT id FROM public.base_products WHERE name = $2), $3, $4)';
  x text;
BEGIN
  FOR x IN SELECT unnest(ARRAY[
    'Pamapol Flaki wołowe po zamojsku 500 g|Fasolka po bretońsku / Gołąbki / Flaki / Dania w słoiku|g|500|Flaki gotowe (zupa: po zamojsku, w rosole)',
    'Flaki wołowe krojone mrożone 1 kg|Fasolka po bretońsku / Gołąbki / Flaki / Dania w słoiku|g|1000|Flaki do gotowania (surowe, mrożone, krojone)',
    'Flaki wołowe 500 g|Fasolka po bretońsku / Gołąbki / Flaki / Dania w słoiku|g|500|Flaki',
    'Winiary Żurek instant 49 g|Żurek / Barszcz biały (w butelce / zakwas / torebce)|g|49|Żurek (instant / torebka)',
    'Pudliszki Zupa żurek z kiełbasą i boczkiem 440 g|Żurek / Barszcz biały (w butelce / zakwas / torebce)|g|440|!Żurek (instant / torebka)',
    'Oranżada czerwona 1,25 l|Napój gazowany owocowy (Fanta / Sprite / Mirinda / 7Up / Tonik)|ml|1250|Oranżada',
    'Oranżada koncentrat 500 ml|Napój gazowany owocowy (Fanta / Sprite / Mirinda / 7Up / Tonik)|ml|500|!Oranżada']) LOOP
    DECLARE c text[] := string_to_array(x, '|'); wynik text;
    BEGIN
      EXECUTE f INTO wynik USING c[1], c[2], c[3], c[4]::numeric;
      IF (left(c[5], 1) = '!' AND wynik IS NOT DISTINCT FROM substr(c[5], 2)) OR (left(c[5], 1) <> '!' AND wynik IS DISTINCT FROM c[5]) THEN RAISE EXCEPTION 'Rodzaj „%”: % (oczekiwano %)', c[1], wynik, c[5]; END IF;
    END;
  END LOOP;
  IF (SELECT count(*) FROM public.product_types c JOIN public.product_types p ON p.id = c.parent_id
      WHERE p.name = 'Flaki' AND c.slug IN ('flaki-gotowe', 'flaki-do-gotowania') AND c.unit = p.unit AND c.is_active) <> 2 THEN
    RAISE EXCEPTION 'Podrodzaje Flaki'; END IF;
  IF EXISTS (SELECT 1 FROM public.product_types WHERE name = 'Guma do żucia (liczona w drażetkach)' AND is_active) THEN
    RAISE EXCEPTION 'Pusty rodzaj gumy w drażetkach powinien być wyłączony'; END IF;
END $$;

-- Stare ceny: oferta Biedronki z lutego 4,99 zł przy 19,99 zł w Carrefour z listopada -> estymowana;
-- świeża tania cena, cena wyliczona z promocji i różnica < 2x zostają.
INSERT INTO public.base_products(id, category_id, subcategory_id, name)
SELECT 99501, s.category_id, s.id, 'Kawa Test Stare Ceny' FROM public.catalog_subcategories s WHERE s.slug = 'nabial-mleko';
INSERT INTO public.products(id, product_key, base_product_id, canonical_name, quantity_value, quantity_unit, sale_mode) VALUES
  (99511, 'stare:1', 99501, 'Kawa Stara Cena 500 g', 500, 'g', 'package'),
  (99512, 'stare:2', 99501, 'Kawa Świeża Tania 500 g', 500, 'g', 'package'),
  (99513, 'stare:3', 99501, 'Kawa Z Promocji 500 g', 500, 'g', 'package'),
  (99514, 'stare:4', 99501, 'Kawa Mała Różnica 500 g', 500, 'g', 'package');
INSERT INTO public.store_offers(offer_key, store_id, product_id, store_product_name, regular_price, price_status, price_source, regular_price_observed_at)
SELECT 'stare:' || v.k, (SELECT id FROM public.stores WHERE slug = v.sklep), v.p, 'x', v.cena, 'prawdziwa', v.zrodlo, v.kiedy::timestamptz
FROM (VALUES
  ('1b', 'biedronka', 99511, 4.99, 'kodyzbiedry', '2026-02-10'), ('1c', 'carrefour', 99511, 19.99, 'tanszykoszyk', '2026-11-28'),
  ('2b', 'biedronka', 99512, 4.99, 'kodyzbiedry', '2026-11-20'), ('2c', 'carrefour', 99512, 19.99, 'tanszykoszyk', '2026-11-28'),
  ('3b', 'biedronka', 99513, 4.99, 'kodyzbiedry', '2026-02-10'), ('3c', 'carrefour', 99513, 19.99, 'wyliczona_z_promocji', '2026-11-28'),
  ('4b', 'biedronka', 99514, 12.99, 'kodyzbiedry', '2026-02-10'), ('4c', 'dino', 99514, 19.99, 'tanszykoszyk', '2026-11-28')
) v(k, sklep, p, cena, zrodlo, kiedy);
DO $$ DECLARE n integer; ceny_przed bigint; BEGIN
  ceny_przed := (SELECT count(*) FROM public.price_history);
  n := public.mark_stale_offer_prices();
  IF n <> 1 OR (SELECT string_agg(offer_key, ',' ORDER BY offer_key) FROM public.store_offers
                WHERE offer_key LIKE 'stare:%' AND price_status = 'estymowana') IS DISTINCT FROM 'stare:1b' THEN
    RAISE EXCEPTION 'mark_stale_offer_prices: % oznaczonych', n; END IF;
  IF public.mark_stale_offer_prices() <> 0 THEN RAISE EXCEPTION 'mark_stale_offer_prices: drugie wywołanie powinno dać 0'; END IF;
  IF (SELECT count(*) FROM public.price_history) <> ceny_przed THEN RAISE EXCEPTION 'Zmiana statusu nie powinna dopisywać historii cen'; END IF;
  IF has_function_privilege('anon', 'public.mark_stale_offer_prices()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.mark_stale_offer_prices()', 'EXECUTE') THEN
    RAISE EXCEPTION 'mark_stale_offer_prices nie może być dostępna dla klientów'; END IF;
END $$;
ROLLBACK;
