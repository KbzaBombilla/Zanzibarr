// Datos ficticios para los prototipos. Títulos, sinopsis y repartos son
// inventados; no se usa ninguna imagen ni marca real. Ningún dato procede de
// servicios externos.
window.DATA = (() => {
  const movies = [
    { id: 'm1', title: 'Horizonte de Cobalto', year: 2024, mins: 128, genres: ['Ciencia ficción', 'Drama'], rating: 7.9, age: '12', hue: 212, shape: 'orbit',
      overview: 'Una cartógrafa orbital descubre que el mapa que lleva veinte años dibujando oculta una ciudad que nadie recuerda haber construido.',
      director: 'Inés Valdivia', cast: ['Laura Ferrán', 'Óscar Medel', 'Nadia Robles', 'Tomás Liria'],
      versions: [
        { res: '4K', codec: 'HEVC', hdr: 'Dolby Vision', audio: 'Dolby Atmos', ch: '7.1', langs: ['ES', 'EN'], size: '58,2 GB', file: 'Horizonte.de.Cobalto.2024.2160p.UHD.BluRay.DV.HDR.HEVC.Atmos.7.1-GRP.mkv' },
        { res: '1080p', codec: 'H.264', hdr: null, audio: 'DTS', ch: '5.1', langs: ['ES'], size: '12,4 GB', file: 'Horizonte.de.Cobalto.2024.1080p.BluRay.x264.DTS-GRP.mkv' },
        { res: '720p', codec: 'H.264', hdr: null, audio: 'AAC', ch: '2.0', langs: ['ES'], size: null, file: 'horizonte_cobalto_720p.mkv' },
      ] },
    { id: 'm2', title: 'La Última Estación', year: 2023, mins: 104, genres: ['Thriller'], rating: 7.2, age: '16', hue: 18, shape: 'rails',
      overview: 'Un jefe de estación jubilado recibe cada noche la visita de un tren que ya no figura en ningún horario.',
      director: 'Marcos Arnedo', cast: ['Julio Saez', 'Carmen Udina', 'Iker Vela'],
      versions: [{ res: '1080p', codec: 'HEVC', hdr: 'HDR10', audio: 'E-AC-3', ch: '5.1', langs: ['ES', 'EN'], size: '6,1 GB', file: 'La.Ultima.Estacion.2023.1080p.WEB-DL.HDR.HEVC.DDP5.1-GRP.mkv' }] },
    { id: 'm3', title: 'El Jardín Sumergido', year: 2022, mins: 117, genres: ['Fantasía', 'Aventura'], rating: 8.1, age: '7', hue: 158, shape: 'waves',
      overview: 'Dos hermanas heredan un invernadero que, cada marea alta, se convierte en la entrada a otro mundo.',
      director: 'Sofía Brenes', cast: ['Alba Castell', 'Lucía Peral', 'Ramón Ochoa'],
      versions: [{ res: '4K', codec: 'HEVC', hdr: 'HDR10', audio: 'TrueHD', ch: '7.1', langs: ['ES', 'EN', 'FR'], size: '41,7 GB', file: 'El.Jardin.Sumergido.2022.2160p.BluRay.HDR10.HEVC.TrueHD.7.1-GRP.mkv' }] },
    { id: 'm4', title: 'Distrito Polar', year: 2021, mins: 96, genres: ['Acción'], rating: 6.8, age: '16', hue: 192, shape: 'grid',
      overview: 'En una ciudad bajo cero, una mensajera tiene una noche para cruzar los seis distritos con un paquete que nadie quiere recibir.',
      director: 'Pablo Ruano', cast: ['Irene Doce', 'Hugo Salas'],
      versions: [{ res: '1080p', codec: 'H.264', hdr: null, audio: 'AC-3', ch: '5.1', langs: ['ES'], size: '8,9 GB', file: 'Distrito.Polar.2021.1080p.BluRay.x264.AC3-GRP.mkv' }] },
    { id: 'm5', title: 'Sal y Cobre', year: 2020, mins: 132, genres: ['Drama', 'Historia'], rating: 7.6, age: '12', hue: 32, shape: 'sun',
      overview: 'La historia de tres generaciones de mineras en un pueblo donde el mar avanza un metro cada año.',
      director: 'Elena Garci', cast: ['Marta Ibar', 'Rosa Vidal', 'Andrés Moll'],
      versions: [{ res: '1080p', codec: 'HEVC', hdr: null, audio: 'AAC', ch: '2.0', langs: ['ES'], size: '4,3 GB', file: 'Sal.y.Cobre.2020.1080p.WEB.HEVC.AAC-GRP.mkv' }] },
    { id: 'm6', title: 'Órbita Baja', year: 2025, mins: 141, genres: ['Ciencia ficción'], rating: 7.4, age: '12', hue: 262, shape: 'orbit',
      overview: 'La tripulación de una estación de mantenimiento queda aislada cuando la Tierra deja de responder.',
      director: 'Raúl Senra', cast: ['Clara Mir', 'David Olmo', 'Saray Gil'],
      versions: [{ res: '4K', codec: 'AV1', hdr: 'HDR10+', audio: 'E-AC-3 Atmos', ch: '5.1', langs: ['ES', 'EN'], size: '22,0 GB', file: 'Orbita.Baja.2025.2160p.WEB-DL.HDR10Plus.AV1.DDPA5.1-GRP.mkv' }] },
    { id: 'm7', title: 'Kilómetro Cero', year: 2019, mins: 99, genres: ['Comedia'], rating: 6.9, age: 'TP', hue: 48, shape: 'rails',
      overview: 'Un taxista y una pianista atrapados en el mismo atasco durante toda una Nochevieja.',
      director: 'Lola Ferrer', cast: ['Nico Pons', 'Vera Lis'],
      versions: [{ res: '1080p', codec: 'H.264', hdr: null, audio: 'AAC', ch: '2.0', langs: ['ES'], size: null, file: 'km0_1080p.mp4' }] },
    { id: 'm8', title: 'El Faro Ciego', year: 2018, mins: 110, genres: ['Misterio'], rating: 7.0, age: '12', hue: 222, shape: 'beam',
      overview: 'Un farero sin vista guía barcos que solo él parece escuchar.',
      director: 'Jon Iriarte', cast: ['Aitor Lasa', 'Maite Ugarte'],
      versions: [{ res: '1080p', codec: 'HEVC', hdr: null, audio: 'DTS-HD MA', ch: '5.1', langs: ['ES', 'EU'], size: '14,8 GB', file: 'El.Faro.Ciego.2018.1080p.BluRay.HEVC.DTS-HD.MA.5.1-GRP.mkv' }] },
    { id: 'm9', title: 'Los Relojeros', year: 2024, mins: 122, genres: ['Drama', 'Misterio'], rating: 7.8, age: '12', hue: 340, shape: 'gears',
      overview: 'Un taller de relojes donde cada encargo adelanta un día la vida de su dueño.',
      director: 'Ana Quirós', cast: ['Germán Ruiz', 'Paula Sena'],
      versions: [{ res: '4K', codec: 'HEVC', hdr: 'Dolby Vision', audio: 'Dolby Atmos', ch: '7.1', langs: ['ES'], size: '49,9 GB', file: 'Los.Relojeros.2024.2160p.DV.HEVC.Atmos-GRP.mkv' }] },
    { id: 'm10', title: 'Veranos de Arena', year: 2017, mins: 93, genres: ['Romance'], rating: 6.5, age: '7', hue: 28, shape: 'waves',
      overview: 'Cada agosto, el mismo chiringuito. Cada agosto, una despedida distinta.',
      director: 'Marta Lo', cast: ['Celia Roca', 'Iván Mena'],
      versions: [{ res: '720p', codec: 'H.264', hdr: null, audio: 'AAC', ch: '2.0', langs: ['ES'], size: '2,1 GB', file: 'Veranos.de.Arena.2017.720p.WEB.x264-GRP.mkv' }] },
    { id: 'm11', title: 'Mareas de Ceniza', year: 2023, mins: 135, genres: ['Bélico', 'Drama'], rating: 8.0, age: '16', hue: 8, shape: 'sun',
      overview: 'Una enfermera y un desertor cruzan una isla volcánica en plena evacuación.',
      director: 'Bruno Lago', cast: ['Eva Torre', 'León Abad'],
      versions: [{ res: '1080p', codec: 'HEVC', hdr: 'HDR10', audio: 'E-AC-3', ch: '5.1', langs: ['ES', 'EN'], size: '9,7 GB', file: 'Mareas.de.Ceniza.2023.1080p.HDR.HEVC.DDP5.1-GRP.mkv' }] },
    { id: 'm12', title: 'Ciudad de Papel Azul', year: 2022, mins: 101, genres: ['Animación'], rating: 7.3, age: 'TP', hue: 200, shape: 'grid',
      overview: 'Un niño dibuja cada noche una calle nueva; cada mañana alguien vive en ella.',
      director: 'Teo Marín', cast: ['Voces: Lía Sol', 'Pau Roig'],
      versions: [{ res: '1080p', codec: 'H.264', hdr: null, audio: 'AAC', ch: '5.1', langs: ['ES', 'CA'], size: '3,8 GB', file: 'Ciudad.de.Papel.Azul.2022.1080p.WEB.x264-GRP.mkv' }] },
  ];

  const series = [
    { id: 's1', title: 'Cartógrafos', years: '2022–2025', genres: ['Drama', 'Aventura'], rating: 8.4, age: '12', hue: 170, shape: 'waves',
      overview: 'Una expedición del siglo XIX intenta trazar el mapa de una costa que cambia de forma cada noche.',
      creator: 'Irene Salvat', cast: ['Bruno Iglesias', 'Mar Font', 'Ken Oduya'],
      seasons: [
        { n: 1, eps: ['La costa móvil', 'Brújulas', 'El cabo sin nombre', 'Marea muerta', 'Los que vuelven', 'Tinta'] },
        { n: 2, eps: ['Norte verdadero', 'El faro de Ares', 'Deriva', 'Islas de niebla', 'Sondas', 'Bajamar', 'La carta perdida', 'Meridiano'] },
        { n: 3, eps: ['Fin del mapa', 'Escala', 'Cuadernos', 'Contracorriente'] },
      ] },
    { id: 's2', title: 'Ciudad Vertical', years: '2024', genres: ['Ciencia ficción'], rating: 7.7, age: '16', hue: 280, shape: 'grid',
      overview: 'En una torre de cuatrocientos pisos, una inspectora investiga un crimen que ocurrió en un piso que no existe.',
      creator: 'Hugo Barea', cast: ['Silvia Nuño', 'Enzo Prat'],
      seasons: [{ n: 1, eps: ['Planta 0', 'Ascensores', 'Planta 212', 'Mantenimiento', 'Azotea'] }] },
    { id: 's3', title: 'Frontera Norte', years: '2021–2023', genres: ['Thriller'], rating: 7.9, age: '16', hue: 205, shape: 'beam',
      overview: 'Dos guardas forestales en lados opuestos de una frontera de montaña comparten un secreto.',
      creator: 'Lara Aizpuru', cast: ['Unai Gil', 'Noa Rius'],
      seasons: [{ n: 1, eps: ['Nieve', 'Huellas', 'Refugio', 'Paso'] }, { n: 2, eps: ['Deshielo', 'Lobos', 'Avalancha', 'Cumbre', 'Ladera'] }] },
    { id: 's4', title: 'Los Archiveros', years: '2025', genres: ['Comedia', 'Misterio'], rating: 7.1, age: '7', hue: 40, shape: 'gears',
      overview: 'El archivo municipal más pequeño de España guarda documentos de un pueblo que se mudó entero en 1971.',
      creator: 'Pepa Calvo', cast: ['Toni Mas', 'Rocío Lin', 'Ernesto Gil'],
      seasons: [{ n: 1, eps: ['Expediente 1', 'Legajo', 'Microfilm', 'Sello', 'Catálogo', 'Índice'] }] },
  ];

  // Seguir viendo: datos ficticios coherentes con el historial real
  // (posición, duración, temporada/episodio). La imagen es un "fotograma"
  // generado con CSS que imita la captura real del reproductor.
  const continueWatching = [
    { ref: 's1', kind: 'series', s: 2, e: 3, epTitle: 'Deriva', pos: 1860, dur: 3120, frame: 'frame-sea' },
    { ref: 'm1', kind: 'movie', pos: 4380, dur: 7680, frame: 'frame-space' },
    { ref: 's2', kind: 'series', s: 1, e: 4, epTitle: 'Mantenimiento', pos: 640, dur: 2760, frame: null, still: true },
    { ref: 'm9', kind: 'movie', pos: 2100, dur: 7320, frame: null },
  ];

  const favorites = ['m3', 's1', 'm9', 'm6', 's3'];

  // Estadísticas reales de la app: en la demo son números de ejemplo
  // marcados como tales en la interfaz.
  const stats = { movies: 1284, series: 96, episodes: 3412, hours: 211, lastScan: 'hace 2 min' };

  return { movies, series, continueWatching, favorites, stats };
})();
