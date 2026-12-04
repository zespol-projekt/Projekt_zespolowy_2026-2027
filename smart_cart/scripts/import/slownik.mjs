// Przypisanie nazwy produktu do produktu bazowego - wierne przeniesienie assign_base_product_fast
// z base_dictionary.py (reguły w slownik-produktow-bazowych.json, kolejność ma znaczenie).
import fs from 'node:fs';

const SLOWNIK = JSON.parse(fs.readFileSync(new URL('./slownik-produktow-bazowych.json', import.meta.url), 'utf8'));
// Rozszerzenie (19.11.2026): nowe produkty bazowe "pozostałe …" sprawdzane dopiero po regułach oryginalnych.
export const ROZSZERZENIE = JSON.parse(fs.readFileSync(new URL('./slownik-rozszerzenie.json', import.meta.url), 'utf8')).reguly;

// Python (re, str) traktuje polskie litery jako znaki słowa w \b; JavaScript nie. Zamieniamy \b na granicę Unicode.
// Granica jest jednostronna (szybka): przed słowem "nie poprzedza go litera", po słowie "nie następuje litera".
// Znaki słowa jak w Pythonie dla tekstów polskich: litery łacińskie z diakrytykami, cyfry i '_'.
const LITERA = 'A-Za-z0-9_\u00C0-\u024F';
const POCZATEK = `(?<![${LITERA}])`;
const KONIEC = `(?![${LITERA}])`;
export function wyrazenie(wzorzec) {
  const wynik = wzorzec.replace(/\\b/g, (_, pozycja) => {
    const nastepny = wzorzec[pozycja + 2];
    return nastepny === undefined || nastepny === '|' || nastepny === ')' ? KONIEC : POCZATEK;
  });
  return new RegExp(wynik, 'i');
}

const CZARNA_LISTA = wyrazenie(SLOWNIK.czarna_lista);
// Uzupełnienie czarnej listy po przeglądzie importu z 19.11.2026 (np. worki "Magnum" trafiały do lodów).
const DODATKOWE_WYKLUCZENIA = wyrazenie(String.raw`\b(worki|worek na|woda perfumowana|woda toaletowa|perfumy|zabawka|zestaw prezentowy|lego|zeszyt|kitten|puppy|animonda|royal canin|perfect fit|gourmet gold|gra|gry|puzzle|trefl|klocki|kredki|długopis|dlugopis|kubek|termos|ekspres do|patelnia|garnek)\b`);
// Alkohol nie jest importowany (decyzja z 19.11.2026), także piwo bezalkoholowe. Ocet winny zostaje.
const ALKOHOL = wyrazenie(String.raw`\b(piwo|piwa|wino|wina|wódka|wodka|likier|whisky|whiskey|bourbon|rum|gin|nalewka|cydr|cider|prosecco|szampan|brandy|koniak|cognac|radler|tequila|wermut|vermouth|aperol|martini|alkohol\w*|browar|porter|lager|stout|pils|koźlak|kozlak|ipa)\b`);
const OCET = wyrazenie(String.raw`\bocet\b`);
const PRZETWORZONE = wyrazenie(SLOWNIK.przetworzone_nie_swieze);
const REGULY = [...SLOWNIK.reguly, ...ROZSZERZENIE].map(r => ({
  nazwa: r.nazwa,
  kategoria: r.kategoria,
  must: wyrazenie(r.must.join('|')),
  also: r.also.length ? wyrazenie(r.also.join('|')) : null,
  exc: r.exc.map(p => p.trim()).filter(Boolean).length
    ? wyrazenie(r.exc.map(p => p.trim()).filter(Boolean).map(p => String.raw`\b` + p).join('|')) : null,
}));

/** Zwraca { nazwa, kategoria } produktu bazowego albo null, gdy nazwa nie pasuje do żadnej reguły. */
export function produktBazowy(nazwaProduktu) {
  const n = String(nazwaProduktu ?? '').trim();
  if (!n || CZARNA_LISTA.test(n) || DODATKOWE_WYKLUCZENIA.test(n) || niespozywczaNazwa(n) || (ALKOHOL.test(n) && !OCET.test(n))) return null;
  for (const r of REGULY) {
    if (r.kategoria === 'Warzywa i Owoce' && r.nazwa !== SLOWNIK.wyjatek_swieze && PRZETWORZONE.test(n)) continue;
    if (r.exc && r.exc.test(n)) continue;
    if (!r.must.test(n)) continue;
    if (r.also && !r.also.test(n)) continue;
    // Piwo nie jest importowane (19.11.2026) - także rozpoznane po samej marce, bez słowa "piwo".
    if (r.nazwa.startsWith('Piwo')) return null;
    return { nazwa: r.nazwa, kategoria: r.kategoria };
  }
  return null;
}

// Produkty niespożywcze, które źródła wrzucają do kategorii spożywczych (30.11.2026): maszynki do golenia w wędlinach,
// kosmetyki, chemia, zabawki, kwiaty, naczynia. Pomijane w imporcie z osobnym powodem ("niespozywcza_nazwa").
// Ten sam zakres w SQL: migracja 20261130000200_non_food_cleanup.sql (przeniesienie już zapisanych produktów).
const NIESPOZYWCZE_NAZWY = wyrazenie(String.raw`\b(gillette|wilkinson|polsilver|bic|golen\w*|żyletk\w*|maszynk\w* (jednorazow\w*|do golenia)|wkład\w* (wymienn\w*|do maszynki)|ostrza wymienne|nivea|garnier|bielenda|pantene|gliss|wella|old spice|hiskin|slim extreme|płatki (pod oczy|na tkaninie|redukujące)|maska (upiększająca|na usta|do twarzy|do włosów)|lakier do włosów|akcesoriami do włosów|tonik (dla cery|do twarzy|w mgiełce|zwężający|matujący|przeciw\w*)|wkładki higieniczne|podpaski|ręcznik|płyn do (zmiękczania|usuwania)|płyn uniwersalny|cillit bang|ajax|silan|spray zero|pop reveal|polly pocket|littlest pet shop|my little pony|jurassic world|magic box|monster truck\w*|lalka|minifigurk\w*|figurka (podstawowa|kolekcjonerska|tekstylna|led|domek|z akcesoriami)|zestaw do zabawy|kalendarz przygód|kalendarz adwentowy (z akcesoriami|z ludzikami|hiskin|pok[eé]mon)|choinka led|czapka mikołaja|mikołaj stojący|dynia ozdobna|bukiet go[zź]dzik\w*|go[zź]dziki bukiet|kwiat (bukiet|kompozycja)|monstera|szklanka do|bulionówka|chlebak|torba na cukierki|pokarm dla ryb|herbitussin|moller'?s|zakreślacz|wader|aqua gelz|galaretka kąpielowa|bruno banani|bokserk\w*|dziad\S* do orzechów)\b`);
// Marki zabawek: niespożywcze tylko bez słowa o jedzeniu i bez gramatury („DESER MONTE BARBIE/HOT WHEELS 125 G” zostaje).
const ZABAWKI = wyrazenie(String.raw`\b(hot wheels|barbie|minecraft|pok[eé]mon|psi patrol|paw patrol|funko|figurka|figurki)\b`);
const JEDZENIE = wyrazenie(String.raw`\b(sok|napój|nap|deser|lody|jogurt|makaron|płatki|ciast\w*|kakao|dżem\w*|żelki|lizak\w*|posypka|lukier|syrop|mus|ser|kanapka|babeczk\w*|czekolad\w*|cukierk\w*|krówk\w*|baton\w*|pralin\w*|pomarańcze|mandarynki|herbat\w*|kawa|karm\.?|nadz\.?|mikołaj\w*|zając|renifer|elf|bunny|kinder|goplana|milka|wedel|lindt|merci|deliss|inco|wolność|zozole|magnetic|mieszko)\b|\d\s*(g|kg|ml|l)\b`);
export const niespozywczaNazwa = nazwa => {
  const n = String(nazwa ?? '');
  return NIESPOZYWCZE_NAZWY.test(n) || (ZABAWKI.test(n) && !JEDZENIE.test(n));
};

export const ZRODLO_SLOWNIKA = { plik: SLOWNIK.zrodlo, sha256: SLOWNIK.sha256, reguly: REGULY.length, rozszerzenie: ROZSZERZENIE.length };

// Kategorie źródeł, których nie importujemy niezależnie od nazwy produktu.
const NIESPOZYWCZE = /chemia|kosmetyk|higien|dla zwierz|dom i ogr|odzie|przemys|zabawk|elektron|alkohol|apteka|zdrowie/i;
export const kategoriaNiespozywcza = kategoria => NIESPOZYWCZE.test(String(kategoria ?? ''));
