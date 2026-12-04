# Baza produktów, cen i prywatnych list

Stan po wdrożeniu pięciu migracji **14 listopada 2026**. Źródła definicji: [migracje](../supabase/migrations) i ponowiony [eksport schematu](../supabase-schema.sql). Eksport zawiera 10 tabel, 2 widoki i 15 funkcji w `public`, a także triggery, indeksy, ograniczenia, RLS i uprawnienia.
SHA-256: `ce5ba072d51496ca5dcd2db0bba7fa587c3d48211a7ed5fec679f578c7c87872`.

**Aktualizacja 26.11.2026 (gałąź `feat/damian-wyszukiwanie-2`, jeszcze nie we wspólnej bazie):** migracja `20261126000100_search_aliases.sql` dodaje kolumny wyszukiwania rodzajów (`search_aliases`, `search_boost`, `search_main`) i produkt bazowy „Produkty niespożywcze (poza katalogiem)” bez podkategorii. Opis: [rodzaje produktów](rodzaje-produktow.md), punkt „Wyszukiwarka: synonimy”. Migracja `20261128000100_product_type_variants.sql` (ta sama gałąź) dodaje podrodzaje według tłuszczu, typu mąki i marki napoju oraz dwa rodzaje („Mieszanka żelująca”, „Napój w proszku”); bez zmian struktury tabel. Migracja `20261129000100_search_type_fixes.sql` (ta sama gałąź) dodaje podrodzaje („do wyboru”, Dzik, marchewka z groszkiem, Oreo), korekty i synonimy, zmienia nazwę rodzaju wafelków i kolejność smaków w `catalog_search`; bez zmian struktury tabel. Migracja `20261130000100_search_subcategories.sql` (ta sama gałąź) zmienia wyszukiwanie (rodzaje z podkategorii nazwanej zapytaniem, odmiana), dodaje pole `product_type` w `catalog_item`, rodzaj „Knoppers” i trzy podrodzaje; bez zmian struktury tabel. Migracja `20261130000200_non_food_cleanup.sql` przenosi produkty niespożywcze (maszynki do golenia, kosmetyki, zabawki, chlebak…) do produktu bazowego „Produkty niespożywcze (poza katalogiem)”; importer pomija je od 30.11.2026.

**Aktualizacja 24.11.2026:** we wspólnej bazie są też migracje `20261124000100` – `20261124000900` (rodzaje produktów, wyszukiwanie). Eksport schematu odświeżono po ich wdrożeniu. Zmiany struktury opisuje sekcja „Rodzaje produktów” niżej. Szczegóły: [rodzaje produktów](rodzaje-produktow.md), kontrakt RPC: [API katalogu](api-katalogu.md).

Opis starej struktury i potwierdzonych przed naprawą błędów zachowano w [audycie bazy przed zmianami](database-audit-before-fixes.md). Rozmowa Gemini jest źródłem historycznym, nie aktualnym kontraktem.

## Model

| Tabela | Przeznaczenie |
| --- | --- |
| `categories` | Dziesięć działów katalogu |
| `base_products` | 224 dotychczasowe, często szerokie kategorie produktów; nie są automatycznie grupami zamienników |
| `comparison_groups` | Precyzyjna grupa porównania: klucz, nazwa, jednostka, powiązanie z produktem bazowym |
| `products` | Konkretny produkt/opakowanie, EAN i wartości odżywcze; dodatkowo grupa porównania, `sale_mode` i źródło klasyfikacji |
| `stores` | Sieci handlowe, nie adresy placówek |
| `store_offers` | Cena produktu w sieci; unikalne `(store_id,product_id)`, status ceny, źródło i metadane promocji |
| `price_history` | Zachowana historia zmian cen |
| `shopping_lists` | Nazwane listy z właścicielem `auth.uid()` |
| `shopping_list_items` | Ilość, jednostka, grupa, opcjonalny konkretny produkt i wybrane sieci dla dodatkowego zakupu |
| `favorite_groups` | Prywatne ulubione grupy, unikalne dla właściciela i grupy |

Jedna lista zawiera najwyżej 100 grup; jedna pozycja na grupę. Powtórne dodanie zwiększa ilość. Wybór konkretnego produktu dotyczy całej pozycji. Ilość ma do dwóch miejsc po przecinku, zakres `0 < quantity <= 100000`, dla `szt` jest całkowita. Jednostki `g`, `ml` i `szt` nie są mieszane.

`sale_mode`: `package` oznacza pełne opakowania, `bulk` masę według znanej podstawy ceny, `unknown` wyłącza ofertę z kalkulacji. `classification_source='reviewed'` chroni ręczną klasyfikację przed automatycznym nadpisaniem. Zachowawcze reguły nazw dotyczą m.in. mleka z podanym rodzajem/tłuszczem/laktozą, określonych typów mąki i ryżu, masła i jajek. Pozostałe produkty zachowują oddzielne grupy, dopóki nie zostanie potwierdzona równoważność.

`regular_price_observed_at` jest rzeczywistą datą potwierdzenia, nie czasem importu. Brak daty jest widoczny w UI. Cena regularna `prawdziwa` nie wygasa automatycznie. Status `estymowana` nie jest używany do wyceny. Od migracji `20261130000300` status `estymowana` dostają też stare ceny regularne (≥ 60 dni starsze i < 50% potwierdzonej ceny produktu w innej sieci) — `public.mark_stale_offer_prices()`, wywoływana przez importer.

## Promocje

Nowe pola `store_offers` to `promo_scope` (`unknown/nationwide/personalized`), `promo_evidence_url`, `promo_price_status` i `promo_rule` JSON. Dopiero potwierdzony zasięg, dowód, reguła, rzeczywista cena i aktualne daty dopuszczają rabat do naliczenia. Zakładamy posiadanie kart wszystkich sieci; wymóg aktywacji i karty pozostaje widoczny. Nieznane lub sprzeczne warunki nie są interpretowane z tekstu.

Format reguł, ograniczenia i kontrolowany import opisuje [utrzymanie katalogu](utrzymanie-katalogu.md). Reguły dla opakowań dotyczą konkretnego SKU. Produkty luzem korzystają tylko z rabatu jednostkowego, bez interpretowania masy jako liczby sztuk.

## Widoki i RPC

- `catalog_offers`: aktywne sieci, produkty i grupy, ceny, sposób sprzedaży, data obserwacji, metadane i flaga zweryfikowanej promocji. `single_price` to koszt jednej podstawowej jednostki/opakowania, nie automatycznie cena przy zakupie wielosztukowym.
- `v_store_offers_full`: zachowany porządek i nazwy starego widoku; poprawione bezpieczeństwo i semantyka wyceny. Nowa aplikacja korzysta z `catalog_offers`.
- `search_product_groups(search_query text='', result_limit integer=40, result_offset integer=0)`: grupy przed pojedynczymi produktami przy takiej samej trafności; normalizacja polskich znaków, wyszukiwanie przybliżone i paginacja. Wynik zawiera ID, nazwę, jednostkę, domyślne zapotrzebowanie, liczbę ofert i najniższą cenę jednostkową.
- `search_offers(search_query text='', result_limit integer=40)`: naprawiony starszy RPC z poprawnymi powiązaniami tabel i identyfikatorem oferty `bigint`.
- `add_shopping_item(p_list_id uuid,p_group_id bigint,p_quantity numeric,p_unit text,p_selected_product_id bigint=null)`: atomowe dodanie/zwiększenie pozycji we własnej liście, z kontrolą RLS.
- `compare_basket(p_items jsonb)`: nowy kontrakt zamiast usuniętego `compare_basket(integer[],boolean,boolean)`.

Przykładowa pozycja (należy użyć ID istniejących danych):

```json
{
  "p_items": [{
    "id": "id-pozycji",
    "group_id": 123,
    "quantity": 750,
    "unit": "g",
    "selected_product_id": null,
    "extra_store_ids": []
  }]
}
```

Wynik ma `version:2`, czas obliczenia i `stores` ze wszystkimi aktywnymi sieciami. Każda sieć zawiera `complete`, liczbę dostępnych/żądanych pozycji i listę wyników. `total_price` oraz `regular_total` są `null` przy niepełnej wycenie. Lista pusta nie tworzy zwycięzcy rankingu.

Każda pozycja zwraca `priced/missing`, wymaganą/kupowaną ilość, nadwyżkę, koszt i faktycznie dobrane oferty `picks`. Propozycja większego zakupu znajduje się w `alternative`; `extra_store_ids` określa, dla których sieci ją zaakceptowano. Wynik podaje wymaganie aktywacji/karty, okres promocji i datę obserwacji ceny regularnej.

Dobór opakowań używa ograniczonego programowania dynamicznego: może mieszać rozmiary, liczy pełny zakup i preferuje mniejszą nadwyżkę przy tej samej cenie. Limity obliczeń to m.in. 1000 opakowań danego wariantu i 10000 stanów; przekroczenie zwraca kontrolowany błąd z prośbą o mniejszą ilość lub konkretny produkt. Masy luzem wyceniane są proporcjonalnie z zaokrągleniem do groszy.

## Rodzaje produktów (od 24.11.2026)

Rodzaj produktu (np. „Pomidory krojone w puszce”, „Paluszki rybne”) łączy produkty różnych marek, które można porównać po cenie za kg / l / szt. Porównanie wybiera w każdej sieci najtańszy produkt rodzaju. Grupy zamienników (`comparison_groups`) zostają bez zmian.

| Tabela / kolumna | Przeznaczenie |
| --- | --- |
| `product_types` | Rodzaj: slug, nazwa, podkategoria, jednostka (`g` / `ml` / `szt`), `g_ml_equal`, typowe opakowanie, `parent_id` (smak, np. „Chipsy ziemniaczane paprykowe” pod „Chipsy ziemniaczane”). Od 26.11.2026 też wyszukiwarka: `search_aliases` (synonimy, np. „jajka” przy „Jaja rozmiar M”), `search_boost` (podstawowy rodzaj wyżej w wynikach), `search_main` (nazwa bez nawiasu, wylicza wyzwalacz) |
| `product_type_rules` | Reguły przypisania: priorytet, produkty bazowe, wzorzec i wykluczenie (wyrażenia regularne); notatka `korekta` oznacza poprawki błędnych przypisań |
| `product_type_reviews` | Ręczna decyzja dla produktu (ma pierwszeństwo przed regułami) |
| `favorite_types` | Prywatne ulubione rodzaje (RLS jak `favorite_groups`) |
| `products.product_type_id`, `product_type_source` | Przypisany rodzaj i jego źródło (`rule` / `review`) |
| `shopping_list_items.product_type_id`, `store_choices` | Pozycja listy wskazuje grupę **albo** rodzaj (`group_id` może być NULL); wybory produktu w sieciach |

Nowe i zmienione RPC: `catalog_search` i `catalog_branch` z parametrem `p_with_types` (domyślnie `false`, czyli wyniki bez rodzajów jak dotąd), `catalog_type`, `catalog_type_item`, `add_shopping_type_item`, `basket_type_options`, `set_item_store_choice`, `compare_basket` (obsługuje pozycje z rodzajem). Funkcje pomocnicze: `refresh_product_types`, `product_type_match`, `catalog_search_name_match`, `catalog_search_primary` i inne opisane w [API katalogu](api-katalogu.md).

Rodzaj przypisuje wyzwalacz `products_product_type` (nowe produkty z importu dostają rodzaj same). Po zmianie reguł: `refresh_product_types()`. Na danych z 23.11.2026 rodzaj ma ok. 97% produktów z gramaturą i ofertą (961 rodzajów, ok. 1 970 reguł).

## Dostęp

Katalog: `authenticated` tylko SELECT, dodatkowo RLS wymaga potwierdzonego, nieanonimowego konta w `auth.users`. Zapis katalogu wyłącznie administracyjny. `anon` nie ma SELECT ani wykonania RPC aplikacyjnych. Użytkownicy nie mają TRUNCATE ani uprawnień do sekwencji katalogu.

Własne listy i ulubione: RLS po `auth.uid()`; pozycje sprawdzają właściciela listy. Drugie konto nie może czytać ani zmieniać tych danych. Widoki mają `security_invoker=true`. Pomocnicze funkcje mają jawne uprawnienia i ustalony `search_path`.

## Faktyczny stan danych po migracjach

Odczyt z chmury: 8952 produkty, 9894 oferty, 8797 zapisanych grup (8789 z produktami) i 5 aktywnych sieci (Biedronka, Carrefour, Dino, Kaufland, Lidl). 9217 ofert ma status `prawdziwa`, 677 `brak`; estymowanych nie stwierdzono. 187 produktów objęto regułami precyzyjnych grup, pozostałe są osobnymi produktami.

6068 produktów ma niepotwierdzony sposób sprzedaży. Nie uzupełniono fikcyjnych dat cen ani zasięgu promocji: 0 zapisanych dat obserwacji i 0 automatycznie dopuszczonych promocji. Powoduje to ograniczenia kompletności porównania; [raport wdrożenia](wdrozenie-po-audycie.md) wyjaśnia zakres.

Mapa ma osobny katalog 7753 placówek czterech sieci (Biedronka, Lidl, Auchan, Dino) i nie potwierdza lokalnych cen. Nie ma automatycznej synchronizacji tych zbiorów.

Eksport schematu nie zawiera rekordów, ustawień SMTP, limitów Auth ani zapisanych szablonów email. Nie odświeża się sam; [instrukcja CLI](utrzymanie-katalogu.md).
