-- Produkty niespożywcze poza katalogiem (30.11.2026), uzupełnienie migracji 20261126000100 (punkt 6).
-- Źródła wrzucają część produktów niespożywczych do kategorii spożywczych (maszynki do golenia w wędlinach, kosmetyki w olejach,
-- chlebak w pieczywie, zabawki w owocach, bukiety goździków). Importer od 30.11.2026 pomija je („niespozywcza_nazwa”,
-- niespozywczaNazwa w scripts/import/slownik.mjs), ale nie zmienia produktu bazowego już zapisanych. Ta migracja przenosi zapisane
-- do produktu bazowego „Produkty niespożywcze (poza katalogiem)” bez podkategorii, więc znikają z katalogu i wyszukiwarki
-- (rodzaj liczy na nowo wyzwalacz). Wzorce są te same co w importerze, zapisane bez polskich znaków (catalog_search_norm).

SET statement_timeout = '15min';

INSERT INTO public.base_products(category_id, name)
SELECT b.category_id, 'Produkty niespożywcze (poza katalogiem)'
FROM public.base_products b WHERE b.name = 'Piwo (klasyczne / bezalkoholowe 0,0%)'
ON CONFLICT (name) DO NOTHING;

CREATE TEMP TABLE niespozywcze_30 ON COMMIT DROP AS
SELECT p.id, p.canonical_name FROM public.products p
JOIN public.base_products b ON b.id = p.base_product_id AND b.subcategory_id IS NOT NULL
CROSS JOIN LATERAL (SELECT public.catalog_search_norm(p.canonical_name) AS n) x
WHERE x.n ~ ('\y(gillette|wilkinson|polsilver|bic|golen[a-z]*|zyletk[a-z]*|maszynk[a-z]* (jednorazow[a-z]*|do golenia)'
    || '|wklad[a-z]* (wymienn[a-z]*|do maszynki)|ostrza wymienne|nivea|garnier|bielenda|pantene|gliss|wella|old spice|hiskin'
    || '|slim extreme|platki (pod oczy|na tkaninie|redukujace)|maska (upiekszajaca|na usta|do twarzy|do wlosow)|lakier do wlosow'
    || '|akcesoriami do wlosow|tonik (dla cery|do twarzy|w mgielce|zwezajacy|matujacy|przeciw[a-z]*)|wkladki higieniczne|podpaski'
    || '|recznik|plyn do (zmiekczania|usuwania)|plyn uniwersalny|cillit bang|ajax|silan|spray zero|pop reveal|polly pocket'
    || '|littlest pet shop|my little pony|jurassic world|magic box|monster truck[a-z]*|lalka|minifigurk[a-z]*'
    || '|figurka (podstawowa|kolekcjonerska|tekstylna|led|domek|z akcesoriami)|zestaw do zabawy|kalendarz przygod'
    || '|kalendarz adwentowy (z akcesoriami|z ludzikami|hiskin|pokemon)|choinka led|czapka mikolaja|mikolaj stojacy|dynia ozdobna'
    || '|bukiet gozdzik[a-z]*|gozdziki bukiet|kwiat (bukiet|kompozycja)|monstera|szklanka do|bulionowka|chlebak|torba na cukierki'
    || '|pokarm dla ryb|herbitussin|moller s|zakreslacz|wader|aqua gelz|galaretka kapielowa|bruno banani)\y')
   -- marki zabawek: tylko bez słowa o jedzeniu i bez gramatury („DESER MONTE BARBIE/HOT WHEELS 125 G” zostaje)
   OR (x.n ~ '\y(hot wheels|barbie|minecraft|pokemon|psi patrol|paw patrol|funko|figurka|figurki)\y'
       AND x.n !~ ('\y(sok|napoj|nap|deser|lody|jogurt|makaron|platki|ciast[a-z]*|kakao|dzem[a-z]*|zelki|lizak[a-z]*|posypka|lukier'
         || '|syrop|mus|ser|kanapka|babeczk[a-z]*|czekolad[a-z]*|cukierk[a-z]*|krowk[a-z]*|baton[a-z]*|pralin[a-z]*|pomarancze'
         || '|mandarynki|herbat[a-z]*|kawa|karm|nadz|mikolaj[a-z]*|zajac|renifer|elf|bunny|kinder|goplana|milka|wedel|lindt|merci'
         || '|deliss|inco|wolnosc|zozole|magnetic|mieszko)\y|[0-9] ?(g|kg|ml|l)\y'));

ALTER TABLE public.products DISABLE TRIGGER trg_products_updated_at;
UPDATE public.products p SET base_product_id = (SELECT id FROM public.base_products WHERE name = 'Produkty niespożywcze (poza katalogiem)')
FROM niespozywcze_30 n WHERE n.id = p.id;
ALTER TABLE public.products ENABLE TRIGGER trg_products_updated_at;
UPDATE public.comparison_groups g SET base_product_id = p.base_product_id
FROM public.products p JOIN niespozywcze_30 n ON n.id = p.id
WHERE g.group_key = 'product:' || p.id;

SELECT count(*) AS przeniesione_do_niespozywczych, string_agg(left(canonical_name, 60), ' | ' ORDER BY canonical_name) AS przyklady
FROM (SELECT * FROM niespozywcze_30 ORDER BY canonical_name LIMIT 30) x;

NOTIFY pgrst, 'reload schema';
