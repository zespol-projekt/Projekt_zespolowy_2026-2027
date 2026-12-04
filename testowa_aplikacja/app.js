// Prototyp porównywarki SMARTCART (22.11.2026). Tylko do testów lokalnych; poza repozytorium aplikacji.
// Korzysta wyłącznie z publicznego API: Supabase Auth (logowanie) i RPC katalogu z docs/api-katalogu.md
// (catalog_tree, catalog_branch, catalog_search, catalog_group, compare_basket). Niczego nie zapisuje w bazie:
// koszyk jest tylko w tej przeglądarce (localStorage).
(function () {
  'use strict';

  // ---------- Czyste funkcje (testowane w test.mjs) ----------
  const zl = v => (v === null || v === undefined || v === '' ? '—' : Number(v).toFixed(2).replace('.', ',') + ' zł');
  const dataPl = iso => {
    if (!iso) return '';
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return '';
    return d.toLocaleDateString('pl-PL', { timeZone: 'Europe/Warsaw', day: '2-digit', month: '2-digit', year: 'numeric' });
  };
  const ilosc = (q, u) => {
    if (q === null || q === undefined) return '';
    const n = Number(q);
    if (u === 'ml') return n >= 1000 ? `${String(n / 1000).replace('.', ',')} l` : `${n} ml`;
    if (u === 'g') return n >= 1000 ? `${String(n / 1000).replace('.', ',')} kg` : `${n} g`;
    return `${n} szt`;
  };
  // Podpis daty ceny regularnej - ta sama reguła co w odpowiedziach dla Radka.
  function podpisDaty(zrodlo, data) {
    if (zrodlo === 'wyliczona_z_promocji') return { tekst: 'cena wyliczona z promocji', klasa: 'czerwony' };
    if (!data || zrodlo === 'kodyzbiedry') return { tekst: 'data ceny nieznana', klasa: 'zolty' };
    return { tekst: `cena widziana ${dataPl(data)}`, klasa: '' };
  }
  // Pozycje koszyka -> p_items dla compare_basket.
  function pozycjeDoPorownania(koszyk) {
    return koszyk.map(p => (p.type_id
      ? { id: p.id, type_id: p.type_id, quantity: Number(p.quantity), unit: p.unit, store_choices: p.store_choices ?? {} }
      : { id: p.id, group_id: p.group_id, quantity: Number(p.quantity), unit: p.unit,
          selected_product_id: p.selected_product_id ?? null, extra_store_ids: p.extra_store_ids ?? [] }));
  }
  // Skąd produkt w sieci (pozycja-rodzaj w compare_basket).
  const WYBOR = { cheapest: ['najtańszy', 'zielony'], selected: ['Twój wybór', 'niebieski'], same_product: ['ten sam co w innej sieci', 'niebieski'] };
  // Ilość: dla sztuk liczba całkowita, dla g/ml do 2 miejsc; zakres jak w compare_basket.
  function poprawnaIlosc(q, u) {
    const n = Number(String(q).replace(',', '.'));
    if (!Number.isFinite(n) || n <= 0 || n > 100000) return null;
    if (u === 'szt' && !Number.isInteger(n)) return null;
    return Math.round(n * 100) / 100;
  }
  function kluczPublicznyOk(k) {
    if (!k) return false;
    if (/^sb_secret_/i.test(k)) return false;
    if (/^sb_publishable_/i.test(k)) return true;
    // Starszy klucz JWT: dopuszczamy tylko rolę anon.
    try { return JSON.parse(atob(k.split('.')[1].replace(/-/g, '+').replace(/_/g, '/'))).role === 'anon'; } catch { return false; }
  }
  window.SMARTCART_TEST = { zl, dataPl, ilosc, podpisDaty, pozycjeDoPorownania, poprawnaIlosc, kluczPublicznyOk };
  if (typeof document === 'undefined' || !document.getElementById('aplikacja')) return;

  // ---------- Stan ----------
  const $ = id => document.getElementById(id);
  const konfig = window.SMARTCART_KONFIG || {};
  // Bazy z konfiguracja.js: { bazy: { chmura: {nazwa,url,kluczPubliczny}, lokalna: {...} }, domyslna }.
  // Starszy zapis { url, kluczPubliczny } traktujemy jako jedną bazę.
  const bazy = konfig.bazy || { chmura: { nazwa: 'Wspólna baza (chmura)', url: konfig.url || '', kluczPubliczny: konfig.kluczPubliczny || '' } };
  const LS_KOSZYK = 'smartcart-test-koszyk', SS_SESJA = 'smartcart-test-sesja', LS_POLACZENIE = 'smartcart-test-polaczenie';
  const bezUkosnika = u => String(u || '').trim().replace(/\/+$/, '');
  const czyLokalna = u => /^https?:\/\/(127\.0\.0\.1|localhost|\[::1\])(:\d+)?(\/|$)/i.test(bezUkosnika(u));
  let polaczenie = (() => { try { return JSON.parse(localStorage.getItem(LS_POLACZENIE)) || {}; } catch { return {}; } })();
  if (!polaczenie.url) {
    const d = bazy[konfig.domyslna] || Object.values(bazy)[0] || {};
    polaczenie = { url: d.url || '', klucz: d.kluczPubliczny || '' };
  }
  const url = () => bezUkosnika(polaczenie.url);
  const klucz = () => polaczenie.klucz || '';
  // Sesja i koszyk należą do jednej bazy: po zmianie adresu stara sesja nie jest używana,
  // a każda baza ma własny koszyk (lokalny import może dodać produkty, których nie ma w chmurze).
  let sesja = (() => { try { const x = JSON.parse(sessionStorage.getItem(SS_SESJA)); return x && x.url === url() ? x : null; } catch { return null; } })();
  const kluczKoszyka = () => `${LS_KOSZYK}|${url()}`;
  const wczytajKoszyk = () => { try { return JSON.parse(localStorage.getItem(kluczKoszyka())) || []; } catch { return []; } };
  let koszyk = wczytajKoszyk();
  let widok = null; // { typ: 'galaz', slug, nazwa } | { typ: 'szukaj', q }
  const LS_RODZAJE = 'smartcart-test-rodzaje';
  let zRodzajami = (() => { try { return localStorage.getItem(LS_RODZAJE) !== 'nie'; } catch { return true; } })();
  let kontrolerListy = null;
  const zapiszKoszyk = () => { try { localStorage.setItem(kluczKoszyka(), JSON.stringify(koszyk)); } catch { /* bez zapisu */ } };
  function pokazZnacznikBazy() {
    const z = $('znacznikBazy');
    const lok = czyLokalna(url());
    // Wpis w konfiguracja.js może podać własny znacznik i kolor (np. baza podglądu dla zespołu).
    const wpis = Object.values(bazy).find(b => bezUkosnika(b.url) === url()) || {};
    z.textContent = wpis.znacznik || (lok ? 'LOKALNA BAZA TESTOWA' : 'WSPÓLNA BAZA');
    z.className = `znacznik-bazy ${/^(lokalna|wspolna|podglad)$/.test(wpis.rodzaj || '') ? wpis.rodzaj : (lok ? 'lokalna' : 'wspolna')}`;
    z.title = url();
    z.hidden = !url();
  }

  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const el = (html) => { const t = document.createElement('template'); t.innerHTML = html.trim(); return t.content.firstElementChild; };

  // ---------- Supabase: logowanie i RPC ----------
  async function auth(sciezka, cialo) {
    const r = await fetch(`${url()}/auth/v1/${sciezka}`, {
      method: 'POST', headers: { apikey: klucz(), 'Content-Type': 'application/json' }, body: JSON.stringify(cialo),
    });
    const dane = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(dane.error_description || dane.msg || dane.message || `Błąd logowania (HTTP ${r.status})`);
    return dane;
  }
  function ustawSesje(d) {
    sesja = { url: url(), access: d.access_token, refresh: d.refresh_token, wygasa: Date.now() + (d.expires_in || 3600) * 1000, email: d.user?.email ?? sesja?.email };
    try { sessionStorage.setItem(SS_SESJA, JSON.stringify(sesja)); } catch { /* bez zapisu */ }
  }
  async function odswiezSesje() {
    if (!sesja?.refresh) throw new Error('Sesja wygasła - zaloguj się ponownie.');
    ustawSesje(await auth('token?grant_type=refresh_token', { refresh_token: sesja.refresh }));
  }
  async function rpc(funkcja, parametry, signal, ponowiono = false) {
    if (sesja && Date.now() > sesja.wygasa - 60000 && !ponowiono) await odswiezSesje();
    const r = await fetch(`${url()}/rest/v1/rpc/${funkcja}`, {
      method: 'POST', signal,
      headers: { apikey: klucz(), Authorization: `Bearer ${sesja?.access}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(parametry || {}),
    });
    if (r.status === 401 && !ponowiono) { await odswiezSesje(); return rpc(funkcja, parametry, signal, true); }
    const dane = await r.json().catch(() => null);
    if (!r.ok) {
      const blad = new Error(dane?.message || `Błąd API (HTTP ${r.status})`);
      blad.status = r.status;
      throw blad;
    }
    return dane;
  }

  // ---------- Ekrany ----------
  function pokazLogowanie(komunikat) {
    $('aplikacja').hidden = true; $('konto').hidden = true; $('ekranLogowania').hidden = false;
    const wybor = $('polBaza');
    wybor.innerHTML = Object.entries(bazy).map(([id, b]) => `<option value="${esc(id)}">${esc(b.nazwa || id)}</option>`).join('')
      + '<option value="">inny adres (wpisz niżej)</option>';
    const pasuje = Object.entries(bazy).find(([, b]) => bezUkosnika(b.url) === url());
    wybor.value = pasuje ? pasuje[0] : '';
    $('polUrl').value = url(); $('polKlucz').value = klucz();
    pokazZnacznikBazy();
    $('bladLogowania').hidden = !komunikat; $('bladLogowania').textContent = komunikat || '';
  }
  async function pokazAplikacje() {
    $('ekranLogowania').hidden = true; $('aplikacja').hidden = false; $('konto').hidden = false;
    $('trybRodzaje').checked = zRodzajami;
    $('kontoEmail').textContent = sesja?.email || '';
    pokazZnacznikBazy();
    rysujKoszyk();
    await wczytajDrzewo();
  }

  $('polBaza').addEventListener('change', () => {
    const b = bazy[$('polBaza').value];
    if (b) { $('polUrl').value = b.url || ''; $('polKlucz').value = b.kluczPubliczny || ''; }
  });
  $('formLogowania').addEventListener('submit', async e => {
    e.preventDefault();
    const k = $('polKlucz').value.trim();
    if (!kluczPublicznyOk(k)) { pokazLogowanie('To nie jest klucz publiczny (sb_publishable_…). Nie używaj klucza service_role / sb_secret_.'); return; }
    polaczenie = { url: bezUkosnika($('polUrl').value), klucz: k };
    try { localStorage.setItem(LS_POLACZENIE, JSON.stringify(polaczenie)); } catch { /* bez zapisu */ }
    koszyk = wczytajKoszyk();
    try {
      ustawSesje(await auth('token?grant_type=password', { email: $('polEmail').value.trim(), password: $('polHaslo').value }));
      $('polHaslo').value = '';
      await pokazAplikacje();
    } catch (err) { pokazLogowanie(err.message); }
  });
  $('wyloguj').addEventListener('click', () => {
    fetch(`${url()}/auth/v1/logout`, { method: 'POST', headers: { apikey: klucz(), Authorization: `Bearer ${sesja?.access}` } }).catch(() => {});
    sesja = null; try { sessionStorage.removeItem(SS_SESJA); } catch { /* */ }
    pokazLogowanie();
  });

  // ---------- Drzewo kategorii ----------
  const STATUS = { reviewed: ['sprawdzone', 'zielony'], in_progress: ['w toku', 'zolty'], preliminary: ['wstępne', ''] };
  async function wczytajDrzewo() {
    const kont = $('drzewoLista');
    try {
      const d = await rpc('catalog_tree');
      kont.className = '';
      kont.replaceChildren(...d.categories.map(k => {
        const blok = el(`<div class="kategoria"><button><span>${esc(k.name)}</span><span class="znaczek">${k.product_count}</span></button><div class="podkategorie" hidden></div></div>`);
        const pod = blok.querySelector('.podkategorie');
        blok.querySelector('button').addEventListener('click', () => { pod.hidden = !pod.hidden; });
        for (const s of k.children) {
          const [st, kl] = STATUS[s.verification_status] || [s.verification_status, ''];
          const b = el(`<button ${s.has_items ? '' : 'disabled'} data-slug="${esc(s.slug)}"><span>${esc(s.name)}</span>
            <span><span class="znaczek ${kl}">${esc(st)}</span> <span class="znaczek">${s.product_count}</span></span></button>`);
          b.addEventListener('click', () => {
            document.querySelectorAll('.podkategorie button.aktywna').forEach(x => x.classList.remove('aktywna'));
            b.classList.add('aktywna');
            $('szukaj').value = ''; $('szukajInfo').textContent = '';
            widok = { typ: 'galaz', slug: s.slug, nazwa: `${k.name} → ${s.name}`, status: s.verification_status };
            wczytajListe(0);
          });
          pod.append(b);
        }
        return blok;
      }));
    } catch (err) {
      if (err.status === 401 || err.status === 403) { pokazLogowanie(err.message); return; }
      kont.innerHTML = `<p class="blad">${esc(err.message)}</p>`;
    }
  }

  // ---------- Lista: gałąź albo wyniki wyszukiwania ----------
  let opoznienie = null;
  $('szukaj').addEventListener('input', () => {
    clearTimeout(opoznienie);
    opoznienie = setTimeout(() => {
      const q = $('szukaj').value.trim();
      if (!q) { $('szukajInfo').textContent = ''; return; }
      document.querySelectorAll('.podkategorie button.aktywna').forEach(x => x.classList.remove('aktywna'));
      widok = { typ: 'szukaj', q };
      wczytajListe(0);
    }, 300);
  });

  async function wczytajListe(offset) {
    const lista = $('lista');
    kontrolerListy?.abort();
    kontrolerListy = new AbortController();
    const start = performance.now();
    if (offset === 0) lista.innerHTML = '<p class="ladowanie">Ładowanie…</p>';
    try {
      const d = widok.typ === 'galaz'
        ? await rpc('catalog_branch', { p_subcategory: widok.slug, p_limit: 30, p_offset: offset, ...(zRodzajami ? { p_with_types: true } : {}) }, kontrolerListy.signal)
        : await rpc('catalog_search', { p_query: widok.q, p_limit: 30, p_offset: offset, ...(zRodzajami ? { p_with_types: true } : {}) }, kontrolerListy.signal);
      const ms = Math.round(performance.now() - start);
      if (offset === 0) {
        const naglowek = widok.typ === 'galaz'
          ? `<h2>${esc(widok.nazwa)}</h2>${widok.status === 'reviewed' ? '' : '<p class="uwaga">Dane wstępne: grupy zamienników w tej podkategorii nie są jeszcze sprawdzone.</p>'}`
          : `<h2>Wyniki: „${esc(widok.q)}”</h2>`;
        lista.innerHTML = `${naglowek}<p class="opis">${d.total} wyników · ${ms} ms</p><div class="elementy"></div>`;
        if (widok.typ === 'szukaj') $('szukajInfo').textContent = `${d.total} wyników`;
      }
      lista.querySelector('.wiecej')?.remove();
      const elementy = lista.querySelector('.elementy');
      if (!d.items.length && offset === 0) elementy.innerHTML = '<p class="opis">Nic nie znaleziono.</p>';
      for (const it of d.items) elementy.append(rysujElement(it));
      if (d.offset + d.limit < d.total) {
        const b = el(`<button class="drugorzedny wiecej">Pokaż więcej (${d.total - d.offset - d.items.length})</button>`);
        b.addEventListener('click', () => wczytajListe(d.offset + d.limit));
        lista.append(b);
      }
    } catch (err) {
      if (err.name === 'AbortError') return;
      if (err.status === 401 || err.status === 403) { pokazLogowanie(err.message); return; }
      lista.innerHTML = `<p class="blad">${esc(err.message)}</p>`;
    }
  }

  function rysujElement(it) {
    if (it.kind === 'type') return rysujRodzaj(it);
    const pf = it.price_from;
    const rodzaj = it.kind === 'group' ? (it.product_count === 1 ? 'grupa · 1 produkt' : 'grupa zamienników') : 'pojedynczy produkt';
    const e = el(`<div class="element">
      <div><div class="nazwa">${esc(it.name)}</div>
        <div class="liczby"><span class="znaczek ${it.kind === 'group' ? 'zielony' : ''}">${rodzaj}</span>
          ${it.kind === 'product' ? (it.product_type ? `<button class="drugorzedny maly wRodzaju">w rodzaju: ${esc(it.product_type.name)} →</button>` : '<span class="znaczek">bez rodzaju</span>') : ''}
          ${it.product_count} prod. · ${it.offer_count} ofert · ${it.store_count} sieci · cena dziś w ${it.stores_with_price_today}</div></div>
      <div class="cena">${pf ? `od ${zl(pf.unit_price)}/${esc(pf.unit_price_per.replace('1 ', ''))}<small>${esc(pf.store.name)} · ${zl(pf.package_price)} za ${ilosc(pf.package_quantity, pf.package_unit)}</small>` : '<small>dziś brak ceny</small>'}</div>
      <div class="akcje">
        <button class="drugorzedny maly szczegoly">${it.product_count === 1 ? 'Karta produktu' : 'Produkty i ceny'}</button>
        <input type="number" min="0" step="${it.unit === 'szt' ? 1 : 'any'}" value="${it.default_quantity}"> <span class="opis">${esc(it.unit)}</span>
        <button class="maly dodaj">Dodaj do koszyka</button>
      </div></div>`);
    e.querySelector('.szczegoly').addEventListener('click', () => pokazGrupe(it));
    e.querySelector('.wRodzaju')?.addEventListener('click', () => pokazRodzaj({ type_id: it.product_type.type_id, name: it.product_type.name }, null, 0));
    e.querySelector('.dodaj').addEventListener('click', () => {
      const q = poprawnaIlosc(e.querySelector('input').value, it.unit);
      if (q === null) { alertNaElemencie(e, 'Podaj poprawną ilość' + (it.unit === 'szt' ? ' (liczba całkowita)' : '')); return; }
      dodajDoKoszyka({ group_id: it.group_id, name: it.name, unit: it.unit, quantity: q });
    });
    return e;
  }
  // Rodzaj produktu: ilość w jednostce rodzaju albo w sztukach (= typowe opakowanie).
  function rysujRodzaj(it) {
    const pf = it.price_from;
    const typowe = it.typical_package ? ilosc(it.typical_package, it.unit) : null;
    const e = el(`<div class="element rodzaj${it.parent ? ' smak' : ''}">
      <div><div class="nazwa">${esc(it.name)}${it.subtype_count ? ' <span class="opis">— dowolny wariant</span>' : ''}</div>
        <div class="liczby"><span class="znaczek niebieski">rodzaj produktu</span>
          ${it.subtype_count ? `<span class="znaczek zielony">najtańszy z ${it.subtype_count} wariantów</span>` : ''}
          ${it.parent ? `<span class="znaczek zielony">wariant: ${esc(it.parent.name)}</span>` : ''}
          ${it.product_count} prod. · ${it.store_count} sieci · cena dziś w ${it.stores_with_price_today}${typowe ? ` · typowe opakowanie ${esc(typowe)}` : ''}</div></div>
      <div class="cena">${pf ? `od ${zl(pf.unit_price)}/${esc(pf.unit_price_per.replace('1 ', ''))}<small>${esc(pf.store.name)} · ${zl(pf.package_price)} za ${ilosc(pf.package_quantity, pf.package_unit)}</small>` : '<small>dziś brak ceny</small>'}</div>
      <div class="akcje">
        <button class="drugorzedny maly szczegoly">Produkty od najtańszego</button>
        <input type="number" min="0" step="any" value="${it.unit === 'szt' ? 1 : it.default_quantity}">
        <select>${it.unit === 'szt' ? '<option value="szt">szt</option>' : `<option value="${esc(it.unit)}">${esc(it.unit)}</option><option value="szt">szt (opakowania)</option>`}</select>
        <button class="maly dodaj">Dodaj do koszyka</button>
      </div></div>`);
    const pole = e.querySelector('input'), jedn = e.querySelector('select');
    jedn.addEventListener('change', () => { pole.value = jedn.value === 'szt' ? 1 : it.default_quantity; });
    e.querySelector('.szczegoly').addEventListener('click', () => pokazRodzaj(it, null, 0));
    e.querySelector('.dodaj').addEventListener('click', () => {
      const q = poprawnaIlosc(pole.value, jedn.value);
      if (q === null) { alertNaElemencie(e, 'Podaj poprawną ilość' + (jedn.value === 'szt' ? ' (liczba całkowita)' : '')); return; }
      dodajDoKoszyka({ type_id: it.type_id, name: it.name, unit: jedn.value, type_unit: it.unit, quantity: q, store_choices: {} });
    });
    return e;
  }
  function alertNaElemencie(e, tekst) {
    e.querySelector('.akcje .blad')?.remove();
    const p = el(`<span class="blad">${esc(tekst)}</span>`);
    e.querySelector('.akcje').append(p);
    setTimeout(() => p.remove(), 3000);
  }

  // ---------- Okno: grupa z produktami i ofertami ----------
  const okno = $('okno');
  $('oknoZamknij').addEventListener('click', () => okno.close());
  function otworzOkno(tytul, tresc) { $('oknoTytul').textContent = tytul; $('oknoTresc').replaceChildren(tresc); if (!okno.open) okno.showModal(); }

  async function pokazGrupe(it) {
    otworzOkno(it.name, el('<p class="ladowanie">Ładowanie…</p>'));
    try {
      const d = await rpc('catalog_group', { p_group_id: it.group_id });
      const kont = el('<div></div>');
      const sciezka = d.group.path ? `${d.group.path.category.name} → ${d.group.path.subcategory.name}` : '';
      kont.append(el(`<p class="opis">${esc(sciezka)} · ${d.products.length} produktów · jednostka porównania: ${esc(d.group.unit)}</p>`));
      for (const p of d.products) kont.append(rysujProdukt(p, d.group));
      otworzOkno(it.name, kont);
    } catch (err) {
      otworzOkno(it.name, el(`<p class="${err.status === 404 ? 'uwaga' : 'blad'}">${err.status === 404 ? 'Brak ofert w tej chwili.' : esc(err.message)}</p>`));
    }
  }
  async function pokazRodzaj(it, sklep, offset, kont) {
    if (!kont) otworzOkno(it.name, el('<p class="ladowanie">Ładowanie…</p>'));
    try {
      const d = await rpc('catalog_type', { p_type_id: it.type_id, p_store_id: sklep, p_limit: 20, p_offset: offset });
      if (!kont) {
        kont = el(`<div><p class="opis"></p><div class="smaki"></div>
          <p><label class="filtr">Sieć: <select><option value="">wszystkie</option>${['biedronka', 'lidl', 'kaufland', 'carrefour', 'dino']
            .map(x => `<option value="${x}">${x[0].toUpperCase() + x.slice(1)}</option>`).join('')}</select></label></p><div class="produkty"></div></div>`);
        const f = kont.querySelector('select');
        f.value = it._sklepSlug || '';
        f.addEventListener('change', async () => {
          it._sklepSlug = f.value;
          const id = f.value ? await idSieci(f.value) : null;
          kont.querySelector('.produkty').replaceChildren(); kont.querySelector('.wiecej')?.remove();
          pokazRodzaj(it, id, 0, kont);
        });
        otworzOkno(it.name, kont);
      }
      const t = d.type;
      kont.querySelector('.opis').textContent = `${t.path ? `${t.path.category.name} → ${t.path.subcategory.name} · ` : ''}${d.total} produktów${d.store_id ? ' w tej sieci' : ''} · od najtańszego za ${t.unit === 'szt' ? 'sztukę' : t.unit === 'ml' ? 'litr' : 'kilogram'}`
        + (t.median_unit_price ? ` · mediana ${zl(t.median_unit_price)}/${t.unit === 'szt' ? 'szt' : t.unit === 'ml' ? 'l' : 'kg'} (cena poniżej 40% lub powyżej 300% mediany = podejrzana)` : '');
      if (offset === 0) {
        // Smaki: rodzaj nadrzędny pokazuje swoje smaki (każdy można dodać do koszyka), smak - powrót do wszystkich smaków.
        const smaki = kont.querySelector('.smaki');
        smaki.replaceChildren();
        if (d.subtypes?.length) {
          smaki.append(el(`<h3>Wybierz wariant (smak, marka, typ) <span class="opis">· albo dodaj „${esc(t.name)}” w dowolnym wariancie (najtańszy w każdej sieci)</span></h3>`));
          for (const sub of d.subtypes) smaki.append(rysujRodzaj(sub));
          smaki.append(el('<h3>Wszystkie produkty</h3>'));
        }
        if (t.parent) {
          const b = el(`<button class="drugorzedny maly">← Wszystkie warianty: ${esc(t.parent.name)}</button>`);
          b.addEventListener('click', () => pokazRodzaj({ type_id: t.parent.type_id, name: t.parent.name }, null, 0));
          smaki.append(b);
        }
      }
      const lista = kont.querySelector('.produkty');
      for (const p of d.products) lista.append(rysujProdukt(p, null, it));
      kont.querySelector('.wiecej')?.remove();
      if (d.offset + d.limit < d.total) {
        const b = el(`<button class="drugorzedny wiecej">Pokaż więcej (${d.total - d.offset - d.products.length})</button>`);
        b.addEventListener('click', () => pokazRodzaj(it, sklep, d.offset + d.limit, kont));
        kont.append(b);
      }
    } catch (err) {
      otworzOkno(it.name, el(`<p class="blad">${esc(err.message)}</p>`));
    }
  }
  // id sieci po slugu (z drzewa nie mamy; bierzemy z porównania pustego koszyka nie da się - pytamy catalog_type bez filtra)
  const sieciId = {};
  async function idSieci(slug) {
    if (sieciId[slug]) return sieciId[slug];
    const d = await rpc('compare_basket', { p_items: [] });
    for (const s of d.stores) sieciId[s.store_name.toLowerCase()] = s.store_id;
    return sieciId[slug] ?? null;
  }
  function rysujProdukt(p, grupa, rodzaj) {
    const op = p.package?.quantity ? ilosc(p.package.quantity, p.package.unit) : 'opakowanie nieznane';
    const blok = el(`<div><h3>${esc(p.name)} <span class="opis">· ${esc(op)}${p.ean ? ` · EAN ${esc(p.ean)}` : ''}${p.sale_mode === 'bulk' ? ' · na wagę' : ''}</span></h3>
      ${p.package?.quantity ? '' : '<p class="uwaga">Nieznana gramatura: porównanie koszyka nie wyceni tego produktu.</p>'}
      <table><thead><tr><th>Sieć</th><th>Nazwa w sieci</th><th class="liczba">Regularna</th><th>Promocja</th><th class="liczba">Dziś</th><th class="liczba">Za jedn.</th><th></th></tr></thead><tbody></tbody></table></div>`);
    const tb = blok.querySelector('tbody');
    for (const o of p.offers) {
      const pd = podpisDaty(o.price_source, o.regular_price_observed_at);
      const pr = o.promotion;
      const promo = pr ? `<span class="${pr.applies_today ? 'promo' : 'opis'}">${zl(pr.price)}</span> ${esc(pr.type || '')}${pr.condition ? `<br><span class="opis">${esc(pr.condition)}</span>` : ''}
        <br><span class="opis">${pr.valid_from ? dataPl(pr.valid_from) : '?'} – ${pr.valid_to ? dataPl(pr.valid_to) : '?'}</span>
        ${pr.applies_today ? '<span class="znaczek zielony">naliczana dziś</span>' : '<span class="znaczek">tylko informacja</span>'}
        ${pr.requires_card ? '<span class="znaczek zolty">karta</span>' : ''}${pr.requires_activation ? '<span class="znaczek zolty">aktywacja</span>' : ''}` : '<span class="opis">—</span>';
      const tr = el(`<tr>
        <td>${esc(o.store.name)}</td>
        <td>${esc(o.store_product_name)}</td>
        <td class="liczba">${o.regular_price_status === 'prawdziwa' ? zl(o.regular_price) : '<span class="opis">brak</span>'}
          <br><span class="znaczek ${pd.klasa}" title="źródło: ${esc(o.price_source || '—')}, data w bazie: ${esc(dataPl(o.regular_price_observed_at) || '—')}">${esc(pd.tekst)}</span></td>
        <td>${promo}</td>
        <td class="liczba"><b>${zl(o.price_today)}</b><br><span class="opis">${o.price_today_basis === 'promotion' ? 'z promocji' : o.price_today_basis === 'regular' ? 'regularna' : ''}</span></td>
        <td class="liczba">${o.unit_price_today !== null ? `${zl(o.unit_price_today)}/${esc(o.unit_price_per.replace('1 ', ''))}` : '—'}${o.suspicious ? '<br><span class="znaczek czerwony" title="Cena za kg / l / szt bardzo odbiega od mediany rodzaju - prawdopodobnie błąd w danych. Nie wygrywa jako najtańsza.">podejrzana cena</span>' : ''}</td>
        <td><button class="maly drugorzedny">${rodzaj ? 'Wybierz w tej sieci' : 'Do koszyka'}</button></td></tr>`);
      tr.querySelector('button').addEventListener('click', () => (rodzaj
        ? dodajDoKoszyka({ type_id: rodzaj.type_id, name: rodzaj.name, unit: rodzaj.unit, type_unit: rodzaj.unit,
            quantity: rodzaj.unit === 'szt' ? 1 : rodzaj.default_quantity, store_choices: { [o.store.id]: p.product_id } })
        : dodajDoKoszyka({
          group_id: grupa.group_id, name: `${grupa.name} → ${p.name}`, unit: grupa.unit, quantity: grupa.default_quantity, selected_product_id: p.product_id,
        })));
      tb.append(tr);
    }
    if (!p.offers.length) tb.append(el('<tr><td colspan="7" class="opis">Brak ofert.</td></tr>'));
    return blok;
  }

  // ---------- Koszyk (lokalny) i porównanie ----------
  function dodajDoKoszyka(p) {
    if (p.type_id) {
      const ist = koszyk.find(x => x.type_id === p.type_id);
      if (ist) {
        // ta sama jednostka: sumujemy; inna: zastępujemy ilość; wybory produktów w sieciach łączymy
        if (ist.unit === p.unit) ist.quantity = poprawnaIlosc(Number(ist.quantity) + Number(p.quantity), p.unit) ?? ist.quantity;
        else { ist.quantity = p.quantity; ist.unit = p.unit; }
        ist.store_choices = { ...(ist.store_choices || {}), ...(p.store_choices || {}) };
      } else {
        koszyk.push({ id: (crypto.randomUUID ? crypto.randomUUID() : String(Date.now() + Math.random())), ...p });
      }
      zapiszKoszyk(); rysujKoszyk(); return;
    }
    const istniejaca = koszyk.find(x => x.group_id === p.group_id);
    if (istniejaca) {
      // compare_basket przyjmuje grupę tylko raz: sumujemy ilość, a wybór produktu zastępujemy nowym.
      istniejaca.quantity = poprawnaIlosc(Number(istniejaca.quantity) + Number(p.quantity), p.unit) ?? istniejaca.quantity;
      if (p.selected_product_id) { istniejaca.selected_product_id = p.selected_product_id; istniejaca.name = p.name; }
    } else {
      koszyk.push({ id: (crypto.randomUUID ? crypto.randomUUID() : String(Date.now() + Math.random())), extra_store_ids: [], selected_product_id: null, ...p });
    }
    zapiszKoszyk(); rysujKoszyk();
  }
  function rysujKoszyk() {
    $('koszykLicznik').textContent = koszyk.length;
    $('porownaj').disabled = !koszyk.length; $('wyczysc').disabled = !koszyk.length;
    const l = $('koszykLista');
    if (!koszyk.length) { l.innerHTML = '<p class="opis">Pusty. Dodaj produkty z listy.</p>'; return; }
    l.replaceChildren(...koszyk.map(p => {
      const wybrane = Object.keys(p.store_choices || {}).length;
      const e = el(`<div class="pozycja-koszyka"><div class="nazwa">${esc(p.name)}${p.type_id ? ' <span class="znaczek niebieski">rodzaj</span>' : ''}${p.selected_product_id ? ' <span class="znaczek">konkretny produkt</span>' : ''}${wybrane ? ` <span class="znaczek">wybór w ${wybrane} sieci</span>` : ''}</div>
        <div class="wiersz"><span><input type="number" min="0" step="${p.unit === 'szt' ? 1 : 'any'}" value="${p.quantity}"> <span class="opis">${esc(p.unit)}</span></span>
        <button class="maly drugorzedny">Usuń</button></div></div>`);
      e.querySelector('input').addEventListener('change', ev => {
        const q = poprawnaIlosc(ev.target.value, p.unit);
        if (q === null) { ev.target.value = p.quantity; return; }
        p.quantity = q; zapiszKoszyk();
      });
      e.querySelector('button').addEventListener('click', () => { koszyk = koszyk.filter(x => x !== p); zapiszKoszyk(); rysujKoszyk(); });
      return e;
    }));
  }
  $('wyczysc').addEventListener('click', () => { koszyk = []; zapiszKoszyk(); rysujKoszyk(); });
  $('trybRodzaje').addEventListener('change', ev => {
    zRodzajami = ev.target.checked;
    try { localStorage.setItem(LS_RODZAJE, zRodzajami ? 'tak' : 'nie'); } catch { /* bez zapisu */ }
    if (widok) wczytajListe(0);
  });
  $('porownaj').addEventListener('click', porownaj);

  async function porownaj() {
    otworzOkno('Porównanie koszyka', el('<p class="ladowanie">Liczenie…</p>'));
    const start = performance.now();
    try {
      const d = await rpc('compare_basket', { p_items: pozycjeDoPorownania(koszyk) });
      const ms = Math.round(performance.now() - start);
      const kont = el(`<div><p class="opis">${koszyk.length} pozycji · ${ms} ms · sieci z pełną wyceną są pierwsze, od najtańszej. Brak ceny w sieci to nie zero - sieć bez kompletu nie ma sumy.</p><div class="sieci"></div></div>`);
      const sieci = kont.querySelector('.sieci');
      for (const s of d.stores) sieci.append(rysujSiec(s));
      otworzOkno('Porównanie koszyka', kont);
    } catch (err) {
      otworzOkno('Porównanie koszyka', el(`<p class="blad">${esc(err.message)}</p>`));
    }
  }
  function rysujSiec(s) {
    const e = el(`<div class="siec ${s.complete ? 'pelna' : ''}">
      <div style="display:flex;justify-content:space-between;align-items:baseline"><b>${esc(s.store_name)}</b>
        <span class="znaczek ${s.complete ? 'zielony' : 'zolty'}">${s.available_count}/${s.requested_count} pozycji</span></div>
      <div class="suma">${s.complete ? zl(s.total_price) : '—'}</div>
      ${s.complete && s.regular_total !== null && Number(s.regular_total) > Number(s.total_price) ? `<div class="opis">bez promocji: <span class="przekreslona">${zl(s.regular_total)}</span></div>` : ''}
      <div class="pozycje"></div></div>`);
    const poz = e.querySelector('.pozycje');
    for (const it of s.items) {
      const pozycja = koszyk.find(x => x.id === it.item_id);
      if (it.type_id) { poz.append(rysujWierszRodzaju(s, it, pozycja)); continue; }
      const div = el(`<div class="pozycja"><b>${esc(it.name)}</b> · ${ilosc(it.required_quantity, it.unit)}
        ${it.status === 'priced' ? `<span style="float:right">${zl(it.total_price)}</span>` : '<span class="znaczek czerwony" style="float:right">brak ceny</span>'}
        <div class="wybory"></div></div>`);
      const w = div.querySelector('.wybory');
      if (it.status !== 'priced') w.append(el(`<div class="opis">${esc(it.reason || 'Brak ceny w tej sieci.')}</div>`));
      for (const pk of it.picks || []) {
        const pd = podpisDaty(pk.price_source, pk.observed_at);
        w.append(el(`<div class="opis">${pk.package_count}× ${esc(pk.name)} ${pk.promotion_applied ? `<span class="promo">promocja${pk.valid_to ? ` do ${dataPl(pk.valid_to)}` : ''}</span>` : ''}
          ${pk.requires_card ? '<span class="znaczek zolty">karta</span>' : ''}${pk.requires_activation ? '<span class="znaczek zolty">aktywacja</span>' : ''}
          <span class="znaczek ${pd.klasa}" title="źródło: ${esc(pk.price_source || '—')}">${esc(pd.tekst)}</span></div>`));
      }
      if (it.surplus > 0) w.append(el(`<div class="opis">kupujesz ${ilosc(it.purchased_quantity, it.unit)} (o ${ilosc(it.surplus, it.unit)} więcej)</div>`));
      const alt = it.alternative;
      if (alt && pozycja) {
        const wlaczone = (pozycja.extra_store_ids || []).includes(s.store_id);
        const b = el(`<button class="maly drugorzedny">${wlaczone ? 'Wróć do potrzebnej ilości' : `Weź ${ilosc(alt.purchased_quantity, alt.unit)} za ${zl(alt.total_price)}`}</button>`);
        b.addEventListener('click', () => {
          const lista = new Set(pozycja.extra_store_ids || []);
          if (lista.has(s.store_id)) lista.delete(s.store_id); else lista.add(s.store_id);
          pozycja.extra_store_ids = [...lista]; zapiszKoszyk(); porownaj();
        });
        if (!wlaczone) w.append(el(`<div class="opis">Promocja przy większej ilości: ${ilosc(alt.purchased_quantity, alt.unit)} za ${zl(alt.total_price)}</div>`));
        w.append(b);
      }
      poz.append(div);
    }
    return e;
  }

  function rysujWierszRodzaju(s, it, pozycja) {
    const pk = it.pick;
    const r = it.requested || {};
    const ileTekst = r.unit === 'szt' && r.needed_unit !== 'szt' ? `${r.quantity} szt (≈ ${ilosc(r.needed, r.needed_unit)})` : ilosc(r.needed, r.needed_unit);
    const div = el(`<div class="pozycja"><b>${esc(pozycja?.name || 'rodzaj')}</b> · ${esc(ileTekst)}
      ${it.status === 'priced' ? `<span style="float:right">${zl(it.total_price)}</span>` : '<span class="znaczek czerwony" style="float:right">brak w sieci</span>'}
      <div class="wybory"></div></div>`);
    const w = div.querySelector('.wybory');
    if (pk) {
      const [wt, wk] = WYBOR[it.choice] || [it.choice, ''];
      const pd = podpisDaty(pk.price_source, pk.observed_at);
      w.append(el(`<div>${pk.package_count ? `${pk.package_count}× ` : ''}${esc(pk.name)} <span class="opis">(${zl(pk.unit_price)}/${esc(pk.unit_price_per.replace('1 ', ''))})</span>
        <span class="znaczek ${wk}">${esc(wt)}</span>${pk.suspicious ? '<span class="znaczek czerwony">podejrzana cena</span>' : ''}
        ${pk.promotion_applied ? `<span class="promo">promocja${pk.valid_to ? ` do ${dataPl(pk.valid_to)}` : ''}</span>` : ''}
        ${pk.requires_card ? '<span class="znaczek zolty">karta</span>' : ''}${pk.requires_activation ? '<span class="znaczek zolty">aktywacja</span>' : ''}
        <span class="znaczek ${pd.klasa}" title="źródło: ${esc(pk.price_source || '—')}">${esc(pd.tekst)}</span></div>`));
      if (Number(pk.quantity) > Number(r.needed)) w.append(el(`<div class="opis">kupujesz ${ilosc(pk.quantity, pk.unit)} (o ${ilosc(Number(pk.quantity) - Number(r.needed), pk.unit)} więcej${pk.promotion_applied ? ' – tak wychodzi taniej albo cena jest tylko w promocji „przy zakupie N”' : ' – pełne opakowania'})</div>`));
      if (pozycja && (pozycja.store_choices || {})[s.store_id]) {
        const b = el('<button class="maly drugorzedny">Wróć do najtańszego</button>');
        b.addEventListener('click', () => { delete pozycja.store_choices[s.store_id]; zapiszKoszyk(); rysujKoszyk(); porownaj(); });
        w.append(b);
      }
    }
    if (it.alternatives?.length && pozycja) {
      const lista = el(`<details class="alternatywy"><summary>Inne w tej sieci (${it.alternatives_count})</summary><div></div></details>`);
      const kont = lista.querySelector('div');
      const dodajOpcje = opcje => { for (const o of opcje) kont.append(wierszOpcji(s, o, pozycja)); };
      dodajOpcje(it.alternatives);
      if (it.alternatives_count > it.alternatives.length) {
        const wiecej = el(`<button class="maly drugorzedny">Pokaż więcej (${it.alternatives_count - it.alternatives.length})</button>`);
        wiecej.addEventListener('click', async () => {
          wiecej.disabled = true;
          try {
            const d = await rpc('basket_type_options', { p_type_id: it.type_id, p_store_id: s.store_id, p_quantity: Number(pozycja.quantity), p_unit: pozycja.unit, p_limit: 100, p_offset: 0 });
            kont.replaceChildren();
            dodajOpcje(d.options.filter(o => !pk || o.offer_id !== pk.offer_id));
            wiecej.remove();
          } catch (err) { wiecej.disabled = false; wiecej.textContent = err.message; }
        });
        lista.append(wiecej);
      }
      w.append(lista);
    }
    return div;
  }
  function wierszOpcji(s, o, pozycja) {
    const e = el(`<div class="opcja">${o.package_count ? `${o.package_count}× ` : ''}${esc(o.name)} · <b>${zl(o.total_price)}</b>
      <span class="opis">(${zl(o.unit_price)}/${esc(o.unit_price_per.replace('1 ', ''))})</span>${o.suspicious ? ' <span class="znaczek czerwony">podejrzana cena</span>' : ''}
      ${o.promotion_applied ? '<span class="promo">promocja</span>' : ''} <button class="maly drugorzedny">Wybierz</button></div>`);
    e.querySelector('button').addEventListener('click', () => {
      pozycja.store_choices = { ...(pozycja.store_choices || {}), [s.store_id]: o.product_id };
      zapiszKoszyk(); rysujKoszyk(); porownaj();
    });
    return e;
  }

  // ---------- Start ----------
  if (sesja?.access) pokazAplikacje().catch(err => pokazLogowanie(err.message)); else pokazLogowanie();
})();
