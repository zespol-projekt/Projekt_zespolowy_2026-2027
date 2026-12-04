# API katalogu v1 (dla aplikacji)

Stan: 21 listopada 2026. Migracja `supabase/migrations/20261122000100_catalog_api.sql`. Testy: `tests/database-catalog-api.sql`.

Nowe funkcje **uzupełniają** obecne API. Bez zmian zostają: `rpc/search_product_groups`, widok `catalog_offers`, `rpc/add_shopping_item`, `rpc/compare_basket`, listy i ulubione. Obecne ekrany działają dalej; nowe ekrany (drzewo kategorii, wyniki z liczbami, karta produktu) korzystają z funkcji poniżej.

## Wywołanie

Jak pozostałe RPC w `src/features/catalog/api.ts` (`createDataClient`): `POST <EXPO_PUBLIC_SUPABASE_URL>/rest/v1/rpc/<funkcja>`, nagłówki `apikey` (klucz publiczny) i `Authorization: Bearer <token sesji>`, ciało JSON z parametrami. Każda funkcja zwraca **jeden obiekt JSON** z polem `version: 1`.

```ts
tree: (signal: AbortSignal) => call<CatalogTree>('rpc/catalog_tree', { method: 'POST', body: {}, signal }),
branch: (slug: string, offset: number, signal: AbortSignal) => call<CatalogPage>('rpc/catalog_branch', { method: 'POST', body: { p_subcategory: slug, p_limit: 30, p_offset: offset }, signal }),
search: (query: string, offset: number, signal: AbortSignal) => call<CatalogSearch>('rpc/catalog_search', { method: 'POST', body: { p_query: query, p_limit: 30, p_offset: offset }, signal }),
group: (id: number, signal: AbortSignal) => call<CatalogGroup>('rpc/catalog_group', { method: 'POST', body: { p_group_id: id }, signal }),
product: (id: number, signal: AbortSignal) => call<CatalogProduct>('rpc/catalog_product', { method: 'POST', body: { p_product_id: id }, signal }),
```

| Funkcja | Parametry | Zwraca |
|---|---|---|
| `catalog_tree` | — | kategorie w ustalonej kolejności, każda z podkategoriami (`children`) |
| `catalog_branch` | `p_subcategory` (slug), `p_limit` 1–100 (domyślnie 30), `p_offset` ≥ 0 | grupy i produkty podkategorii, strona wyników |
| `catalog_search` | `p_query`, `p_limit`, `p_offset` | grupy i produkty pasujące do zapytania, strona wyników |
| `catalog_group` | `p_group_id` | grupa z wszystkimi produktami i ich ofertami w sieciach |
| `catalog_product` | `p_product_id` | produkt, jego grupa, ścieżka, oferty i ostatnie zmiany cen |

## Pojęcia

- **Kategoria → podkategoria → element.** Element to **grupa zamienników** (`kind: "group"`, np. „Mleko UHT 3,2% · z laktozą” — różne marki i opakowania o tych samych cechach) albo **pojedynczy produkt** (`kind: "product"` — produkt bez zamienników, np. jeszcze nieuporządkowany).
- Oba rodzaje mają `group_id` — to on idzie do `add_shopping_item` (`p_group_id`), ulubionych i `compare_basket`. Dla `kind: "product"` pole `product_id` wskazuje ten produkt; konkretny produkt na liście to `p_selected_product_id`.
- `verification_status` podkategorii: `reviewed` — grupy sprawdzone (dziś: Nabiał → Mleko), `in_progress`, `preliminary` — dane wstępne (automatyczne). Warto to pokazać w UI, np. „dane wstępne”.
- Produkty bazowe bez podkategorii (np. piwo) nie występują w żadnej funkcji.

## Ceny — znaczenie pól

| Pole | Znaczenie |
|---|---|
| `regular_price` | cena regularna **za 1 opakowanie** (dla produktów luzem: za `package.quantity`, zwykle 1000 g) |
| `regular_price_status` | `prawdziwa` — potwierdzona w źródle; `brak` — brak ceny regularnej; `estymowana` — szacunek albo stara cena odbiegająca od cen w innych sieciach (nie jest używana w porównaniu) |
| `regular_price_observed_at` | data ceny ze źródła: antonka i tanszykoszyk — dzień obserwacji; kodyzbiedry (Biedronka) — data aktualizacji wpisu w katalogu źródła, a bez niej data dodania wpisu, więc cena może mieć kilka miesięcy; `wyliczona_z_promocji` — dzień obserwacji promocji, z której ją wyliczono; `null` — nieznana |
| `price_source` | źródło ceny regularnej: `antonka`, `antonka_historia`, `tanszykoszyk`, `kodyzbiedry` albo `wyliczona_z_promocji` — cena regularna **wyliczona z ceny promocyjnej** (od 23.11.2026; status `prawdziwa`, liczy się w porównaniu; warto ją podpisać w UI, np. „cena wyliczona z promocji”) |
| `promotion` | promocja ze źródła albo `null`: cena, typ, warunek, okres, zasięg, reguła; `applies_today: true` — promocja jest **naliczana automatycznie dziś** (porównanie koszyka ją uwzględnia); `false` — tylko informacja (niepotwierdzona, wygasła, złożony warunek) |
| `requires_card`, `requires_activation` | warunki promocji do pokazania w UI (karta / aktywacja kuponu) |
| `price_today` | cena **1 opakowania dziś**: niższa z regularnej `prawdziwa` i promocji naliczanej dziś; `null` — dziś brak ceny |
| `price_today_basis` | `regular` / `promotion` / `null` |
| `unit_price_today` + `unit_price_per` | `price_today` przeliczona na **1 kg / 1 l / 1 szt** |
| `price_from` (element) | **najniższa cena jednostkowa** wśród ofert elementu: `unit_price` + `unit_price_per`, a także cena i rozmiar opakowania, sieć i `offer_id` tej oferty; `null` — żadna oferta nie ma dziś ceny |

„Od X zł” pokazujemy jako **„od 2,99 zł/l”** (`price_from.unit_price` + `unit_price_per`). Nie porównujemy cen opakowań o różnych rozmiarach. Promocje wielosztukowe (np. „przy zakupie 3”) nie obniżają `price_today` jednej sztuki — liczy je `compare_basket` dla zadanej ilości.

## Liczby i paginacja

- `product_count` — liczba **różnych produktów** elementu; `offer_count` — liczba ofert sieci; `store_count` — w ilu sieciach jest oferta; `stores_with_price_today` — w ilu sieciach jest dziś cena. Wszystkie liczone z **wszystkich** ofert, nie ze strony wyników.
- `total` — liczba wszystkich wyników zapytania/gałęzi; `limit` i `offset` — zastosowane (limit ograniczony do 1–100). Następna strona: `offset + limit < total`. Strona poza końcem: `items: []` z tym samym `total`.
- Kolejność w gałęzi: najpierw grupy, potem pojedyncze produkty, alfabetycznie. W wyszukiwaniu: najpierw dokładne i zaczynające się od zapytania nazwy grup, grupy przed pojedynczymi produktami, przy równym dopasowaniu większe grupy (więcej produktów) wyżej, potem alfabetycznie.

## Wyszukiwanie

Reguły (od migracji `20261123000100_search_and_basket_fixes.sql`):

- Wszystkie słowa zapytania muszą wystąpić **w jednym produkcie** elementu: w tekście „nazwa grupy + nazwa tego produktu”. Słowa z dwóch różnych produktów grupy nie są łączone.
- W **grupach zamienników** (`kind: "group"`) nazwa produktu bazowego nie jest przeszukiwana: cechy opisuje nazwa grupy. W pojedynczych produktach (`kind: "product"`) jest: „ser gouda” znajduje „Gouda plastry”, której produktem bazowym jest „Ser żółty”.
- Słowa wpisane w całości muszą być **całymi wyrazami**, a ostatnie słowo (jeszcze wpisywane) **początkiem wyrazu**. „bez gouda” nie trafia w „bezglutenowa”, „łaci” trafia w „Łaciate”, „mlek uht” nic nie znajduje.
- Nazwy ofert w sieciach (`store_product_name`) nie są przeszukiwane.

Bez znaczenia są wielkość liter, polskie znaki (`łaciate` = `ŁACIATE` = `laciate`) i zapis procentów (`3,2%` = `3.2%` = `3,2 %`). Puste zapytanie → `total: 0`. Pole `query` zwraca znormalizowane zapytanie (do debugowania). Czas odpowiedzi (zmierzony na wspólnej bazie, ~11,5 tys. produktów, z połączeniem): wyszukiwanie ok. 0,15–0,2 s, gałąź ok. 0,1 s, drzewo ok. 0,3 s. Warto opóźnić wyszukiwanie o ~300 ms od ostatniego wpisanego znaku i przerywać poprzednie zapytanie (`AbortSignal`).

## Koszyk: źródło ceny w `compare_basket`

Od migracji `20261123000100_search_and_basket_fixes.sql` każdy wybór `stores[].items[].picks[]` (oraz `alternative.picks[]`) ma pole `price_source`: to samo źródło co w `catalog_offers` i w ofertach katalogu. `observed_at` to `regular_price_observed_at` oferty i dotyczy ceny regularnej, także gdy naliczono promocję. Podpis jak w katalogu: `price_source: "wyliczona_z_promocji"` → „Cena wyliczona z promocji”; `"kodyzbiedry"` albo `observed_at: null` → „Data ceny nieznana”. Pozostałe pola i sumy porównania bez zmian.

```json
{ "offer_id": 41250, "product_id": 5521, "name": "MLEKO UHT 3,2% MLECZNA DOLINA 1 l", "package_count": 2, "quantity": 2000, "unit": "ml",
  "sale_mode": "package", "total_price": 2.98, "regular_total": 2.98, "promotion_applied": false, "requires_activation": false,
  "requires_card": false, "condition": null, "observed_at": "2026-11-18T00:00:00+00:00", "price_source": "kodyzbiedry",
  "valid_from": null, "valid_to": null }
```

## Rodzaje produktów (od migracji `20261124000100_product_types.sql`)

Porównanie **po rodzaju produktu** zamiast po identycznym produkcie (decyzja zespołu z 23.11.2026). Klient dodaje do listy np. „Pomidory krojone w puszce”, a w każdej sieci liczymy **jeden produkt tego rodzaju**, który najtaniej pokrywa ilość. Model i reguły: `docs/rodzaje-produktow.md`. Pilot: Nabiał, Przetwory pomidorowe, Konserwy (86 rodzajów).

Wszystko jest **dodane** — bez nowych parametrów funkcje odpowiadają jak dotąd.

| Funkcja | Parametry | Zwraca |
|---|---|---|
| `catalog_search`, `catalog_branch` | jak dotąd + `p_with_types` (domyślnie `false`) | z `true`: najpierw elementy `kind: "type"`, potem grupy i produkty; grupy, których **wszystkie** produkty są w rodzajach, nie są pokazywane osobno |
| `catalog_type` | `p_type_id`, `p_store_id` (opcjonalnie, filtr sieci), `p_limit` 1–100, `p_offset` | rodzaj (`type`, z `path` i `median_unit_price`) i jego produkty z ofertami, **od najtańszego za kg / l / szt dziś** (`total`, paginacja) |
| `compare_basket` | pozycja `{id, type_id, quantity, unit, store_choices?}` obok dotychczasowych `{id, group_id, …}` | dla pozycji-rodzaju wiersz opisany niżej |
| `basket_type_options` | `p_type_id`, `p_store_id`, `p_quantity`, `p_unit`, `p_limit`, `p_offset` | „Pokaż więcej”: wszystkie produkty rodzaju w sieci wycenione dla tej ilości (`options`, `total`) |
| `add_shopping_type_item` | `p_list_id`, `p_type_id`, `p_quantity`, `p_unit` | pozycja listy wskazująca rodzaj (ta sama jednostka — ilości się sumują, inna — zastępuje) |
| `set_item_store_choice` | `p_item_id`, `p_store_id`, `p_product_id` (`null` = usuń wybór) | pozycja z zaktualizowanym `store_choices` |
| tabela `favorite_types` | `insert {product_type_id}` / `delete` (jak `favorite_groups`) | ulubione rodzaje |

**Ilość i jednostka pozycji-rodzaju:** jednostka rodzaju (`unit`) albo `szt` = liczba opakowań, przeliczana na `szt × typical_package` (np. 2 szt pomidorów = 800 g). Rodzaje z `g_ml_equal: true` (płynny nabiał, napoje roślinne) przyjmują `g` i `ml` (1 g = 1 ml).

**Wybór produktu w sieci** (`store_choices`, klucz = `store_id` jako tekst): w tej sieci liczymy wybrany produkt (`choice: "selected"`); w innej sieci, która ma **ten sam produkt** (to samo `product_id`), też on (`"same_product"`); w pozostałych najtańszy (`"cheapest"`). Wybór niedostępny w sieci (brak oferty z ceną) jest pomijany.

**Cena podejrzana** (`suspicious: true` w ofertach `catalog_type`, w `pick` i w opcjach): cena za kg / l / szt poniżej 40% albo powyżej 300% mediany rodzaju (`median_unit_price`, liczona przy co najmniej 5 ofertach z ceną). Zwykle błąd w danych (gramatura, stara cena). Jest pokazywana, ale **nie wygrywa jako najtańsza** i nie liczy się do `price_from`. Warto ją oznaczyć w UI.

```ts
export type CatalogTypeItem = { kind: 'type'; type_id: number; group_id: null; product_id: null; name: string; unit: Unit; g_ml_equal: boolean;
  default_quantity: number; typical_package: number | null; product_count: number; offer_count: number; store_count: number;
  stores_with_price_today: number; price_from: PriceFrom | null; image_url: string | null;
  parent: { type_id: number; name: string } | null;   // smak: jego rodzaj nadrzędny („dowolny smak”)
  subtype_count: number };                             // rodzaj nadrzędny: liczba podrodzajów z ofertami (0 = brak podziału); w catalog_type z p_store_id — z ofertami w tej sieci
export type CatalogType = { version: 1; type: CatalogTypeItem & { path: CatalogPath | null; median_unit_price: number | null };
  subtypes: CatalogTypeItem[];   // smaki z ofertami (przy p_store_id: z ofertami w tej sieci), kolejno; pusta dla smaku i rodzaju bez podziału
  store_id: number | null; total: number; limit: number; offset: number;
  products: (CatalogProductBase & { offers: (CatalogOffer & { suspicious: boolean })[] })[] };
export type BasketTypeOption = { offer_id: number; product_id: number; name: string; package: { quantity: number; unit: Unit; label: string | null };
  package_count: number | null; quantity: number; unit: Unit; sale_mode: 'package' | 'bulk'; total_price: number; regular_total: number | null;
  unit_price: number; unit_price_per: '1 kg' | '1 l' | '1 szt'; promotion_applied: boolean; requires_card: boolean; requires_activation: boolean;
  condition: string | null; valid_from: string | null; valid_to: string | null; price_source: string | null; observed_at: string | null;
  image_url: string | null; suspicious: boolean };
export type BasketTypeRow = { item_id: string; type_id: number; group_id: null; status: 'priced' | 'missing';
  requested: { quantity: number; unit: Unit; needed: number; needed_unit: Unit };      // needed: ilość w jednostce rodzaju
  choice: 'cheapest' | 'selected' | 'same_product' | null; pick: BasketTypeOption | null; total_price: number | null; regular_total: number | null;
  alternatives: BasketTypeOption[];   // do 5 kolejnych, rosnąco
  alternatives_count: number };       // wszystkie pozostałe z ceną; > alternatives.length → „Pokaż więcej” (basket_type_options)
```

Uwagi:
- `pick.quantity` może być większe od `requested.needed`: pełne opakowania albo promocja „przy zakupie N”, gdy tylko wtedy jest cena albo wychodzi taniej.
- W jednej pozycji w danej sieci jest jeden produkt (bez mieszania marek).
- **Smaki** (od `…000400`): rodzaj nadrzędny (`subtype_count > 0`) obejmuje produkty wszystkich smaków. Pozycja z nim to „dowolny smak”, a pozycja ze smakiem (`parent != null`) to tylko ten smak.
  - Gałąź i wyszukiwarka zwracają popularne smaki (oferty w ≥ 2 sieciach) jako osobne elementy, zaraz za rodzajem nadrzędnym, od najpopularniejszego.
  - Rzadkie smaki są w `subtypes` na ekranie rodzaju.
  - W UI: rodzaj nadrzędny z dopiskiem „dowolny smak”, a smaki wcięte pod nim.
- Błędy jak dotąd (`22023` — zła ilość, jednostka, rodzaj albo wybór produktu; `PT404` — nie ma rodzaju / pozycji).
- **Trafność wyszukiwania** (od `…000500_search_relevance.sql`):
  - Rodzaj pasuje **nazwą** albo **większością swoich produktów** (co najmniej połową), nie jednym produktem. Przykład: „pomidor” nie daje „Mozzarella (kulka)” przez „Minicalzone margherita z pomidorami”.
  - Pasujące produkty z rodzajów, których nie ma w wynikach, są pokazywane jako zwykłe grupy / produkty, niżej.
  - Przy rodzajach ostatnie słowo zapytania może być początkiem słowa, ale pokrywającym co najmniej 60% jego długości:
    - „pomidor” → „Pomidory”, „kielb” → „Kiełbasa”;
    - „kawa” nie daje „kawałkami”.
  - Ilość w zapytaniu („woda 1,5 l”, „500 g”) nie zawęża rodzajów.
  - Kolejność wyników: dokładna nazwa, potem nazwa zaczynająca się całymi słowami zapytania („ser” → „Ser Gouda”), potem początkiem słowa („Serek…”).
  - Liczby dziesiętne są sklejane w zapytaniu i w zapisanych tekstach do wyszukiwania (`search_text`, `search_name`: „mleko uht 3,2%”). Przykład: „mleko 2%” nie trafia w „Mleko 3,2%”, a „3,2”, „3.2” i „3,2%” znaczą to samo.
- **Od `…000700_product_types_quality.sql`** (wyszukiwanie z rodzajami):
  - Rodzaj jest pokazywany także wtedy, gdy pasuje co najmniej 3 jego produkty i co najmniej 1/3 wszystkich. Przykład: „mleko” → „Mleko smakowe” (część produktów to „Napój mleczny Milka”). Jeden produkt „z pomidorami” nadal nie wystarcza.
  - Produkt z rodzajem trafia do wyników tylko swoją nazwą, całymi słowami. Nie trafia przez nazwę produktu bazowego (dawniej „daktyle” dawało żurawinę z „Rodzynki / Żurawina / Daktyle”) ani przez początek marki („mleko” w „Mlekovita”). Produkty bez rodzaju i wyszukiwanie bez rodzajów działają jak wcześniej.
  - Prosta odmiana: słowo zapytania bez końcówki (gdy zostaje co najmniej 5 liter) może być początkiem słowa w nazwie, np. „cytryna” → „Ice tea cytrynowa”, „jablka” → „Sok jabłkowy”, „banany” → „Mleko bananowe”. Krótsze słowa jak dotąd („kawa” nie daje „kawałków”).
  - Nazwa zaczynająca się rdzeniem słowa jest wyżej („cytryna” → najpierw „Cytryny”).
- **Od `…000800_search_primary.sql`** — trafienie główne:
  - Rodzaje i produkty z rodzajem są pokazywane tylko wtedy, gdy słowo zapytania jest w nazwie samym produktem, a nie dodatkiem ani smakiem.
  - Dodatkiem jest:
    - przymiotnik od słowa zapytania („pomidor” → „sos pomidorowy”, „truskawki” → „mus truskawkowy”);
    - słowo po „w”, „o”, „sosie”, „smaku”, „nadzieniem” itp. („gołąbki w sosie pomidorowym”, „orzechy w czekoladzie”);
    - narzędnik po „z”, „ze”, „i” („pesto z suszonymi pomidorami”, „pierogi z serem”). „Filet z kurczaka” to trafienie główne.
  - Dlatego „pomidor” nie daje już „Gołąbki”, „Pulpety”, „Owoce morza” ani „Pesto czerwone”.
  - Rodzaj pasuje nazwą albo, jeśli jest rodzajem nadrzędnym, większością swoich produktów. Próg 1/3 z `…000700` jest usunięty.
  - Smak (rodzaj podrzędny) jest pokazywany, gdy pasuje nazwą albo gdy w wynikach jest jego rodzaj nadrzędny. Nie wystarczą jego produkty („truskawki” nie daje „Mus owocowy truskawkowy”).
  - Pełna nazwa smaku działa jak dotąd: „jogurt truskawkowy”, „chipsy paprykowe”.
  - Produkty bez rodzaju i wyszukiwanie bez rodzajów działają bez zmian.
- **Od `…20261126000100_search_aliases.sql`** — synonimy i kolejność (kształt odpowiedzi bez zmian):
  - Synonimy rodzajów: „jajka” → „Jaja rozmiar M / L”, „mleko roślinne” → napoje roślinne, „wieprzowina” → schab, karkówka…, „ser żółty” → Gouda, Edam…, „ser pleśniowy”, „kostka rosołowa” → bulion, „bułki” → kajzerka, „bakalie”, „kartofle”, „marchewka”, „pierś z kurczaka”, „masło extra”. Synonim pasuje, gdy wszystkie słowa zapytania są w nim i synonim nie ma więcej słów niż zapytanie („mleko roślinne” daje napoje roślinne, samo „mleko” nie).
  - Podstawowe rodzaje wyżej: „mleko” → najpierw „Mleko UHT 3,2%”, „cukier” → „Cukier biały”, „jogurt” → „Jogurt naturalny”, „kurczak” → „Filet z piersi kurczaka”, „herbata” → „Herbata czarna ekspresowa”, „sok” → „Sok pomarańczowy 100%”.
  - Smak bez własnego trafienia stoi za wszystkimi rodzajami nadrzędnymi: „jogurt” daje najpierw jogurt naturalny, owocowy, pitny i grecki, a smaki jogurtu owocowego potem. Zapytanie o smak („jogurt truskawkowy”) stawia go na początku jak dotąd. Od `…20261129000100` smak stoi tuż pod swoim rodzajem (punkt niżej).
  - Nawias w nazwie rodzaju to przykłady: „jajka” nie zaczyna się od „Figurki czekoladowe (Mikołaj, zajączek, jajka)”, a „cytryna” od „Ptasie mleczko owocowe (malina, wiśnia, cytryna)”. Rodzaj trafiony tylko w nawiasie jest na końcu rodzajów („prince polo” nadal daje „Wafelek w czekoladzie (Prince Polo…)”).
  - Każde słowo zapytania z co najmniej 5 literami może być początkiem dłuższego słowa (co najmniej 70% jego długości): „pierś z kurczaka” → „Filet z piersi kurczaka”, „filet z indyka”. „kasza” nie daje „kaszanki”.
  - „do” i „dla” przed słowem oznaczają dodatek: „kurczak” nie daje „Przyprawa do kurczaka”.
  - Produkty niespożywcze, które trafiły do produktów spożywczych (maszynki do golenia, woda po goleniu, zabawki, chemia), nie są już w katalogu.
- **Od `…20261128000100_product_type_variants.sql`** — podrodzaje to nie tylko smaki: także marka napoju („Pepsi”, „Coca-Cola”, „Tiger”…), typ mąki („Mąka pszenna luksusowa typ 550”) i tłuszcz mleka bez laktozy. Kształt odpowiedzi bez zmian (`parent`, `subtype_count`, `subtypes`). „pepsi” daje rodzaj „Pepsi” z ofertami z 4 sieci i „Pepsi Zero / Max” z 5 (dotąd pojedyncze produkty z 1–2 sieci). `subtype_count` liczy tylko podrodzaje z ofertami i zgadza się z listą `subtypes` (także z filtrem sieci); dotąd „Żelki” miały „3 smaki”, a lista dwa.
- **Od `…20261129000100_search_type_fixes.sql`** — kolejność i trafność (kształt odpowiedzi bez zmian):
  - Smak / podrodzaj bez własnego, lepszego trafienia stoi tuż pod swoim rodzajem nadrzędnym (dotąd za wszystkimi rodzajami nadrzędnymi; przy „mleko” podrodzaje „Mleko bez laktozy 3,2%” i „1,5–2%” stały pod „Mleko w proszku” i wyglądały jak jego warianty). Pod rodzajem stoją najwyżej 4 popularne smaki (oferty w co najmniej 2 sieciach), reszta jest w `subtypes` na ekranie rodzaju. Przy 1–2 trafionych rodzajach nadrzędnych („jogurt pitny”) wszystkie popularne.
  - „pepsi” daje „Pepsi”, „Pepsi Zero / Max” i „Pepsi, Mirinda lub 7UP (do wyboru)” zamiast ofert „PEPSI, PEPSI ZERO, MIRINDA, 7UP…” jako pojedynczych produktów; tak samo „coca cola”.
  - „baton” daje też „Wafelek / baton waflowy w czekoladzie (Prince Polo, Grześki, KitKat…)” (nowa nazwa rodzaju), więc KitKaty nie są już osobnymi produktami pod batonami. Synonimy: „kit kat”, „zupka chińska”, „zupa chińska”, „ramen”, „dzik”, „groszek z marchewką”.
- **Od `…20261130000100_search_subcategories.sql`**:
  - Pojedynczy produkt (`kind: "product"`) ma pole `product_type`: `{type_id, name, parent: {type_id, name} | null}` albo `null` (produkt bez rodzaju). Także w `catalog_branch` i bez `p_with_types`. Wyszukiwarka pokazuje produkt osobno, gdy nazwa jego rodzaju nie pasuje do zapytania („Rogal 7 Days KAKAO” przy „kakao” jest w „Croissant z nadzieniem kakaowym”); aplikacja może dać przycisk „w rodzaju: …”.
  - Rodzaj z podkategorii nazwanej zapytaniem, w którym pasuje choć jeden produkt, jest w wynikach (za rodzajami trafionymi nazwą): „przyprawa” → „Kurkuma”, „Cynamon”, „Majeranek”, „Ziele angielskie”…; „wędlina” → „Salami”, „Kiełbasa śląska”…; „bułka” → „Ciabatta / focaccia”. Wcześniej ich produkty były pojedynczymi pozycjami.
  - Odmiana z 4-literowym rdzeniem dla słów z co najmniej 5 literami: „bułka” znajduje „Bułki do hamburgerów” i „Bułki do hot dogów”; słowo w nazwie najwyżej 5-literowe, więc „oliwa” nie daje „oliwek”, a „kasza” „kaszanki”. Skróty marek „MLEKOV.” i „Mlekoma” nie pasują do „mleko”.
  - Średni czas 244 testowych zapytań wzrósł o ok. 10% (więcej rodzajów w wynikach).
- Czas (lokalnie, ~13 tys. produktów): wyszukiwanie z rodzajami ok. 0,25–0,75 s (960 rodzajów ze smakami), gałąź ok. 0,1 s, `catalog_type` ok. 0,05 s, `compare_basket` 3 rodzaje × 5 sieci ok. 0,1 s.

## Błędy

| Sytuacja | HTTP | Treść (`message`) |
|---|---|---|
| brak sesji (gość) | 401 | `permission denied for function …` |
| konto niepotwierdzone / anonimowe | 403 | `Zaloguj się potwierdzonym kontem, aby przeglądać katalog.` |
| nie ma podkategorii / grupy / produktu | 404 | `Nie ma takiej podkategorii.` / `Nie ma takiej grupy.` / `Nie ma takiego produktu.` |

Grupa bez ofert i produkt bez podkategorii (np. piwo) dają 404.

## Przykłady odpowiedzi

Dane testowe (z `tests/database-catalog-api.sql`), skrócone.

### `catalog_tree` — jedna kategoria

```json
{ "version": 1, "categories": [
  { "id": 3, "slug": "nabial", "parent_slug": null, "name": "Nabiał", "order": 3, "product_count": 4, "offer_count": 5,
    "children": [
      { "id": 9, "slug": "nabial-mleko", "parent_slug": "nabial", "name": "Mleko", "order": 1,
        "verification_status": "reviewed", "product_count": 4, "offer_count": 5, "has_items": true },
      { "id": 10, "slug": "nabial-napoje-roslinne-i-tofu", "parent_slug": "nabial", "name": "Napoje roślinne i tofu", "order": 2,
        "verification_status": "preliminary", "product_count": 0, "offer_count": 0, "has_items": false }
    ] }
] }
```

### `catalog_branch("nabial-mleko", 2, 0)` — strona 1 z 2; element bez ceny dziś

```json
{ "version": 1, "total": 3, "limit": 2, "offset": 0,
  "subcategory": { "id": 9, "slug": "nabial-mleko", "name": "Mleko", "verification_status": "reviewed",
                   "category": { "slug": "nabial", "name": "Nabiał" } },
  "items": [
    { "kind": "group", "group_id": 106, "product_id": null, "name": "Mleko UHT 2% · z laktozą", "unit": "ml", "default_quantity": 1000,
      "product_count": 1, "offer_count": 1, "store_count": 1, "stores_with_price_today": 0, "price_from": null, "image_url": null },
    { "kind": "group", "group_id": 53, "product_id": null, "name": "Mleko UHT 3,2% · z laktozą", "unit": "ml", "default_quantity": 1000,
      "product_count": 2, "offer_count": 3, "store_count": 2, "stores_with_price_today": 2,
      "price_from": { "unit_price": 2.99, "unit_price_per": "1 l", "package_price": 2.99, "package_quantity": 1000, "package_unit": "ml",
                      "store": { "id": 5, "slug": "lidl", "name": "Lidl" }, "offer_id": 17 },
      "image_url": null }
  ] }
```

### `catalog_search("mleko 3,2%")` i pusta lista

```json
{ "version": 1, "query": "mleko 3 2%", "total": 1, "limit": 30, "offset": 0, "items": [ { "kind": "group", "group_id": 53, "name": "Mleko UHT 3,2% · z laktozą", "…": "…" } ] }
{ "version": 1, "query": "kefir truskawkowy", "total": 0, "limit": 30, "offset": 0, "items": [] }
```

### Oferta (w `catalog_group` → `products[].offers[]` i `catalog_product` → `offers[]`)

Z promocją naliczaną dziś:

```json
{ "offer_id": 17, "product_id": 98101, "store": { "id": 5, "slug": "lidl", "name": "Lidl" },
  "store_product_name": "Łaciate Mleko UHT 3,2% 1 l",
  "regular_price": 3.80, "regular_price_status": "prawdziwa", "regular_price_observed_at": "2026-11-21T01:31:48+01:00", "price_source": "test",
  "promotion": { "price": 2.99, "type": "obniżka", "condition": null, "valid_from": "2026-11-20", "valid_to": "2026-11-23",
                 "scope": "nationwide", "price_status": "prawdziwa", "rule": { "kind": "unit" }, "evidence_url": "https://…",
                 "applies_today": true, "requires_card": false, "requires_activation": false },
  "price_today": 2.99, "price_today_basis": "promotion", "unit_price_today": 2.99, "unit_price_per": "1 l", "image_url": null }
```

Bez ceny (np. Lidl/Kaufland/Dino poza gazetką):

```json
{ "offer_id": 19, "store": { "id": 5, "slug": "lidl", "name": "Lidl" }, "store_product_name": "Mleko UHT 2% Testowe 1 l",
  "regular_price": null, "regular_price_status": "brak", "promotion": null,
  "price_today": null, "price_today_basis": null, "unit_price_today": null, "unit_price_per": "1 l" }
```

### `catalog_group(53)` — szkielet

```json
{ "version": 1,
  "group": { "kind": "group", "group_id": 53, "name": "Mleko UHT 3,2% · z laktozą", "…": "jak element listy",
             "path": { "category": { "slug": "nabial", "name": "Nabiał" }, "subcategory": { "slug": "nabial-mleko", "name": "Mleko", "verification_status": "reviewed" } } },
  "products": [
    { "product_id": 98101, "name": "Łaciate Mleko UHT 3,2% 1 l", "ean": "5900000098101",
      "package": { "quantity": 1000, "unit": "ml", "label": null }, "sale_mode": "package", "image_url": null,
      "offers": [ { "…": "oferty jak wyżej, od najtańszej dziś" } ] }
  ] }
```

Produkty w grupie są posortowane od najniższej ceny jednostkowej dziś; produkty bez ceny na końcu.

### `catalog_product(98101)` — szkielet

```json
{ "version": 1,
  "product": { "product_id": 98101, "name": "Łaciate Mleko UHT 3,2% 1 l", "ean": "5900000098101",
               "package": { "quantity": 1000, "unit": "ml", "label": null }, "sale_mode": "package", "image_url": null,
               "group": { "group_id": 53, "name": "Mleko UHT 3,2% · z laktozą", "unit": "ml", "kind": "group" },
               "path": { "category": { "slug": "nabial", "name": "Nabiał" }, "subcategory": { "slug": "nabial-mleko", "name": "Mleko", "verification_status": "reviewed" } } },
  "offers": [ { "…": "oferta jak wyżej",
                "history": [ { "regular_price": 3.80, "promo_price": 2.99, "price_source": "test", "recorded_at": "2026-11-21T01:31:48+01:00" } ] } ] }
```

`history` — do 10 ostatnich zmian ceny oferty, od najnowszej.

## Typy TypeScript (propozycja do `types.ts`)

```ts
export type CatalogNode = { id: number; slug: string; parent_slug: string | null; name: string; order: number; product_count: number; offer_count: number };
export type CatalogSubcategory = CatalogNode & { verification_status: 'reviewed' | 'in_progress' | 'preliminary'; has_items: boolean };
export type CatalogTree = { version: 1; categories: (CatalogNode & { children: CatalogSubcategory[] })[] };
export type PriceFrom = { unit_price: number; unit_price_per: '1 kg' | '1 l' | '1 szt'; package_price: number; package_quantity: number; package_unit: Unit; store: { id: number; slug: string; name: string }; offer_id: number };
export type CatalogItem = { kind: 'group' | 'product'; group_id: number; product_id: number | null; name: string; unit: Unit; default_quantity: number;
  product_count: number; offer_count: number; store_count: number; stores_with_price_today: number; price_from: PriceFrom | null; image_url: string | null };
export type CatalogPage = { version: 1; total: number; limit: number; offset: number; items: CatalogItem[];
  subcategory: { id: number; slug: string; name: string; verification_status: CatalogSubcategory['verification_status']; category: { slug: string; name: string } } };
export type CatalogSearch = { version: 1; query: string; total: number; limit: number; offset: number; items: CatalogItem[] };
export type CatalogPromotion = { price: number | null; type: string | null; condition: string | null; valid_from: string | null; valid_to: string | null;
  scope: string; price_status: string; rule: Offer['promo_rule']; evidence_url: string | null; applies_today: boolean; requires_card: boolean; requires_activation: boolean };
export type CatalogOffer = { offer_id: number; product_id: number; store: { id: number; slug: string; name: string }; store_product_name: string;
  regular_price: number | null; regular_price_status: 'prawdziwa' | 'brak' | 'estymowana'; regular_price_observed_at: string | null; price_source: string | null;
  promotion: CatalogPromotion | null; price_today: number | null; price_today_basis: 'regular' | 'promotion' | null;
  unit_price_today: number | null; unit_price_per: '1 kg' | '1 l' | '1 szt'; image_url: string | null };
export type CatalogPath = { category: { slug: string; name: string }; subcategory: { slug: string; name: string; verification_status: CatalogSubcategory['verification_status'] } };
export type CatalogProductBase = { product_id: number; name: string; ean: string | null; package: { quantity: number | null; unit: Unit | null; label: string | null };
  sale_mode: 'package' | 'bulk' | 'unknown'; image_url: string | null };
export type CatalogGroup = { version: 1; group: CatalogItem & { path: CatalogPath | null }; products: (CatalogProductBase & { offers: CatalogOffer[] })[] };
export type CatalogProduct = { version: 1; product: CatalogProductBase & { group: { group_id: number; name: string; unit: Unit; kind: 'group' | 'product' }; path: CatalogPath };
  offers: (CatalogOffer & { history: { regular_price: number | null; promo_price: number | null; price_source: string | null; recorded_at: string }[] })[] };
```

## Znane ograniczenia (stan danych 21.11.2026)

- Lidl, Kaufland i Dino mają w danych głównie promocje z gazetek — wiele ofert ma dziś `price_today: null`. Pomaga cotygodniowe odświeżanie danych.
- Poza Nabiał → Mleko większość produktów to jeszcze pojedyncze produkty (`kind: "product"`); wspólne grupy powstają dla mleka, masła, mąki, ryżu, cukru i jajek oraz dla produktów z tym samym EAN w kilku sieciach. Kolejne kategorie porządkujemy etapami.
- `image_url` bywa `null`.
- Produkty bez ilości w nazwie (np. „Mleko w proszku pełne”) nie mają ceny jednostkowej: `unit_price_today: null` i nie liczą się do `price_from`.
- Ceny Biedronki pochodzą głównie z katalogu kodyzbiedry, w którym większość wpisów powstała w lutym–marcu 2026; część jest nieaktualna albo podejrzanie niska (np. mleko 0,99–1,49 zł/l). Poprawiamy to w kolejnym etapie; do tego czasu `price_from` może je pokazywać.
