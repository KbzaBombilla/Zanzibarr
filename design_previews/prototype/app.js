// Armazón del prototipo: selector de propuestas, comparador, dispositivos y
// navegación. Parámetros de URL (para capturas automáticas):
//   ?theme=A&screen=home&device=iphone&compare=0&capture=1
(() => {
  const { icon } = window.UI;
  const params = new URLSearchParams(location.search);
  const state = {
    theme: params.get('theme') || 'E',
    screen: params.get('screen') || 'home',
    device: params.get('device') || 'iphone',
    compare: params.get('compare') === '1',
    capture: params.get('capture') === '1',
    tall: params.get('tall') === '1',
    id: params.get('id') || null,
    season: params.get('season') ? Number(params.get('season')) : null,
    view: params.get('view') || 'list',
    q: params.get('q') ?? undefined,
    sheet: params.get('sheet') || null,
    history: [],
  };
  const defaultSheet = { seasons: 'seasons', quality: 'quality' };
  if (!state.sheet && defaultSheet[state.screen]) state.sheet = defaultSheet[state.screen];

  // Logotipo de la propuesta E (también usado en branding/).
  window.LOGO_MARK = (size = 28, c1 = 'var(--accent)', c2 = 'var(--accent2)') =>
    `<svg width="${size}" height="${size}" viewBox="0 0 48 48" aria-hidden="true"><path d="M8 30c5 0 5-6 10-6s5 6 10 6 5-6 10-6 2 0 2 0" fill="none" stroke="${c2}" stroke-width="4" stroke-linecap="round"/><path d="M20 10 34 19 20 28z" fill="${c1}"/><path d="M8 38c5 0 5-5 10-5s5 5 10 5 5-5 10-5" fill="none" stroke="${c2}" stroke-width="3" stroke-linecap="round" opacity=".5"/></svg>`;

  const NAV = [
    ['home', 'Inicio', 'home'], ['movies', 'Películas', 'film'], ['series', 'Series', 'tv'],
    ['search', 'Buscar', 'search'], ['favorites', 'Mi lista', 'heart'],
  ];
  const navActive = (screen) => ({ movie: 'movies', quality: 'movies', show: 'series', seasons: 'series', episodes: 'series', continue: 'home', library: 'settings', settings: 'settings', states: 'home' }[screen] || screen);

  function nav(t, s) {
    if (s.screen === 'player') return '';
    const active = navActive(s.screen);
    const items = t.v === 'library' ? [...NAV.slice(0, 4), ['library', 'Gestión', 'db']] : t.v === 'native' ? [...NAV.slice(0, 4), ['settings', 'Ajustes', 'gear']] : NAV;
    if (t.v === 'oled') {
      return `<nav class="nav nav-capsule">${items.map(([k, l, ic]) => `<button class="${active === k ? 'on' : ''}" data-tab="${k}" aria-label="${l}">${icon(ic, 21)}${active === k ? `<span>${l}</span>` : ''}</button>`).join('')}</nav>`;
    }
    if (t.v === 'signature') {
      const left = items.slice(0, 2); const right = items.slice(3, 5);
      const b = ([k, l, ic]) => `<button class="${active === k ? 'on' : ''}" data-tab="${k}">${icon(ic, 22)}<span>${l}</span></button>`;
      return `<nav class="nav nav-dock">${left.map(b).join('')}<button class="dock-center" data-tab="continue" aria-label="Seguir viendo">${window.LOGO_MARK(30, 'var(--onAccent)', 'var(--onAccent)')}</button>${right.map(b).join('')}</nav>`;
    }
    return `<nav class="nav nav-${t.v}">${items.map(([k, l, ic]) => `<button class="${active === k ? 'on' : ''}" data-tab="${k}">${icon(ic, 23)}<span>${l}</span></button>`).join('')}</nav>`;
  }

  function device(code, s, opt = {}) {
    const t = window.THEMES[code];
    const dev = window.DEVICES[s.device];
    const landscape = s.screen === 'player' && (s.device === 'iphone' || s.device === 'ipad');
    const w = landscape ? dev.h : dev.w;
    const h = landscape ? dev.w : dev.h;
    const vars = Object.entries(t.tokens).map(([k, v]) => `--${k}:${String(v).replace(/"/g, "'")}`).join(';');
    const status = s.device === 'iphone' || s.device === 'ipad'
      ? `<div class="status ${landscape ? 'hide' : ''}"><span>21:41</span>${dev.island ? '<i class="island"></i>' : ''}<span class="st-r">${icon('wave', 14)} 87%</span></div>` : '';
    const screenHtml = window.renderScreen(t, s);
    const sheetHtml = s.sheet && s.sheet !== 'none' ? window.renderSheet(t, s) : '';
    const scale = opt.scale || 1;
    return `<div class="device-wrap" style="width:${w * scale}px;height:${h * scale}px">
      <div class="device th-${code} v-${t.v} d-${s.device} ${landscape ? 'landscape' : ''} ${s.capture ? 'bare' : ''} ${s.tall ? 'tall' : ''}" style="${vars};width:${w}px;height:${h}px;border-radius:${s.capture ? 0 : dev.radius}px;transform:scale(${scale})" data-theme-code="${code}">
        ${status}<main class="screen scr-${s.screen}">${screenHtml}</main>${nav(t, s)}${sheetHtml}${dev.island ? '<i class="home-ind"></i>' : ''}
      </div></div>`;
  }

  function toolbar() {
    const th = Object.values(window.THEMES).map((t) => `<button class="tb-theme ${state.theme === t.code && !state.compare ? 'on' : ''}" data-theme="${t.code}"><b>${t.code}</b> ${t.name}</button>`).join('');
    const sc = window.SCREENS.map(([k, l], i) => `<option value="${k}" ${state.screen === k ? 'selected' : ''}>${i + 1}. ${l}</option>`).join('');
    const dv = Object.entries(window.DEVICES).map(([k, d]) => `<option value="${k}" ${state.device === k ? 'selected' : ''}>${d.name}</option>`).join('');
    return `<header class="tb"><div class="tb-l"><strong>Propuestas de diseño</strong><span class="tb-sub">Prototipo navegable · datos ficticios</span></div>
      <div class="tb-themes">${th}<button class="tb-theme cmp ${state.compare ? 'on' : ''}" data-compare>Comparar las 5</button></div>
      <div class="tb-r"><label>Pantalla <select id="sel-screen">${sc}</select></label><label>Dispositivo <select id="sel-device">${dv}</select></label></div></header>`;
  }

  function info() {
    const t = window.THEMES[state.theme];
    const sw = ['bg', 'surface', 'surface2', 'text', 'text2', 'accent', 'accent2', 'danger', 'ok'].map((k) => `<span class="sw" style="background:${t.tokens[k]}" title="${k} ${t.tokens[k]}"><em>${k}</em></span>`).join('');
    return `<aside class="info"><h2><span>${t.code}</span> ${t.name}</h2><p>${t.tagline}</p><div class="sws">${sw}</div>
      <ul>${t.principles.map((p) => `<li>${p}</li>`).join('')}</ul>
      <p class="mono">Radios ${t.tokens.radius} / ${t.tokens.radiusLg} · Display: ${t.tokens.display.split(',')[0].replace(/"/g, '')}</p>
      <p class="hint">Toca carátulas, pestañas y botones para navegar. “Comparar las 5” muestra la misma pantalla en todas las propuestas.</p></aside>`;
  }

  function render() {
    const app = document.getElementById('app');
    if (state.capture) {
      document.body.classList.add('capture');
      app.innerHTML = state.compare
        ? `<div class="cmp-grid">${Object.keys(window.THEMES).map((c) => `<figure>${device(c, state, { scale: 0.62 })}<figcaption><b>${c}</b> ${window.THEMES[c].name}</figcaption></figure>`).join('')}</div>`
        : device(state.theme, state);
      return;
    }
    const fit = (w) => Math.min(1, (window.innerWidth - 380) / w, (window.innerHeight - 120) / window.DEVICES[state.device].h);
    const stage = state.compare
      ? `<div class="cmp-grid">${Object.keys(window.THEMES).map((c) => `<figure>${device(c, state, { scale: Math.min(0.5, (window.innerWidth - 80) / 5 / window.DEVICES[state.device].w) })}<figcaption><b>${c}</b> ${window.THEMES[c].name}</figcaption></figure>`).join('')}</div>`
      : `<div class="single">${device(state.theme, state, { scale: Math.max(0.3, fit(window.DEVICES[state.device].w)) })}${info()}</div>`;
    app.innerHTML = toolbar() + `<div class="stage">${stage}</div>`;
    const q = document.getElementById('q');
    if (q) q.addEventListener('input', (e) => { state.q = e.target.value; const pos = e.target.selectionStart; render(); const n = document.getElementById('q'); if (n) { n.focus(); n.setSelectionRange(pos, pos); } });
  }

  function go(screen, id) {
    state.history.push({ screen: state.screen, id: state.id, sheet: null });
    state.screen = screen; state.id = id || state.id; state.sheet = defaultSheet[screen] || null;
    const scr = document.querySelector('.screen'); render();
    if (scr) document.querySelectorAll('.screen').forEach((el) => { el.scrollTop = 0; });
  }

  document.addEventListener('click', (e) => {
    const el = e.target.closest('[data-go],[data-tab],[data-back],[data-sheet],[data-close],[data-set],[data-theme],[data-compare]');
    if (!el) return;
    const dev = el.closest('.device');
    if (dev && state.compare) state.theme = dev.dataset.themeCode;
    if (el.dataset.theme) { state.theme = el.dataset.theme; state.compare = false; }
    else if (el.hasAttribute('data-compare')) state.compare = !state.compare;
    else if (el.dataset.set !== undefined) {
      const [k, v] = el.dataset.set.split('=');
      state[k] = k === 'season' ? Number(v) : v;
      if (el.hasAttribute('data-close')) state.sheet = null;
    } else if (el.hasAttribute('data-close')) state.sheet = null;
    else if (el.dataset.sheet) state.sheet = el.dataset.sheet;
    else if (el.hasAttribute('data-back')) { const prev = state.history.pop() || { screen: 'home' }; state.screen = prev.screen; state.id = prev.id; state.sheet = null; }
    else if (el.dataset.tab) { state.history = []; state.screen = el.dataset.tab; state.sheet = null; }
    else if (el.dataset.go) { go(el.dataset.go, el.dataset.id); return; }
    render();
  });
  document.addEventListener('change', (e) => {
    if (e.target.id === 'sel-screen') { state.screen = e.target.value; state.sheet = defaultSheet[state.screen] || null; render(); }
    if (e.target.id === 'sel-device') { state.device = e.target.value; render(); }
  });
  window.addEventListener('resize', () => { if (!state.capture) render(); });
  render();
})();
