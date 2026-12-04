// Konfiguracja testowej porównywarki SMARTCART. Bazę wybiera się na ekranie logowania, a nagłówek zawsze pokazuje,
// z którą bazą rozmawia prototyp (zielony znacznik = baza podglądu zespołu, pomarańczowy = lokalna baza testowa).
//
// Wpisujemy tu tylko klucze PUBLICZNE (sb_publishable_…). Nigdy klucza service_role / sb_secret_ ani hasła do bazy.
// Bazy produkcyjnej celowo tu nie ma: prototyp służy do oglądania danych, z którymi pracujemy (import, rodzaje, wyszukiwarka).
window.SMARTCART_KONFIG = {
  bazy: {
    podglad: {
      nazwa: 'Baza podglądu zespołu (kopia lokalnej, nie produkcja)',
      znacznik: 'PODGLĄD ZESPOŁU', rodzaj: 'podglad',
      url: 'https://zvtbudgrytiubhazpfeb.supabase.co',
      kluczPubliczny: 'sb_publishable_o1JDIDQm0UR2nP1b5DrgMQ_KzuPfm3E',
    },
    lokalna: {
      nazwa: 'Lokalna baza testowa (supabase start)',
      url: 'http://127.0.0.1:54321',
      // "Publishable key" z wyniku: npx supabase status (w folderze lokalnej bazy)
      kluczPubliczny: '',
    },
  },
  domyslna: 'podglad',
};
