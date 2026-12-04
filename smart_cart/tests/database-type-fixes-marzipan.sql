-- Rodzaje (migracja 20261203000100): nowy rodzaj „Marcepan / chlebek marcepanowy”, wafelki Nutella B-ready poza kremem
-- („!X” = rodzaj inny niż X). Korekty powstają tylko przy pasujących produktach, więc w pustej bazie testowej ich nie ma. Dane są wycofywane.
BEGIN;
INSERT INTO public.base_products(category_id, subcategory_id, name)
SELECT s.category_id, s.id, 'Krem czekoladowo-orzechowy (np. Nutella)' FROM public.catalog_subcategories s
WHERE s.slug = 'nabial-mleko' ON CONFLICT (name) DO NOTHING;

DO $$ DECLARE
  f text := 'SELECT t.name FROM public.product_types t WHERE t.id = public.product_type_match($1, (SELECT id FROM public.base_products WHERE name = $2), $3, $4)';
  x text;
BEGIN
  FOR x IN SELECT unnest(ARRAY[
    'Nutella Krem do smarowania z orzechami laskowymi i kakao 350 g|Krem czekoladowo-orzechowy (np. Nutella)|g|350|Krem czekoladowo-orzechowy (Nutella)',
    'WAFELEK NUTELLA BREADY 44 g|Krem czekoladowo-orzechowy (np. Nutella)|g|44|!Krem czekoladowo-orzechowy (Nutella)']) LOOP
    DECLARE c text[] := string_to_array(x, '|'); wynik text;
    BEGIN
      EXECUTE f INTO wynik USING c[1], c[2], c[3], c[4]::numeric;
      IF (left(c[5], 1) = '!' AND wynik IS NOT DISTINCT FROM substr(c[5], 2)) OR (left(c[5], 1) <> '!' AND wynik IS DISTINCT FROM c[5]) THEN
        RAISE EXCEPTION 'Rodzaj „%”: % (oczekiwano %)', c[1], wynik, c[5]; END IF;
    END;
  END LOOP;
  IF NOT EXISTS (SELECT 1 FROM public.product_types t JOIN public.product_types o ON o.subcategory_id = t.subcategory_id
                 WHERE t.slug = 'marcepan' AND t.name = 'Marcepan / chlebek marcepanowy' AND t.unit = 'g' AND t.is_active
                   AND t.parent_id IS NULL AND 'chlebek marcepanowy' = ANY (t.search_aliases) AND o.name = 'Owoce / orzechy w czekoladzie') THEN
    RAISE EXCEPTION 'Rodzaj marcepanu z migracji'; END IF;
END $$;
ROLLBACK;
