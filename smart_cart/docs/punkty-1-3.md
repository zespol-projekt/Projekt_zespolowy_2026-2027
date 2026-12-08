# Eksport listy oraz UI/UX na telefonach

## Punkt 1 — wdrożony eksport

Przebieg: Koszyk → aktualna lista (lub zapisane listy → konkretna lista) → Eksportuj listę → Kopiuj do schowka / Zapisz jako .txt.

Obie akcje używają `shoppingListText`. Każdy wiersz zawiera nazwę konkretnego produktu, jeśli został wybrany, albo nazwę grupy, następnie potrzebną ilość i jednostkę. Eksport nie zastępuje zapotrzebowania liczbą opakowań proponowanych w porównaniu. Wielowierszowe nazwy są normalizowane do jednego wiersza. Plik ma rozszerzenie `.txt`, kodowanie UTF-8 i nazwę opartą na nazwie listy oraz czasie eksportu.

```text
Jabłka — 500,25 g
Mleko Łąkowe 3,2% — 1500 ml
Jajka — 10 szt
```

- Android: systemowy wybór folderu, zapis przez Storage Access Framework, następnie odczyt pliku kontrolujący zgodność tekstu. Użytkownik otrzymuje nazwę pliku i informację o wybranym folderze. Anulowanie wyboru nie jest zgłaszane jako sukces.
- iOS: plik tymczasowy → systemowe udostępnianie → „Zachowaj w Plikach” → wybór folderu → Zachowaj. Aplikacja nie deklaruje sukcesu po samym zamknięciu okna, ponieważ API nie zwraca informacji, czy użytkownik zapisał plik. Plik tymczasowy jest usuwany po zakończeniu udostępniania.
- Pusta, wczytywana lub niedostępna lista nie może zostać wyeksportowana. Błędy są pokazywane przy akcjach eksportu. Import pozostaje poza zakresem.
- Podgląd web: pobranie identycznego tekstu jako pliku przez przeglądarkę.

### Odbiór na fizycznych urządzeniach — do wykonania

Testy przeglądarkowe i kontrola typów nie potwierdzają działania systemowych okien Androida/iOS. Poniższe czynności wymagają telefonu. Nie oznaczono ich jako wykonanych.

| Czynność | Android | iOS |
| --- | --- | --- |
| Skopiować listę i wkleić do notatki | Do sprawdzenia | Do sprawdzenia |
| Zapisać TXT do świadomie wybranego folderu | Do sprawdzenia | Do sprawdzenia |
| Zamknąć SmartCart i odnaleźć plik w Plikach | Do sprawdzenia | Do sprawdzenia |
| Otworzyć plik i sprawdzić polskie znaki, ilości i podział wierszy | Do sprawdzenia | Do sprawdzenia |
| Porównać tekst pliku z wklejonym tekstem schowka | Do sprawdzenia | Do sprawdzenia |
| Anulować zapis bez komunikatu o udanym zapisie | Do sprawdzenia | Do sprawdzenia |
| Sprawdzić pustą listę i brak podwójnego eksportu | Do sprawdzenia | Do sprawdzenia |

Do protokołu dopisać model telefonu, wersję systemu, miejsce zapisu, wynik i zrzut ekranu odnalezionego pliku. Na Androidzie można utworzyć własny folder w Dokumentach, jeżeli system nie pozwala wybrać katalogu głównego Pobrane. Na iOS sprawdzić „Na moim iPhonie” oraz iCloud Drive, jeśli jest dostępny. Jeżeli własny development build nie zawiera nowych modułów, trzeba go ponownie zbudować po instalacji zależności.

## Punkt 3 — propozycje oraz wdrożone zmiany

Szkice poniżej przedstawiają strukturę ekranów przed i po zmianie. Opis „przed” wynika z kodu sprzed wdrożenia. Są to szkice, nie zrzuty z fizycznych urządzeń. Kwoty są przykładowe.

### 1. Wyszukiwanie i czytelność wyniku

**Przed:** użytkownik wpisuje frazę; przy jednoelementowym wyniku widzi automatycznie rozbudowane oferty. Zmienia frazę przez edycję pola. **Po:** może wyczyścić frazę jednym przyciskiem; pierwszy widok pokazuje nazwę, cenę jednostkową i dodawanie. Oferty oraz dodatkowe liczności rozwija przyciskiem „Pokaż produkty i ceny”. Klawisz Szukaj zamyka klawiaturę. Cel: mniej przewijania między wynikami na telefonie.

```text
PRZED                         PO
┌──────────────────────┐      ┌──────────────────────┐
│ Szukaj: mleko        │      │ Szukaj: mleko        │
│ Mleko 3,2%           │      │ [Wyczyść wyszukiwanie]│
│ Liczności produktów  │      │ Mleko 3,2%           │
│ Cena, ilość, akcje   │      │ Od … zł / 1 l        │
│ Oferta sieci A       │      │ Ilość i dodawanie    │
│ Oferta sieci B       │      │ [Produkty i ceny ▾]  │
└──────────────────────┘      └──────────────────────┘
```

### 2. Dodawanie produktu do listy

**Przed:** użytkownik ręcznie wpisuje ilość, odczytuje jednostkę i naciska Dodaj. **Po:** może wybrać 500/1000/2000 g lub ml albo 1/2/5 szt.; nadal może wpisać własną wartość. Widzi docelową listę, a po zapisie potwierdzenie z ilością. Cel: szybkie dodawanie bez konieczności otwierania klawiatury. Wartości oznaczają zapotrzebowanie, a nie liczbę opakowań. Wybór konkretnego wariantu nadal działa po rozwinięciu ofert.

```text
PRZED                         PO
┌──────────────────────┐      ┌──────────────────────┐
│ Mleko 3,2%           │      │ Mleko 3,2%           │
│ Ilość: [        ] ml │      │ Ilość: [2000    ] ml │
│ Klawiatura ekranowa  │      │ [500] [1000] [2000]  │
│ Lista: Zakupy        │      │ Lista: Zakupy        │
│ [Dodaj grupę]        │      │ [Dodaj grupę]        │
│                      │      │ Dodano 2000 ml       │
└──────────────────────┘      └──────────────────────┘
```

### 3. Porównanie koszyka

**Przed:** użytkownik przewija szczegóły produktów każdej sieci, aby porównać sumy. **Po:** najpierw widzi krótkie karty sieci, pełne wyceny od najtańszej, dopłatę względem minimum oraz liczbę wycenionych pozycji. Niepełne wyceny są na końcu i nadal nie uczestniczą w rankingu. Rozwija produkty i warunki promocji dla wybranej sieci. Cel: szybszy wybór bez sugerowania, że niepełna suma oznacza tańszy koszyk.

```text
PRZED                         PO
┌──────────────────────┐      ┌──────────────────────┐
│ Sieć A: 48 zł        │      │ Sieć B: 42 zł • 8/8  │
│ Produkt 1, szczegóły │      │ Najtańszy pełny      │
│ Produkt 2, promocja  │      │ [Produkty i warunki] │
│ Produkt 3…           │      │ Sieć A: 48 zł • 8/8  │
│ Sieć B: 42 zł        │      │ O 6 zł więcej        │
│ Produkt 1…           │      │ Sieć C: niepełna 6/8 │
└──────────────────────┘      └──────────────────────┘
```

Informacja o cenach sieciowych, założeniu posiadania kart oraz braku gwarancji ceny w konkretnej placówce pozostaje widoczna nad porównaniem. Szczegóły nadal zawierają daty cen i warunki promocji.

### 4. Mapa i przegląd sklepów

**Przed:** użytkownik szuka sklepu na mapie i naciska znacznik. **Po:** może przełączyć Mapę na Listę, przeglądać nazwy i adresy oraz używać tych samych filtrów sieci i wyszukiwania. Po uzyskaniu lokalizacji lista sortuje sklepy według odległości w linii prostej. Wybranie wiersza otwiera sklep na mapie, skąd użytkownik uruchamia istniejącą nawigację. Cel: wygodniejsze wybieranie sklepu przy wielu znacznikach i na małym ekranie. Lokalizacja jest opcjonalna.

```text
PRZED                         PO
┌──────────────────────┐      ┌──────────────────────┐
│ Miasto / adres       │      │ Miasto / adres       │
│ Filtry sieci         │      │ [Mapa] [Lista ✓]     │
│                      │      │ Filtry sieci         │
│   •  •  MAPA •       │      │ Sklep A • adres      │
│       •              │      │ 0,8 km w linii prost.│
│ [Karta po kliknięciu]│      │ [Pokaż na mapie →]   │
└──────────────────────┘      └──────────────────────┘
```

Lista korzysta z wirtualizacji, aby nie renderować wszystkich sklepów naraz. Przełączenie widoku zachowuje filtry i wybrany sklep.

## Zrzuty wdrożonych widoków

Poniższe zrzuty pochodzą z przeglądarkowego podglądu aplikacji przy szerokości 320 lub 390 px, z danymi testowymi. Pokazują układ mobilny; nie dokumentują systemowego okna zapisu na telefonie.

- [Eksport listy](ui-ux-1-3/eksport.png)
- [Wyszukiwanie i szybkie dodawanie](ui-ux-1-3/wyszukiwanie-dodawanie.png)
- [Porównanie koszyka](ui-ux-1-3/porownanie.png)
- [Lista sklepów](ui-ux-1-3/lista-sklepow.png)

## Weryfikacja techniczna

Testy: `tests/shopping-export.test.mjs` (format, nazwy, jednostki, polskie znaki); `tests/shopping-export-native.test.mjs` (rzeczywisty serwis eksportu z atrapami modułów Androida/iOS: zapis, UTF-8, MIME, anulowanie, błędy i sprzątanie pliku tymczasowego); `tests/browser/export-ux.spec.ts` (schowek i pobrany TXT, pusta lista, ranking wycen i wybór sklepu); `tests/browser/catalog-v1.spec.ts` (szybka ilość, czyszczenie, warianty i dostępność); istniejące testy koszyka i mapy. Zaliczone testy web i testy z atrapami nie zastępują protokołu odbioru na urządzeniach powyżej.

Weryfikacja 8 grudnia 2026: pełny zestaw jednostkowy przed dodaniem testów adapterów — 154 zaliczone, 1 pominięty; dodatkowe 5 testów adapterów — zaliczone. Wszystkie 38 wybranych scenariuszy przeglądarkowych zaliczono łącznie w głównym przebiegu i powtórzeniach. Powtórzenia uwzględniały dłuższe oczekiwanie na mapę i gotową pamięć podręczną Metro. Kontrola typów oraz lint zmienionych plików przeszły. Pełny lint projektu wskazuje istniejące błędy `react-hooks/refs` w `src/features/leaflets/ReaderScreen.tsx`, poza zakresem tych zmian.

Dokumentacja użytych API dla Expo SDK 58: [Clipboard](https://docs.expo.dev/versions/v58.0.0/sdk/clipboard/), [FileSystem](https://docs.expo.dev/versions/v58.0.0/sdk/filesystem/), [Storage Access Framework](https://docs.expo.dev/versions/v58.0.0/sdk/filesystem-legacy/), [Sharing](https://docs.expo.dev/versions/v58.0.0/sdk/sharing/).
