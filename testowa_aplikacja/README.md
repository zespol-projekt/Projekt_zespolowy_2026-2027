# Testowa porównywarka SMARTCART

Prosta strona (HTML + JS, bez instalacji) do oglądania postępów w katalogu: kategorie, wyszukiwarka, rodzaje produktów, ceny w sieciach i porównanie koszyka. Nie jest częścią aplikacji mobilnej i **niczego nie zapisuje w bazie** (koszyk jest tylko w przeglądarce).

Domyślnie łączy się z **bazą podglądu zespołu**: osobnym projektem Supabase z kopią naszej lokalnej bazy testowej (najnowszy import, rodzaje, poprawki wyszukiwarki). To nie jest baza produkcyjna, dane mogą się zmieniać przy każdym odświeżeniu.

## Jak uruchomić

1. Pobierz gałąź `testowa-aplikacja` i otwórz `testowa_aplikacja/index.html` (Chrome / Edge).

   Jeśli przeglądarka zablokuje stronę otwartą z pliku, uruchom w tym folderze serwer i wejdź na http://localhost:5180:

   ```powershell
   python -m http.server 5180 --bind 127.0.0.1
   ```
2. Na ekranie logowania zostaw bazę **„Baza podglądu zespołu”** i zaloguj się kontem, które dostałeś od Damiana (konta zakłada administrator projektu; rejestracji nie ma).
3. W nagłówku zielony znacznik **„PODGLĄD ZESPOŁU”** potwierdza, z którą bazą rozmawia strona. Bazę zmienia się przez **Wyloguj**.

## Co widać

- **Kategorie i wyszukiwarka:** najpierw rodzaje produktów (niebieski znaczek „rodzaj produktu”), potem pojedyncze produkty. Przy produkcie: „w rodzaju: …” albo „bez rodzaju”.
- **Produkty od najtańszego / Karta produktu:** oferty sieci z ceną regularną, promocją, ceną dziś i ceną za kg / l / szt. Podpis daty ceny: „cena widziana DD.MM.RRRR”, „data ceny nieznana” (katalog Biedronki), „cena wyliczona z promocji”. „Podejrzana cena” = poniżej 40% albo powyżej 300% mediany rodzaju.
- **Koszyk i „Porównaj sieci”:** suma w każdej sieci, w każdej sieci najtańszy produkt pokrywający ilość, promocje do naliczenia i propozycje „weź więcej taniej”.

Uwagi do danych (źle przypisany rodzaj, brakujący produkt, dziwna cena) najlepiej zgłaszać ze zrzutem ekranu i wpisanym zapytaniem.

## Wywołania API (to samo, co w `smart_cart/docs/api-katalogu.md`)

| Ekran | Wywołanie |
|---|---|
| logowanie | Supabase Auth (email + hasło konta z potwierdzonym adresem) |
| kategorie | `catalog_tree` |
| podkategoria | `catalog_branch` |
| wyszukiwarka | `catalog_search` (300 ms po ostatnim znaku) |
| „Produkty i ceny” / „Karta produktu” | `catalog_group` |
| „Porównaj sieci” | `compare_basket` |

## Konfiguracja

Bazy są w `konfiguracja.js`. Wpisujemy tylko adres projektu i klucz publiczny (`sb_publishable_…`), nigdy klucza `sb_secret_` / service_role ani hasła do bazy (strona odrzuci klucz sekretny). Wpis `lokalna` jest dla osób z własną lokalną bazą (`supabase start`).

## Ograniczenia

- Brak list zakupów w bazie, ulubionych, gazetek i mapy — to części aplikacji.
- Sesja logowania trwa do zamknięcia karty i dotyczy jednej bazy.
