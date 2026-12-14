// Pantallas. `t` es la propuesta (tema) y `s` el estado de navegación.
// Las variantes (t.v) cambian la estructura, no solo el color.
(() => {
  const D = window.DATA;
  const { icon, art, poster, continueCard, chip, tagList, fmt, byId, progressRing, tmdbNote } = window.UI;

  const header = (t, title, opt = {}) => {
    const back = opt.back ? `<button class="icon-btn" data-back aria-label="Atrás">${icon('back')}</button>` : '';
    const actions = opt.actions || '';
    if (t.v === 'native' && !opt.back) {
      return `<header class="hdr hdr-large"><div class="hdr-row"><span></span><div class="hdr-actions">${actions}</div></div><h1>${title}</h1></header>`;
    }
    if (t.v === 'oled' && !opt.back) {
      return `<header class="hdr hdr-oled"><h1>${title}</h1><div class="hdr-actions">${actions}</div></header>`;
    }
    return `<header class="hdr">${back}<h1>${title}</h1><div class="hdr-actions">${actions}</div></header>`;
  };

  const section = (title, body, opt = {}) =>
    `<section class="sec ${opt.cls || ''}"><div class="sec-h"><h2>${title}</h2>${opt.more ? `<button class="link" data-go="${opt.more}">Ver todo ${icon('chevron', 16)}</button>` : ''}</div>${body}</section>`;
  const rail = (items, opt = {}) => `<div class="rail ${opt.cls || ''}">${items.map((it, i) => poster(it, { ...opt, rank: opt.ranked ? i + 1 : null })).join('')}</div>`;
  const cwRail = (opt = {}) => `<div class="rail rail-cw">${D.continueWatching.map((c) => continueCard(c, opt)).join('')}</div>`;
  const customize = `<button class="customize" data-sheet="sections">${icon('sliders', 18)} Personalizar inicio</button>`;
  const statNote = '<small class="demo-note">Cifras de ejemplo. En la app proceden solo de datos reales registrados.</small>';

  // ---------------------------------------------------------------- Inicio
  function home(t) {
    const hero = D.movies[0];
    const latest = D.movies.slice(1, 8);
    const top = [...D.movies].sort((a, b) => b.rating - a.rating).slice(0, 6);
    const colls = `<div class="rail rail-coll">${['Viajes espaciales', 'Misterios junto al mar', 'Para ver en familia', '4K Dolby Vision'].map((c, i) =>
      `<button class="coll" style="--h:${[212, 200, 40, 280][i]}" data-go="movies"><span>${c}</span><small>${[6, 4, 9, 12][i]} títulos</small></button>`).join('')}</div>`;
    switch (t.v) {
      case 'cinema':
        return `<div class="hero hero-cinema">${art(hero, true)}<div class="hero-shade"></div>
          <div class="hero-top"><span class="brand">ZANZIBARR</span><button class="icon-btn" data-go="search">${icon('search')}</button></div>
          <div class="hero-body"><span class="kicker">Nueva en tu biblioteca</span><h1 class="display">${hero.title}</h1>
          <p class="meta">${hero.year} · ${fmt(hero.mins * 60)} · ${hero.genres.join(' · ')} · <b class="q-pill">4K DV</b></p>
          <div class="row"><button class="btn primary" data-go="player">${icon('play', 18)} Reproducir</button><button class="btn ghost" data-go="movie" data-id="${hero.id}">${icon('info', 18)} Detalles</button></div></div></div>
          ${section('Seguir viendo', cwRail(), { more: 'continue' })}
          ${section('Últimas incorporaciones', rail(latest, { caption: false }), { more: 'movies' })}
          ${section('Series', rail(D.series, { caption: false }), { more: 'series' })}
          ${section('Mejor valoradas en tu biblioteca', rail(top, { ranked: true, caption: false, cls: 'ranked' }))}
          ${section('Colecciones', colls)}${customize}`;
      case 'native':
        return `${header(t, 'Inicio', { actions: `<button class="icon-btn" data-go="settings">${icon('gear')}</button>` })}
          ${section('A continuación', cwRail({ cls: 'cw-native' }), { more: 'continue' })}
          ${section('Añadidas recientemente', rail(latest), { more: 'movies' })}
          ${section('Series', rail(D.series, { sub: '' }), { more: 'series' })}
          ${section('Pendientes de ver', rail(D.movies.slice(6, 11)))}
          ${section('Colecciones', colls)}${customize}`;
      case 'oled':
        return `<div class="hero hero-oled"><div class="hero-card">${art(hero, true)}<div class="hero-shade"></div>
          <div class="hero-body"><span class="kicker">${icon('star', 14)} ${hero.rating} · ${hero.year}</span><h1 class="display">${hero.title}</h1>
          <div class="row"><button class="btn primary round" data-go="player">${icon('play', 18)} Ver</button><button class="btn glass round" data-go="movie" data-id="${hero.id}">${icon('plus', 18)}</button></div></div></div></div>
          ${section('Continuar', cwRail({ cls: 'cw-oled' }), { more: 'continue' })}
          ${section('Recién añadidas', rail(latest, { caption: false }))}
          ${section('Series', rail(D.series, { caption: false }))}
          ${section('Colecciones', colls)}${customize}`;
      case 'library':
        return `${header(t, 'Biblioteca', { actions: `<button class="icon-btn" data-go="library">${icon('db')}</button><button class="icon-btn" data-go="settings">${icon('gear')}</button>` })}
          <button class="searchbar" data-go="search">${icon('search', 18)} Buscar en 1 284 películas y 96 series</button>
          <div class="stats">${[['Películas', D.stats.movies, 'film', 'movies'], ['Series', D.stats.series, 'tv', 'series'], ['Episodios', D.stats.episodes, 'list', 'series'], ['Horas vistas', D.stats.hours, 'clock', 'continue']].map(([l, n, ic, go]) =>
            `<button class="stat" data-go="${go}">${icon(ic, 18)}<b>${n.toLocaleString('es-ES')}</b><small>${l}</small></button>`).join('')}</div>${statNote}
          <div class="chips">${chip('4K', true)}${chip('HDR / DV')}${chip('Sin ver')}${chip('Favoritos')}${chip('Añadidas esta semana')}</div>
          ${section('Seguir viendo', `<div class="cw-list">${D.continueWatching.slice(0, 3).map((c) => continueCard(c, { cls: 'cw-row' })).join('')}</div>`, { more: 'continue' })}
          ${section('Añadidas recientemente', `<div class="grid g4">${latest.slice(0, 8).map((m) => poster(m, { caption: false, badge: m.versions[0].res })).join('')}</div>`, { more: 'movies' })}
          ${section('Colecciones', colls)}${customize}`;
      default: // signature
        return `<div class="sig-top"><div class="sig-brand">${window.LOGO_MARK(22)}<span>marea</span></div><button class="icon-btn" data-go="search">${icon('search')}</button></div>
          <p class="greet">Buenas noches.<br><b>Tu corriente de hoy</b></p>
          <div class="sig-hero">${continueCard(D.continueWatching[0], { cls: 'cw-hero' })}</div>
          <svg class="wave-div" viewBox="0 0 400 18" preserveAspectRatio="none"><path d="M0 9 Q25 0 50 9 T100 9 T150 9 T200 9 T250 9 T300 9 T350 9 T400 9" fill="none" stroke="var(--accent2)" stroke-width="1.5" opacity=".5"/></svg>
          ${section('Sigue la corriente', cwRail({ cls: 'cw-sig' }).replace(continueCard(D.continueWatching[0], { cls: 'cw-sig' }), ''), { more: 'continue' })}
          ${section('Recién llegadas', rail(latest, { cls: 'drop' }), { more: 'movies' })}
          ${section('Series', rail(D.series, { cls: 'drop' }), { more: 'series' })}
          ${section('Colecciones', colls)}${customize}`;
    }
  }

  // ------------------------------------------------------------ Catálogos
  function catalog(t, s, kind) {
    const items = kind === 'movies' ? D.movies : D.series;
    const title = kind === 'movies' ? 'Películas' : 'Series';
    const sub = (it) => (kind === 'movies' ? `${it.year} · ${it.versions[0].res}` : `${it.seasons.length} temp. · ${it.seasons.reduce((a, x) => a + x.eps.length, 0)} ep.`);
    const sortBtn = `<button class="icon-btn" data-sheet="sort" aria-label="Ordenar">${icon('filter')}</button>`;
    switch (t.v) {
      case 'cinema':
        return `${header(t, title, { actions: `<button class="icon-btn" data-go="search">${icon('search')}</button>${sortBtn}` })}
          <div class="chips">${chip('Todo', true)}${chip('Drama')}${chip('Ciencia ficción')}${chip('Thriller')}${chip('Comedia')}</div>
          <div class="grid g3">${items.map((m) => poster(m, { caption: false })).join('')}</div>`;
      case 'native':
        return `${header(t, title, { actions: sortBtn })}
          <div class="seg"><button class="on">Todas</button><button>Sin ver</button><button>4K</button><button>Favoritas</button></div>
          <div class="grid g3">${items.map((m) => poster(m, { sub: sub(m) })).join('')}</div>`;
      case 'oled':
        return `${header(t, title, { actions: `<button class="icon-btn" data-go="search">${icon('search')}</button>` })}
          <div class="grid g2">${items.map((m) => poster(m, { sub: sub(m) })).join('')}</div>
          <button class="fab-filter" data-sheet="sort">${icon('filter', 18)} Filtrar · A–Z</button>`;
      case 'library': {
        const list = s.view === 'list';
        return `${header(t, title, { actions: `<button class="icon-btn ${list ? '' : 'on'}" data-set="view=grid">${icon('grid')}</button><button class="icon-btn ${list ? 'on' : ''}" data-set="view=list">${icon('list')}</button>` })}
          <div class="toolbar"><span>${items.length} de ${items.length} · A–Z</span><button class="link" data-sheet="sort">${icon('filter', 16)} Filtros (0)</button></div>
          <div class="chips">${chip('Género ▾')}${chip('Año ▾')}${chip('Calidad ▾')}${chip('Idioma ▾')}${chip('Sin ver')}</div>
          ${list ? `<div class="rows">${items.map((m) => `<button class="row-item" data-go="${kind === 'movies' ? 'movie' : 'show'}" data-id="${m.id}"><span class="thumb">${art(m)}</span><span class="ri-body"><b>${m.title}</b><small>${m.year || m.years} · ${m.genres.join(', ')}</small><span class="tags">${kind === 'movies' ? tagList(m.versions[0]) : `<span class="tag">${sub(m)}</span>`}</span></span><span class="ri-rate">${icon('star', 14)} ${m.rating}</span></button>`).join('')}</div>`
            : `<div class="grid g4">${items.map((m) => poster(m, { sub: sub(m), badge: kind === 'movies' ? m.versions[0].res : null })).join('')}</div>`}`;
      }
      default:
        return `${header(t, title, { actions: `<button class="icon-btn" data-go="search">${icon('search')}</button>${sortBtn}` })}
          <div class="chips">${chip('Todo', true)}${chip('Sin ver')}${chip('Favoritas')}${chip('4K')}</div>
          <div class="grid g3 drop">${items.map((m) => poster(m, { sub: sub(m) })).join('')}</div>
          <div class="az">${'ABCDEFGHIJKLMNOPRSTUVZ'.split('').map((l) => `<span>${l}</span>`).join('')}</div>`;
    }
  }

  // ---------------------------------------------------------------- Fichas
  function detailHeader(t, item, kindLabel) {
    const meta = item.seasons
      ? `${item.years} · ${item.seasons.length} temporadas · ${item.genres.join(' · ')}`
      : `${item.year} · ${fmt(item.mins * 60)} · ${item.genres.join(' · ')}`;
    return `<div class="dh dh-${t.v}">${art(item, true)}<div class="hero-shade"></div>
      <div class="dh-top"><button class="icon-btn glass" data-back aria-label="Atrás">${icon('back')}</button><button class="icon-btn glass" data-sheet="cwmenu">${icon('more')}</button></div>
      <div class="dh-body"><div class="dh-poster">${art(item)}</div><div><span class="kicker">${kindLabel}</span><h1 class="display">${item.title}</h1>
      <p class="meta">${meta}</p><p class="meta"><span class="age">${item.age}</span> <span class="score">TMDB ${item.rating}</span></p></div></div></div>`;
  }

  function movie(t, s) {
    const m = byId(s.id && s.id.startsWith('m') ? s.id : 'm1');
    const best = m.versions[0];
    return `${detailHeader(t, m, 'Película')}
      <div class="pad">
        <div class="row actions"><button class="btn primary grow" data-go="player">${icon('play', 18)} Reproducir</button>
          <button class="btn ghost" data-sheet="trailer">${icon('film', 18)} Tráiler</button>
          <button class="icon-btn fav on" aria-label="Favorito">${icon('heart')}</button></div>
        <button class="versions" data-go="quality" data-id="${m.id}"><span>${m.versions.length} ${m.versions.length === 1 ? 'versión' : 'versiones'}</span><span class="tags">${tagList(best)}</span>${icon('chevron', 18)}</button>
        <p class="overview">${m.overview}</p>
        <dl class="facts"><dt>Dirección</dt><dd>${m.director}</dd><dt>Reparto</dt><dd>${m.cast.join(', ')}</dd><dt>Estado</dt><dd>Sin empezar</dd></dl>
        <h3>Reparto</h3><div class="rail cast">${m.cast.map((c) => `<span class="person"><i>${c.split(' ').map((w) => w[0]).join('').slice(0, 2)}</i><small>${c}</small></span>`).join('')}</div>
        <h3>Información técnica</h3><dl class="facts tech"><dt>Vídeo</dt><dd>${best.res} · ${best.codec}${best.hdr ? ' · ' + best.hdr : ''}</dd><dt>Audio</dt><dd>${best.audio} ${best.ch} · ${best.langs.join(', ')}</dd>${best.size ? `<dt>Tamaño</dt><dd>${best.size}</dd>` : ''}</dl>
        ${tmdbNote}</div>`;
  }

  function episodesList(t, show, season, compact = false) {
    const sn = show.seasons.find((x) => x.n === season) || show.seasons[0];
    return `<div class="eps ${compact ? 'compact' : ''}">${sn.eps.map((name, i) => {
      const watched = season === 1 || (season === 2 && i < 2);
      const current = season === 2 && i === 2;
      const p = current ? 0.6 : 0;
      return `<button class="ep ${watched ? 'seen' : ''} ${current ? 'now' : ''}" data-go="player">
        <span class="ep-thumb">${art({ ...show, id: show.id + season + i, hue: show.hue + i * 9 }, true)}${p ? `<span class="cw-bar"><i style="width:${p * 100}%"></i></span>` : ''}${watched ? `<span class="seen-badge">${icon('check', 14)}</span>` : ''}</span>
        <span class="ep-body"><b>${i + 1}. ${name}</b><small>${42 + (i % 4) * 3} min${current ? ' · quedan 21 min' : ''}</small>${compact ? '' : `<span class="ep-ov">Sinopsis del episodio ${i + 1}: la expedición se enfrenta a un nuevo tramo de costa.</span>`}</span></button>`;
    }).join('')}</div>`;
  }

  function seasonPicker(t, show, season) {
    if (t.v === 'native') return `<button class="menu-btn" data-sheet="seasons">Temporada ${season} ${icon('down', 16)}</button>`;
    if (t.v === 'library') return `<div class="row between"><button class="menu-btn" data-sheet="seasons">Temporada ${season} · ${show.seasons[season - 1].eps.length} ep. ${icon('down', 16)}</button><button class="link">Marcar temporada como vista</button></div>`;
    return `<div class="season-tabs">${show.seasons.map((x) => `<button class="${x.n === season ? 'on' : ''}" data-set="season=${x.n}">${t.v === 'oled' ? String(x.n).padStart(2, '0') : 'Temporada ' + x.n}</button>`).join('')}</div>`;
  }

  function show(t, s) {
    const sh = byId(s.id && s.id.startsWith('s') ? s.id : 's1');
    const season = s.season || 2;
    return `${detailHeader(t, sh, 'Serie')}
      <div class="pad">
        <div class="next-ep"><span class="ne-k">Siguiente episodio</span><b>T2 · E3 · Deriva</b><small>Quedan 21 min</small>
          <button class="btn primary" data-go="player">${icon('play', 18)} Continuar</button></div>
        <div class="row actions"><button class="btn ghost" data-sheet="trailer">${icon('film', 18)} Tráiler</button><button class="btn ghost">${icon('heart', 18)} En favoritos</button><button class="btn ghost">${icon('check', 18)} Vista</button></div>
        <p class="overview">${sh.overview}</p>
        <dl class="facts"><dt>Creación</dt><dd>${sh.creator}</dd><dt>Reparto</dt><dd>${sh.cast.join(', ')}</dd></dl>
        ${seasonPicker(t, sh, season)}
        ${episodesList(t, sh, season)}
        ${tmdbNote}</div>`;
  }

  // ------------------------------------------------------------- Sheets
  function sheet(t, s) {
    const sh = byId('s1');
    const m = byId(s.id && s.id.startsWith('m') ? s.id : 'm1');
    const wrap = (title, body, opt = {}) => `<div class="scrim" data-close></div><div class="sheet ${opt.cls || ''}" role="dialog" aria-label="${title}"><span class="grabber"></span><div class="sheet-h"><h2>${title}</h2><button class="icon-btn" data-close aria-label="Cerrar">${icon('close')}</button></div>${body}</div>`;
    switch (s.sheet) {
      case 'seasons':
        return wrap('Temporadas', `<div class="opt-list">${sh.seasons.map((x) => `<button class="opt ${x.n === (s.season || 2) ? 'on' : ''}" data-set="season=${x.n}" data-close><span><b>Temporada ${x.n}</b><small>${x.eps.length} episodios · ${x.n === 1 ? 'Vista' : x.n === 2 ? '2 de 8 vistos' : 'Sin empezar'}</small></span>${progressRing(x.n === 1 ? 1 : x.n === 2 ? 0.25 : 0)}</button>`).join('')}</div>`);
      case 'quality':
        return wrap('Elige versión', `<div class="q-list">${m.versions.map((v, i) => `<div class="q-card ${i === 0 ? 'best' : ''}">
            <button class="q-main" data-go="player"><span class="q-big q-${v.res.toLowerCase()}">${v.res}</span><span class="q-body"><span class="tags">${v.hdr ? `<span class="tag tag-hdr">${v.hdr}</span>` : ''}<span class="tag">${v.codec}</span><span class="tag">${v.audio} ${v.ch}</span></span><small>${v.langs.join(' · ')}${v.size ? ' · ' + v.size : ''}</small></span>${icon('play', 20)}</button>
            <details ${i === 0 ? 'open' : ''}><summary>Información avanzada</summary><code>${v.file}</code></details></div>`).join('')}</div>
            <p class="hint">Solo se muestran datos detectados en el archivo. Lo desconocido no se indica.</p>`);
      case 'cwmenu':
        return wrap('Cartógrafos · T2 E3', `<div class="opt-list"><button class="opt" data-go="player">${icon('play')} <span><b>Continuar</b></span></button><button class="opt" data-go="show" data-id="s1">${icon('info')} <span><b>Ir a la ficha</b></span></button><button class="opt">${icon('check')} <span><b>Marcar como visto</b></span></button><button class="opt danger" data-close>${icon('trash')} <span><b>Quitar de Seguir viendo</b><small>También borra su fotograma guardado</small></span></button></div>`);
      case 'sections':
        return wrap('Personalizar inicio', `<div class="opt-list">${['Seguir viendo', 'Últimas incorporaciones', 'Películas', 'Series', 'Favoritos', 'Mejor valoradas', 'Colecciones', 'Pendientes de ver', 'Recomendaciones de tu biblioteca', 'Actividad reciente'].map((x, i) => `<div class="opt">${icon('drag', 18, 'muted')}<span><b>${x}</b></span><span class="switch ${i < 7 ? 'on' : ''}"></span></div>`).join('')}</div><p class="hint">Arrastra para reordenar. Las recomendaciones solo usan tu biblioteca local.</p>`);
      case 'sort':
        return wrap('Ordenar y filtrar', `<div class="opt-list">${['Nombre A–Z', 'Añadidas recientemente', 'Año de estreno', 'Mejor valoradas', 'Duración'].map((x, i) => `<button class="opt ${i === 0 ? 'on' : ''}" data-close><span><b>${x}</b></span>${i === 0 ? icon('check') : ''}</button>`).join('')}</div><h3 class="sheet-sub">Calidad</h3><div class="chips">${chip('4K')}${chip('1080p', true)}${chip('720p')}${chip('HDR / DV')}</div>`);
      case 'trailer':
        return wrap('Tráiler', `<div class="trailer">${art(m, true)}<span class="cw-play">${icon('play', 26)}</span></div><p class="hint">Se abre el tráiler oficial publicado por el estudio.</p>`);
      case 'audio':
        return wrap('Audio y subtítulos', `<div class="two"><div><h3 class="sheet-sub">Audio</h3><div class="opt-list">${['Español · Dolby Atmos 7.1', 'Inglés · Dolby Atmos 7.1', 'Español · AC-3 5.1'].map((x, i) => `<button class="opt ${i === 0 ? 'on' : ''}"><span><b>${x}</b></span>${i === 0 ? icon('check') : ''}</button>`).join('')}</div></div><div><h3 class="sheet-sub">Subtítulos</h3><div class="opt-list">${['Desactivados', 'Español (forzados)', 'Español', 'Inglés', 'Buscar en línea…'].map((x, i) => `<button class="opt ${i === 1 ? 'on' : ''}"><span><b>${x}</b></span>${i === 1 ? icon('check') : ''}</button>`).join('')}</div></div></div>`, { cls: 'wide' });
      default:
        return '';
    }
  }

  // ------------------------------------------------------ Otras pantallas
  function seasons(t, s) { return show(t, { ...s, id: 's1' }); }
  function episodes(t, s) {
    const sh = byId('s1');
    const season = s.season || 2;
    return `${header(t, 'Episodios', { back: true, actions: `<button class="icon-btn" data-sheet="seasons">${icon('list')}</button>` })}
      <div class="pad"><p class="sub-h">${sh.title} · Temporada ${season}</p>${seasonPicker(t, sh, season)}${episodesList(t, sh, season, false)}</div>`;
  }
  function quality(t, s) { return movie(t, { ...s, id: 'm1' }); }

  function cont(t) {
    return `${header(t, 'Seguir viendo', { back: t.v !== 'native', actions: `<button class="link">Editar</button>` })}
      <div class="pad"><div class="cw-grid">${D.continueWatching.map((c) => continueCard(c, { cls: 'cw-full' })).join('')}</div>
      <p class="hint">Imagen: fotograma capturado durante la reproducción; si no existe, imagen del episodio, fondo oficial o carátula.</p></div>`;
  }

  function favorites(t) {
    const favs = D.favorites.map(byId);
    return `${header(t, 'Favoritos', { actions: `<button class="icon-btn" data-sheet="sort">${icon('filter')}</button>` })}
      ${t.v === 'native' ? '<div class="seg"><button class="on">Todo</button><button>Películas</button><button>Series</button><button>Pendientes</button></div>' : `<div class="chips">${chip('Todo', true)}${chip('Películas')}${chip('Series')}${chip('Pendientes')}</div>`}
      <div class="grid ${t.v === 'oled' ? 'g2' : t.v === 'library' ? 'g4' : 'g3'} ${t.v === 'signature' ? 'drop' : ''}">${favs.map((f) => poster(f, { sub: f.year || f.years })).join('')}</div>
      <div class="pad"><button class="btn ghost full">${icon('download', 18)} Exportar favoritos</button></div>`;
  }

  function search(t, s) {
    const q = s.q ?? 'mar';
    const ql = q.toLowerCase();
    const mm = D.movies.filter((m) => m.title.toLowerCase().includes(ql) || m.overview.toLowerCase().includes(ql));
    const ss = D.series.filter((m) => m.title.toLowerCase().includes(ql) || m.overview.toLowerCase().includes(ql));
    return `${header(t, 'Buscar')}
      <div class="pad"><label class="search-field">${icon('search', 18)}<input id="q" value="${q}" placeholder="Títulos, reparto, géneros" autocomplete="off"><button class="icon-btn" data-set="q=">${icon('close', 16)}</button></label>
      <div class="chips">${chip('Género ▾')}${chip('Año ▾')}${chip('Calidad ▾')}${chip('Solo sin ver')}</div>
      ${q ? `<h3>Películas · ${mm.length}</h3><div class="rows">${mm.map((m) => `<button class="row-item" data-go="movie" data-id="${m.id}"><span class="thumb">${art(m)}</span><span class="ri-body"><b>${m.title}</b><small>${m.year} · ${m.genres[0]} · ${m.versions[0].res}</small></span></button>`).join('') || '<p class="hint">Sin coincidencias.</p>'}</div>
      <h3>Series · ${ss.length}</h3><div class="rows">${ss.map((m) => `<button class="row-item" data-go="show" data-id="${m.id}"><span class="thumb">${art(m)}</span><span class="ri-body"><b>${m.title}</b><small>${m.years} · ${m.seasons.length} temporadas</small></span></button>`).join('') || '<p class="hint">Sin coincidencias.</p>'}</div>`
        : `<h3>Búsquedas recientes</h3><div class="rows">${['cartógrafos', 'dolby vision', 'faro'].map((r) => `<button class="row-item slim" data-set="q=${r}">${icon('history', 18)}<span class="ri-body"><b>${r}</b></span></button>`).join('')}</div>`}</div>`;
  }

  function settings(t) {
    const cats = [['palette', 'Apariencia', 'Tema, densidad de carátulas, modo compacto'], ['play', 'Reproducción', 'Reanudar, siguiente episodio, velocidad'], ['audio', 'Audio', 'Idioma preferido, passthrough'], ['sub', 'Subtítulos', 'Idioma, tamaño, estilo'], ['lib', 'Biblioteca', 'Carpetas, importación'], ['refresh', 'Sincronización', 'Carpeta de Archivos, comprobación en segundo plano'], ['broom', 'Limpieza', 'Duplicados y papelera recuperable'], ['db', 'Almacenamiento y caché', '341 MB en caché'], ['tag', 'Metadatos', 'TMDB, OMDb, idioma de fichas'], ['history', 'Historial', 'Seguir viendo, fotogramas'], ['shield', 'Privacidad', 'Datos locales, sin analítica'], ['chart', 'Diagnóstico', 'Registro y estado del motor'], ['info', 'Información', 'Versión, licencias, atribuciones']];
    const groups = t.v === 'native' || t.v === 'library' ? [cats.slice(0, 4), cats.slice(4, 8), cats.slice(8)] : [cats];
    return `${header(t, 'Ajustes')}
      <div class="pad">${groups.map((g) => `<div class="group">${g.map(([ic, n, d]) => `<button class="set-row"><span class="set-ic">${icon(ic, 18)}</span><span class="ri-body"><b>${n}</b><small>${d}</small></span>${icon('chevron', 16, 'muted')}</button>`).join('')}</div>`).join('')}
      <div class="group diag"><div class="set-row"><span class="ri-body"><b>Diagnóstico rápido</b><small>Motor: listo · Proveedor: conectado (credenciales ocultas) · TMDB: activo · Caché válida</small></span></div></div>
      <p class="hint">Versión 2.3.0 (14) · Ninguna contraseña, token o clave se muestra en esta pantalla.</p></div>`;
  }

  function library(t) {
    return `${header(t, 'Gestión de biblioteca', { back: true })}
      <div class="pad">
      <div class="stats">${[['Películas', D.stats.movies], ['Series', D.stats.series], ['Episodios', D.stats.episodes], ['En papelera', 7]].map(([l, n]) => `<div class="stat"><b>${n.toLocaleString('es-ES')}</b><small>${l}</small></div>`).join('')}</div>${statNote}
      <div class="sync">${icon('refresh', 18)}<span class="ri-body"><b>Biblioteca actualizada</b><small>Última comprobación ${D.stats.lastScan} · catálogo mostrado desde la caché al abrir</small></span></div>
      <div class="group">
        <button class="set-row">${icon('download', 18)}<span class="ri-body"><b>Importar NZB</b><small>También .manifest.json asociados</small></span></button>
        <div class="set-row">${icon('folder', 18)}<span class="ri-body"><b>Carpeta sincronizada</b><small>Archivos › En mi iPhone › App › NZB · incluye subcarpetas · nunca se borran originales</small></span></div>
        <button class="set-row">${icon('refresh', 18)}<span class="ri-body"><b>Actualizar ahora</b><small>Solo procesa archivos nuevos o modificados</small></span></button></div>
      <h3>Limpieza inteligente</h3>
      <div class="group">
        <div class="set-row"><span class="dot ok"></span><span class="ri-body"><b>Copias verificadas · 12</b><small>Mismas referencias NZB y metadatos</small></span><span class="switch on"></span></div>
        <div class="set-row"><span class="dot warn"></span><span class="ri-body"><b>Copias probables · 4</b><small>Mismo nombre técnico completo. Requiere confirmación</small></span><span class="switch"></span></div>
        <div class="set-row"><span class="dot muted"></span><span class="ri-body"><b>Misma versión, distinto peso · 2</b><small>Opcional. Se conservan resoluciones, HDR, idiomas y ediciones distintas</small></span><span class="switch"></span></div>
        <button class="btn primary full">${icon('broom', 18)} Revisar y retirar 12 copias</button></div>
      <div class="group"><button class="set-row">${icon('trash', 18)}<span class="ri-body"><b>Papelera recuperable · 7</b><small>Restaurar sin sobrescribir archivos existentes</small></span>${icon('chevron', 16, 'muted')}</button></div>
      <h3>Almacenamiento</h3>
      <div class="group"><div class="bar-stack"><i style="--w:62%;--c:var(--accent)"></i><i style="--w:22%;--c:var(--accent2)"></i><i style="--w:6%;--c:var(--text3)"></i></div>
        <div class="legend"><span><i style="background:var(--accent)"></i>Imágenes 212 MB</span><span><i style="background:var(--accent2)"></i>Metadatos 75 MB</span><span><i style="background:var(--text3)"></i>Fotogramas 21 MB</span></div>
        <button class="btn ghost full">Vaciar caché</button><p class="hint">No borra biblioteca, favoritos ni historial.</p></div></div>`;
  }

  function player(t) {
    const m = byId('m1');
    const top = `<div class="pl-top"><button class="icon-btn" data-back aria-label="Cerrar">${icon('close')}</button><div class="pl-title"><b>${m.title}</b><small>4K · Dolby Vision · Atmos</small></div><div class="row">${icon('cast')}${icon('pip')}${t.v === 'library' ? icon('info') : ''}</div></div>`;
    const scrub = `<div class="pl-scrub"><span>1:13:00</span><div class="track"><i class="buf" style="width:64%"></i><i class="cur" style="width:57%"></i><b style="left:57%"></b>${t.v === 'library' ? '<em class="chapter" style="left:30%"></em><em class="chapter" style="left:72%"></em>' : ''}</div><span>-54:00</span></div>`;
    const tools = `<div class="pl-tools"><button data-sheet="audio">${icon('audio', 18)} Audio</button><button data-sheet="audio">${icon('sub', 18)} Subtítulos</button><button>${icon('speed', 18)} 1×</button><button>${icon('lock', 18)}</button>${t.v === 'oled' ? '' : `<button>${icon('next', 18)} Siguiente</button>`}</div>`;
    const center = `<div class="pl-center"><button class="icon-btn">${icon('rew', 30)}</button><button class="pl-play">${icon('play', 38)}</button><button class="icon-btn">${icon('fwd', 30)}</button></div>`;
    const tech = t.v === 'library' ? '<div class="pl-tech">Vídeo 3840×2160 · HEVC Main10 · DV P8 · 23,976 fps<br>Audio E-AC-3 JOC 7.1 · ES · búfer 38 s · 94 Mb/s</div>' : '';
    return `<div class="pl pl-${t.v}"><div class="pl-video">${art(m, true)}</div><div class="pl-shade"></div>${top}${tech}${center}<div class="pl-bottom">${scrub}${tools}</div>
      <div class="pl-toast">${icon('clock', 16)} Reanudado en 1:13:00 · <u>Empezar desde el principio</u></div></div>`;
  }

  function states(t) {
    const sk = Array.from({ length: 6 }, () => '<div class="sk-card"><i class="sk sk-img"></i><i class="sk sk-line"></i><i class="sk sk-line short"></i></div>').join('');
    return `${header(t, 'Estados')}
      <div class="pad">
      <h3>Cargando (skeleton)</h3><div class="grid g3 sk-grid">${sk}</div>
      <h3>Biblioteca vacía</h3><div class="empty">${icon('lib', 40)}<b>Tu biblioteca está vacía</b><small>Importa archivos NZB propios o copia la carpeta en Archivos › En mi iPhone.</small><button class="btn primary">${icon('download', 18)} Importar</button></div>
      <h3>Error recuperable</h3><div class="banner err">${icon('offline', 20)}<span class="ri-body"><b>Sin conexión con el servicio de metadatos</b><small>Se muestran fichas guardadas. Nada se ha perdido.</small></span><button class="link">Reintentar</button></div>
      <div class="banner warn">${icon('info', 20)}<span class="ri-body"><b>No se pudo leer 1 archivo</b><small>“pack_07.nzb” está incompleto. Se reintentará al terminar de copiarse.</small></span></div>
      <h3>Sin resultados</h3><div class="empty slim">${icon('search', 32)}<b>Nada coincide con “zzz”</b><small>Prueba con otro título o quita filtros.</small></div></div>`;
  }

  window.renderScreen = (t, s) => {
    const map = { home, movies: (a, b) => catalog(a, b, 'movies'), series: (a, b) => catalog(a, b, 'series'), movie, show, seasons, episodes, quality, continue: cont, favorites, search, settings, library, player, states };
    return (map[s.screen] || home)(t, s);
  };
  window.renderSheet = sheet;
})();
