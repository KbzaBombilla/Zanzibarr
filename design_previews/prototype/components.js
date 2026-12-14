// Componentes compartidos. Cada propuesta los estiliza con sus tokens y
// clases (th-A … th-E); la estructura de cada pantalla cambia en screens.js.
(() => {
  const D = window.DATA;
  const P = {
    home: 'M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z',
    film: 'M4 4h16v16H4zM8 4v16M16 4v16M4 8h4M4 12h4M4 16h4M16 8h4M16 12h4M16 16h4',
    tv: 'M3 6h18v12H3zM8 21h8M12 18v3',
    search: 'M11 4a7 7 0 1 1 0 14 7 7 0 0 1 0-14zM16.5 16.5 21 21',
    heart: 'M12 20s-7-4.4-9-8.6C1.6 8.3 3.6 5 6.8 5c2 0 3.3 1.1 4.2 2.4C11.9 6.1 13.2 5 15.2 5 18.4 5 20.4 8.3 19 11.4 17 15.6 12 20 12 20z',
    gear: 'M12 9a3 3 0 1 1 0 6 3 3 0 0 1 0-6zM19.4 13a7.6 7.6 0 0 0 0-2l2-1.6-2-3.4-2.4 1a7 7 0 0 0-1.7-1L15 3.5h-4l-.4 2.5a7 7 0 0 0-1.7 1l-2.4-1-2 3.4 2 1.6a7.6 7.6 0 0 0 0 2l-2 1.6 2 3.4 2.4-1a7 7 0 0 0 1.7 1l.4 2.5h4l.4-2.5a7 7 0 0 0 1.7-1l2.4 1 2-3.4z',
    lib: 'M4 4h4v16H4zM10 4h4v16h-4zM16 5l3.8-1 3 15.4-3.8.8z',
    play: 'M7 4.5v15l13-7.5z',
    plus: 'M12 5v14M5 12h14',
    check: 'M5 12.5l4.5 4.5L19 7.5',
    back: 'M15 5l-7 7 7 7',
    more: 'M5 12h.01M12 12h.01M19 12h.01',
    close: 'M6 6l12 12M18 6 6 18',
    info: 'M12 8h.01M11 12h1v5h1M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18z',
    folder: 'M3 6h6l2 2h10v11H3z',
    broom: 'M14 3l7 7M12.5 5.5l6 6L11 19l-6-6zM5 13l-2 8 8-2',
    trash: 'M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13',
    sub: 'M3 5h18v14H3zM6 13h5M13 13h5M6 16h8',
    audio: 'M4 9v6h4l5 4V5L8 9zM16.5 8.5a5 5 0 0 1 0 7M19 6a8.5 8.5 0 0 1 0 12',
    speed: 'M12 20a8 8 0 1 1 8-8M12 12l4-4',
    lock: 'M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 7 0v3',
    pip: 'M3 5h18v14H3zM12 12h7v5h-7z',
    cast: 'M3 17a4 4 0 0 1 4 4M3 13a8 8 0 0 1 8 8M3 9V5h18v14h-6',
    next: 'M5 5l10 7-10 7zM18 5v14',
    rew: 'M11 7 4 12l7 5zM20 7l-7 5 7 5z',
    fwd: 'M13 7l7 5-7 5zM4 7l7 5-7 5z',
    expand: 'M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5',
    filter: 'M4 6h16M7 12h10M10 18h4',
    grid: 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z',
    list: 'M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01',
    star: 'M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.8L12 16.9l-5.2 2.7 1-5.8-4.3-4.1 5.9-.8z',
    clock: 'M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM12 7v5l3 2',
    offline: 'M3 3l18 18M8.5 8.7A9 9 0 0 0 4 11M12 7a12 12 0 0 1 8 3.5M8 14.5a5 5 0 0 1 6.5-.4M12 19h.01',
    refresh: 'M20 11a8 8 0 1 0-2.3 5.7M20 4v7h-7',
    download: 'M12 4v11M7 10l5 5 5-5M5 20h14',
    chevron: 'M9 5l7 7-7 7',
    down: 'M6 9l6 6 6-6',
    drag: 'M9 6h.01M15 6h.01M9 12h.01M15 12h.01M9 18h.01M15 18h.01',
    sliders: 'M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M20 18h0M14 4v4M8 10v4M16 16v4',
    shield: 'M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z',
    chart: 'M4 20V10M10 20V4M16 20v-7M22 20H2',
    db: 'M4 6c0-1.7 3.6-3 8-3s8 1.3 8 3-3.6 3-8 3-8-1.3-8-3zM4 6v12c0 1.7 3.6 3 8 3s8-1.3 8-3V6M4 12c0 1.7 3.6 3 8 3s8-1.3 8-3',
    palette: 'M12 3a9 9 0 1 0 0 18c1 0 1.5-.8 1.5-1.6 0-1.3-1-1.4-1-2.4 0-1 .8-1.5 1.8-1.5H17a4 4 0 0 0 4-4c0-4.7-4-8.5-9-8.5zM7.5 11h.01M10 7h.01M15 7.5h.01',
    history: 'M3 12a9 9 0 1 0 3-6.7M3 4v5h5M12 8v4l3 2',
    tag: 'M3 12V4h8l10 10-8 8z M7.5 8h.01',
    wave: 'M2 14c2.5 0 2.5-3 5-3s2.5 3 5 3 2.5-3 5-3 2.5 3 5 3',
  };
  const icon = (name, size = 22, cls = '') =>
    `<svg class="ico ${cls}" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="${P[name] || ''}"/></svg>`;

  const byId = (id) => D.movies.find((m) => m.id === id) || D.series.find((s) => s.id === id);

  // Arte abstracto generado (no hay imágenes reales en los prototipos).
  const art = (item, wide = false) => {
    const h = item.hue;
    const shapes = {
      orbit: `<circle cx="70" cy="${wide ? 40 : 58}" r="${wide ? 26 : 30}" fill="hsla(${h + 30},80%,70%,.85)"/><ellipse cx="70" cy="${wide ? 40 : 58}" rx="${wide ? 70 : 52}" ry="10" fill="none" stroke="hsla(${h + 60},90%,85%,.55)" stroke-width="1.4"/>`,
      rails: `<path d="M0 ${wide ? 70 : 120} L100 ${wide ? 28 : 40} M20 ${wide ? 80 : 150} L100 ${wide ? 40 : 60}" stroke="hsla(${h},90%,75%,.7)" stroke-width="2"/><circle cx="82" cy="${wide ? 22 : 30}" r="6" fill="hsla(${h + 20},100%,80%,.9)"/>`,
      waves: `<path d="M0 ${wide ? 52 : 98} q12 -8 25 0 t25 0 t25 0 t25 0 V200 H0z" fill="hsla(${h},70%,45%,.75)"/><path d="M0 ${wide ? 62 : 112} q12 -8 25 0 t25 0 t25 0 t25 0 V200 H0z" fill="hsla(${h + 15},70%,30%,.9)"/>`,
      grid: `<g stroke="hsla(${h},80%,75%,.35)" stroke-width=".8">${Array.from({ length: 9 }, (_, i) => `<path d="M${i * 12.5} 0V200M0 ${i * 18}H100"/>`).join('')}</g><rect x="38" y="${wide ? 18 : 34}" width="24" height="${wide ? 40 : 70}" fill="hsla(${h + 30},90%,70%,.8)"/>`,
      sun: `<circle cx="50" cy="${wide ? 46 : 70}" r="${wide ? 22 : 28}" fill="hsla(${h + 10},95%,62%,.9)"/><rect y="${wide ? 50 : 82}" width="100" height="120" fill="hsla(${h - 10},60%,18%,.92)"/>`,
      beam: `<path d="M50 ${wide ? 30 : 50} L100 ${wide ? 5 : 15} L100 ${wide ? 55 : 85}z" fill="hsla(${h + 40},90%,85%,.35)"/><rect x="44" y="${wide ? 30 : 50}" width="12" height="${wide ? 40 : 80}" fill="hsla(${h},40%,85%,.85)"/>`,
      gears: `<circle cx="38" cy="${wide ? 38 : 60}" r="18" fill="none" stroke="hsla(${h},80%,75%,.8)" stroke-width="5" stroke-dasharray="5 3"/><circle cx="64" cy="${wide ? 52 : 82}" r="12" fill="none" stroke="hsla(${h + 40},80%,75%,.7)" stroke-width="4" stroke-dasharray="4 3"/>`,
    };
    const vb = wide ? '0 0 100 70' : '0 0 100 150';
    return `<svg class="art" viewBox="${vb}" preserveAspectRatio="xMidYMid slice"><defs><linearGradient id="g${item.id}${wide ? 'w' : ''}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="hsl(${h},55%,22%)"/><stop offset="1" stop-color="hsl(${h + 35},60%,8%)"/></linearGradient></defs><rect width="100" height="200" fill="url(#g${item.id}${wide ? 'w' : ''})"/>${shapes[item.shape] || ''}</svg>`;
  };

  const poster = (item, opt = {}) => `
    <button class="poster ${opt.cls || ''}" data-go="${item.seasons ? 'show' : 'movie'}" data-id="${item.id}" aria-label="${item.title}">
      <div class="poster-img">${art(item)}<span class="poster-title">${item.title}</span>
        ${opt.badge ? `<span class="poster-badge">${opt.badge}</span>` : ''}
        ${opt.rank ? `<span class="poster-rank">${opt.rank}</span>` : ''}
        ${opt.progress != null ? `<span class="poster-progress"><i style="width:${opt.progress}%"></i></span>` : ''}
      </div>
      ${opt.caption === false ? '' : `<span class="poster-cap"><b>${item.title}</b><small>${opt.sub || item.year || item.years}</small></span>`}
    </button>`;

  const fmt = (sec) => {
    const m = Math.round(sec / 60);
    return m >= 60 ? `${Math.floor(m / 60)} h ${m % 60} min` : `${m} min`;
  };

  // Fotograma de "Seguir viendo": jerarquía fotograma → imagen de episodio →
  // fondo → carátula → estado alternativo.
  const frame = (c) => {
    const item = byId(c.ref);
    if (c.frame) return `<div class="frame ${c.frame}" style="--h:${item.hue}"><span class="frame-src">Fotograma</span></div>`;
    if (c.still) return `<div class="frame still">${art(item, true)}<span class="frame-src">Imagen del episodio</span></div>`;
    return `<div class="frame fallback">${art(item, true)}<span class="frame-src">Fondo oficial</span></div>`;
  };

  const continueCard = (c, opt = {}) => {
    const item = byId(c.ref);
    const remaining = c.dur - c.pos;
    const ep = c.kind === 'series' ? `T${c.s} · E${c.e} · ${c.epTitle}` : `${item.year} · ${item.genres[0]}`;
    return `<div class="cw ${opt.cls || ''}">
      <button class="cw-media" data-go="player" aria-label="Continuar ${item.title}">${frame(c)}
        <span class="cw-play">${icon('play', 20)}</span>
        <span class="cw-bar"><i style="width:${Math.round((c.pos / c.dur) * 100)}%"></i></span>
      </button>
      <div class="cw-info">
        <button class="cw-title" data-go="${c.kind === 'series' ? 'show' : 'movie'}" data-id="${item.id}"><b>${item.title}</b><small>${ep}</small></button>
        <span class="cw-left">Quedan ${fmt(remaining)}</span>
        <button class="icon-btn cw-more" data-sheet="cwmenu" aria-label="Más opciones">${icon('more', 20)}</button>
      </div>
    </div>`;
  };

  const chip = (label, on = false, extra = '') => `<button class="chip ${on ? 'on' : ''}" ${extra}>${label}</button>`;
  const tagList = (v) => [
    `<span class="q-res q-${v.res.toLowerCase()}">${v.res}</span>`,
    v.hdr ? `<span class="tag tag-hdr">${v.hdr}</span>` : '',
    `<span class="tag">${v.codec}</span>`,
    `<span class="tag">${v.audio} ${v.ch}</span>`,
    `<span class="tag">${v.langs.join(' · ')}</span>`,
    v.size ? `<span class="tag tag-size">${v.size}</span>` : '',
  ].join('');

  const progressRing = (p) => `<svg class="ring" viewBox="0 0 36 36"><circle cx="18" cy="18" r="15" fill="none" stroke="var(--line)" stroke-width="3"/><circle cx="18" cy="18" r="15" fill="none" stroke="var(--accent)" stroke-width="3" stroke-dasharray="${(p * 94.2).toFixed(1)} 94.2" transform="rotate(-90 18 18)" stroke-linecap="round"/></svg>`;

  const tmdbNote = '<p class="attr">Metadatos e imágenes: TMDB. Este producto usa la API de TMDB, pero TMDB no lo avala ni lo certifica.</p>';

  window.UI = { icon, art, poster, frame, continueCard, chip, tagList, fmt, byId, progressRing, tmdbNote };
})();
