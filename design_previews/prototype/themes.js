// Las cinco propuestas. Cada una define tokens (sistema de diseño) y
// variantes de estructura: no son la misma pantalla con otro color.
window.THEMES = {
  A: {
    code: 'A', name: 'Cinematic Premium', tagline: 'Plataforma de streaming de alta gama',
    v: 'cinema',
    tokens: {
      bg: '#07080c', surface: '#12141b', surface2: '#1b1e28', line: 'rgba(255,255,255,.08)',
      text: '#f4f1ea', text2: 'rgba(244,241,234,.66)', text3: 'rgba(244,241,234,.42)',
      accent: '#e8b45a', accent2: '#c6843a', onAccent: '#1a1206', danger: '#ff6b5b', ok: '#7fd18b',
      radius: '10px', radiusLg: '18px', radiusPill: '999px',
      font: '"Segoe UI Variable Display","Segoe UI",-apple-system,system-ui,sans-serif',
      display: 'Georgia,"Times New Roman",serif', displayWeight: '700', displayTracking: '-.01em',
      navBg: 'linear-gradient(180deg,rgba(7,8,12,0) 0%,rgba(7,8,12,.92) 38%)',
    },
    principles: ['Imagen a sangre como protagonista', 'Tipografía de cartel con serifa', 'Dorado como único acento', 'Transiciones lentas (320 ms, ease-out)'],
  },
  B: {
    code: 'B', name: 'Apple Native', tagline: 'Minimalismo y materiales de iOS',
    v: 'native',
    tokens: {
      bg: '#000000', surface: '#1c1c1e', surface2: '#2c2c2e', line: 'rgba(84,84,88,.55)',
      text: '#ffffff', text2: 'rgba(235,235,245,.62)', text3: 'rgba(235,235,245,.32)',
      accent: '#0a84ff', accent2: '#5e5ce6', onAccent: '#ffffff', danger: '#ff453a', ok: '#30d158',
      radius: '12px', radiusLg: '14px', radiusPill: '999px',
      font: '-apple-system,"SF Pro Text","Segoe UI Variable Text","Segoe UI",system-ui,sans-serif',
      display: '-apple-system,"SF Pro Display","Segoe UI Variable Display","Segoe UI",system-ui,sans-serif', displayWeight: '700', displayTracking: '-.02em',
      navBg: 'rgba(22,22,24,.78)',
    },
    principles: ['Títulos grandes que colapsan', 'Listas agrupadas inset', 'Barra de pestañas con material translúcido', 'Hojas modales con detents'],
  },
  C: {
    code: 'C', name: 'OLED Cinema', tagline: 'Negro absoluto, contraste e inmersión',
    v: 'oled',
    tokens: {
      bg: '#000000', surface: '#0a0a0a', surface2: '#141414', line: 'rgba(255,255,255,.07)',
      text: '#ffffff', text2: 'rgba(255,255,255,.6)', text3: 'rgba(255,255,255,.34)',
      accent: '#5cf2d6', accent2: '#2bb8ff', onAccent: '#001410', danger: '#ff4d6d', ok: '#5cf2d6',
      radius: '16px', radiusLg: '26px', radiusPill: '999px',
      font: '"Segoe UI Variable Text","Segoe UI",-apple-system,system-ui,sans-serif',
      display: 'Bahnschrift,"DIN Alternate","Segoe UI",system-ui,sans-serif', displayWeight: '600', displayTracking: '.02em',
      navBg: 'rgba(16,16,16,.86)',
    },
    principles: ['Píxeles apagados = fondo #000', 'Un único acento turquesa', 'Elementos flotantes en cápsula', 'Ruido visual mínimo'],
  },
  D: {
    code: 'D', name: 'Modern Media Library', tagline: 'Organización y gestión de bibliotecas grandes',
    v: 'library',
    tokens: {
      bg: '#0f1115', surface: '#171a21', surface2: '#20242d', line: 'rgba(255,255,255,.08)',
      text: '#eef1f6', text2: 'rgba(238,241,246,.64)', text3: 'rgba(238,241,246,.4)',
      accent: '#7c9cff', accent2: '#55d6a5', onAccent: '#0b1022', danger: '#ff6b6b', ok: '#55d6a5',
      radius: '8px', radiusLg: '12px', radiusPill: '999px',
      font: '"Segoe UI Variable Text","Segoe UI",-apple-system,system-ui,sans-serif',
      display: '"Segoe UI Variable Display","Segoe UI",-apple-system,system-ui,sans-serif', displayWeight: '650', displayTracking: '-.01em',
      navBg: 'rgba(15,17,21,.94)',
    },
    principles: ['Densidad configurable', 'Filtros siempre a un toque', 'Datos técnicos legibles', 'Lista y cuadrícula intercambiables'],
  },
  E: {
    code: 'E', name: 'Signature', tagline: 'Identidad propia: “Marea”',
    v: 'signature',
    tokens: {
      bg: '#0b0f14', surface: '#121922', surface2: '#1a2430', line: 'rgba(160,220,230,.10)',
      text: '#f2efe8', text2: 'rgba(242,239,232,.66)', text3: 'rgba(242,239,232,.4)',
      accent: '#ff8a5c', accent2: '#3fc7c2', onAccent: '#24100a', danger: '#ff5f6d', ok: '#3fc7c2',
      radius: '14px', radiusLg: '22px', radiusPill: '999px',
      font: '"Segoe UI Variable Text","Segoe UI",-apple-system,system-ui,sans-serif',
      display: '"Segoe UI Variable Display","Segoe UI",-apple-system,system-ui,sans-serif', displayWeight: '800', displayTracking: '-.03em',
      navBg: 'rgba(14,20,28,.88)',
    },
    principles: ['Coral (acción) + laguna (estado)', 'Onda como motivo gráfico', 'Esquinas “gota” asimétricas', 'Movimiento de marea: 240 ms + rebote suave'],
  },
};

window.SCREENS = [
  ['home', 'Inicio'], ['movies', 'Películas'], ['series', 'Series'], ['movie', 'Ficha de película'],
  ['show', 'Ficha de serie'], ['seasons', 'Selector de temporadas'], ['episodes', 'Selector de episodios'],
  ['quality', 'Selector de calidades'], ['continue', 'Seguir viendo'], ['favorites', 'Favoritos'],
  ['search', 'Buscador'], ['settings', 'Ajustes'], ['library', 'Gestión de biblioteca'],
  ['player', 'Reproductor'], ['states', 'Vacío, error y carga'],
];

window.DEVICES = {
  iphone: { name: 'iPhone 17 Pro Max', w: 440, h: 956, radius: 62, island: true },
  ipad: { name: 'iPad (11")', w: 820, h: 1180, radius: 28, island: false },
  desktop: { name: 'Escritorio', w: 1280, h: 800, radius: 12, island: false },
  tv: { name: 'Televisión 1080p', w: 1920, h: 1080, radius: 0, island: false },
};
