# InnerTube — informe de diagnóstico

## Fecha

25 de diciembre de 2026 (la respuesta HTTP del servidor llegó el 26/12/2026 a las 03:43 UTC).

## Búsqueda (`/search`)

- **Endpoint:** `POST https://music.youtube.com/youtubei/v1/search?prettyPrint=false`
- **Código HTTP:** `200`
- **Tamaño de la respuesta:** `245269` bytes (respuesta original, antes de sanitizar)
- **Perfil de cliente usado:** `WEB_REMIX`, `clientVersion = 1.20261213.16.00`, `hl = es`, `gl = GT`
  - La versión se verificó en `https://music.youtube.com/` el 25/12/2026 (`INNERTUBE_CLIENT_VERSION`).
- **¿Contiene la cadena `musicShelfRenderer`?** No (`0` apariciones).
- **¿Contiene la cadena `musicResponsiveListItemRenderer`?** Sí (`31` apariciones).

La respuesta real venía envuelta en `contents → tabbedSearchResultsRenderer → tabs[0] → tabRenderer → content → sectionListRenderer → contents`:

- `contents[0].musicCardShelfRenderer.contents[...]` con 3 `musicResponsiveListItemRenderer`.
- `contents[1...].itemSectionRenderer.contents[0].musicResponsiveListItemRenderer` con el resto.
- No había ningún `musicShelfRenderer`, por eso la ruta fija del parser anterior devolvía una lista vacía.

La versión de cliente que había en el código (`1.20251218.01.00`) también respondió `200` y con la misma forma (`0` `musicShelfRenderer`, `31` `musicResponsiveListItemRenderer`), pero se actualizó a la versión vigente verificada hoy.

### Sanitización de `Fixtures/search.json`

Se guardó la respuesta real en `Tests/MusicphileCoreTests/Fixtures/search.json` eliminando:

- `responseContext` (incluía `visitorData` y metadatos de sesión/tracking).
- Cualquier campo con claves de cookies, sesión, tokens, cuenta, `trackingParams` o `clickTrackingParams`.
- `channelId` y `browseId` (identificadores de canal/cuenta).
- Cualquier query string de URLs que pudiera contener tokens o parámetros de sesión.

### Filtros de búsqueda (`params`)

**Fuente:** `chipCloudRenderer` del header de la respuesta de `/search`
(`Fixtures/search.json`, consulta «daft punk», 26/12/2026). Cada chip trae
`navigationEndpoint.searchEndpoint` con `query` y `params`. Para filtrar, se
envía el valor en el campo `params` de nivel superior del cuerpo del
`POST /search` (junto a `query` y `context`).

| Chip (filtro de la app) | `params` observado |
|---|---|
| Todo (sin filtro) | _(no se envía `params`)_ |
| Canciones | `EgWKAQIIAWoSEAUQAxAOEAkQChAEEBAQFRAR` |
| Álbumes | `EgWKAQIYAWoSEAUQAxAOEAkQChAEEBAQFRAR` |
| Playlists («Listas de reproducción destacadas») | `EgeKAQQoADgBahIQBRADEA4QCRAKEAQQEBAVEBE%3D` |
| Listas de la comunidad (no usado en la app) | `EgeKAQQoAEABahIQBRADEA4QCRAKEAQQEBAVEBE%3D` |

Notas verificadas el 26/12/2026 con búsquedas reales (`python3`, perfil
WEB_REMIX, consulta «michael jackson»):

- Los `params` de cada chip varían según la consulta/sesión (el sufijo
  cambia; p. ej. Canciones para «michael jackson»:
  `EgWKAQIIAWoSEAUQEBADEAQQCRAKEA4QFRAR`). Aun así, los `params` del fixture
  (consulta «daft punk») filtraron correctamente los resultados de otra
  consulta: se usaron los valores del fixture en el código porque son los
  versionados y se verificó su funcionamiento cruzado.
- El tipo de filtro se codifica en el prefijo protobuf del `params`
  (Canciones `…0801…`, Álbumes `…1801…` dentro del campo 17); el sufijo
  es una lista de valores que cambia por consulta y no altera el filtrado.
- Respuesta con filtro activo: `tabbedSearchResultsRenderer` con una sola
  sección `musicShelfRenderer` titulada «Canciones», «Álbumes» o «Listas de
  reproducción destacadas». Estructura de fila por tipo:
  - **Canción:** sin `navigationEndpoint` a nivel de fila; `videoId` en
    `playlistItemData` o en el `watchEndpoint` del overlay de reproducción.
  - **Álbum:** `navigationEndpoint.browseEndpoint` a nivel de fila con
    `browseId` «MPREb_...» y `pageType = MUSIC_PAGE_TYPE_ALBUM`; título en
    `flexColumns[0]` y «Álbum • artista • año» en `flexColumns[1]`.
  - **Playlist:** `navigationEndpoint.browseEndpoint` a nivel de fila con
    `browseId` «VL...» y `pageType = MUSIC_PAGE_TYPE_PLAYLIST`.
  - **Artista:** `navigationEndpoint.browseEndpoint` a nivel de fila con
    `pageType = MUSIC_PAGE_TYPE_ARTIST`; el detalle está en «Artistas en
    búsqueda».
  - **Canal de usuario / pódcast:** `browseEndpoint` a nivel de fila con esos
    `pageType`; sin categoría en la interfaz (se descartan).

## Artistas en búsqueda

Ruta verificada el 26/12/2026 con una búsqueda real de «Daft Punk» (`WEB_REMIX`,
`hl=es`, `gl=GT`) y en `Tests/MusicphileCoreTests/Fixtures/search.json`:

- **Ruta al item:** `contents.tabbedSearchResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.contents[i].itemSectionRenderer.contents[0].musicResponsiveListItemRenderer`
  (también puede aparecer dentro de `...contents[i].musicCardShelfRenderer.contents[]`).
  En el fixture sanitizado las dos filas de artista están en `contents[4]` y
  `contents[17]`.
- **Tipo:** `navigationEndpoint.browseEndpoint.browseEndpointContextSupportedConfigs.browseEndpointContextMusicConfig.pageType`
  vale `MUSIC_PAGE_TYPE_ARTIST` (2 filas en el fixture: «The Weeknd» y
  «Kavinsky»). No se clasifican como artistas los canales de usuario
  (`MUSIC_PAGE_TYPE_USER_CHANNEL`) ni los pódcasts.
- **`browseId`:** `navigationEndpoint.browseEndpoint.browseId`. En la respuesta
  real es el identificador público del canal (`UC...`), p. ej.
  `UClYV6hHlupm_S_ObS1W-DYw` para «The Weeknd». El fixture sanitizado eliminó
  `browseId`; el parser descarta esas filas y las cuenta en `skipped` cuando
  falta, y con la respuesta real crea un `SearchItem` de tipo `.artist` usando
  ese `browseId` como `id` y `browseId`.
- **Nombre:** `flexColumns[0].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text`.
- **Miniatura:** `thumbnail.musicThumbnailRenderer.thumbnail.thumbnails[]`
  (se elige la de mayor área; en el fixture son de 60×60 y 120×120).
- **Suscriptores / oyentes mensuales:** `flexColumns[1].musicResponsiveListItemFlexColumnRenderer.text.runs[]`
  contiene «Artista», « • » y el texto de oyentes, p. ej.
  «272 M usuarios mensuales». Es solo informativo y no se guarda en
  `SearchItem`; el nombre del artista sale de `flexColumns[0]`.
- La tarjeta superior `musicCardShelfRenderer` no se convierte en item de
  artista por sí sola; el parser recorre únicamente los
  `musicResponsiveListItemRenderer`.

## Player (`/player`)

- **Endpoint:** `POST https://music.youtube.com/youtubei/v1/player?prettyPrint=false`
- **Vídeo consultado:** `uSFXOBaqiR8` (primer resultado de la búsqueda "daft punk").
- **Código HTTP:** `200`
- **Tamaño de la respuesta:** `31629` bytes (respuesta original, antes de sanitizar)
- **Perfil de cliente usado:** `IOS_PRODUCER`, `clientVersion = 0.147.945`, `hl = es`, `gl = US`
- **Resultado:** `playabilityStatus.status = "OK"`, `adaptiveFormats` con 6 formatos de vídeo y 2 de audio `audio/mp4` con `url` directa.
- **`signatureCipher`:** no aparece en la respuesta guardada. La URL directa de mayor bitrate fue el itag `140` (`audio/mp4; codecs="mp4a.40.2"`, `131059` bps), por delante del itag `139` (`50437` bps).

Notas de los sondeos reales:

- `WEB_REMIX` contra `/player` devolvió `200` con `UNPLAYABLE` ("Es necesario volver a cargar la página.") y sin `streamingData`, tanto con la versión anterior como con la vigente y con `visitorData` de sesión.
- `VISIONOS` devolvió `OK` para `dQw4w9WgXcQ`, pero `LOGIN_REQUIRED` para las pistas de música de la búsqueda.
- `IOS_PRODUCER` devolvió `OK` y URLs directas para la pista de música; por eso `InnerTubeClient` usa `WEB_REMIX` para `/search` e `IOS_PRODUCER` para `/player`.
- Si en el futuro el formato elegido solo trae `signatureCipher`, `StreamSelector` devuelve `InnerTubeError.cipheredStream` sin intentar descifrarlo. En esta respuesta real no hubo texto de cifrado que registrar.
- La respuesta de `/player` no cambió: para `uSFXOBaqiR8`, `videoDetails.lengthSeconds` es `"164"` y el formato elegido (`itag=140`) trae `approxDurationMs="164381"` y `contentLength="2662614"`. La duración real del contenedor MP4 (`mvhd`/`mdhd` = `7249232/44100`) y la suma de los 17 fragmentos de `sidx` es `164.381678 s`, coherente con `approxDurationMs`.
- AVFoundation/AVPlayer en macOS reporta la duración de estos MP4 fragmentados servidos por HTTP como el doble (`AVPlayerItem.duration` = `328.751746 s`, `loadedTimeRanges` = `0–328.763 s` en `Veridis Quo (Edit)`; `785.455 s` para `Voyager` con `approxDurationMs=392733`), aunque el audio real termina a `~164.38 s`. Por eso `InnerTubeClient.resolveStream` usa `approxDurationMs` (fallback `lengthSeconds`) y `PlaybackService` fija `AVPlayerItem.forwardPlaybackEndTime` a esa duración; no se debe usar `AVPlayerItem.duration`/`AVURLAsset.load(.duration)` como duración fiable de estos formatos.

### Sanitización de `Fixtures/player.json`

Se guardó la respuesta real en `Tests/MusicphileCoreTests/Fixtures/player.json` eliminando:

- `responseContext` (`visitorData`, `responseId`, etc.), `playbackTracking` y `playerConfig`.
- `trackingParams`, `clickTrackingParams`, `channelId` y cualquier campo sensible.
- Los query strings de las URLs se redujeron a parámetros seguros (`itag`, `mime`, `dur`, `clen`, `lmt`, `source`), descartando tokens de firma, expiración, `ei`, `ip`, etc.

## Browse de álbum (`MPREb_7ltM34kr0mH`)

- **Fecha del sondeo:** 26 de diciembre de 2026.
- **Endpoint:** `POST https://music.youtube.com/youtubei/v1/browse?prettyPrint=false`
- **Cuerpo:** `{"browseId":"MPREb_7ltM34kr0mH"}` (álbum «Discovery» de Daft Punk, obtenido de la búsqueda «daft punk»).
- **Perfil de cliente usado:** `WEB_REMIX`, `clientVersion = 1.20261213.16.00`, `hl = es`, `gl = GT`.
- **Código HTTP:** `200`.
- **Tamaño de la respuesta:** `785292` bytes (respuesta original, antes de sanitizar); `Fixtures/album.json` ocupa `674970` bytes.
- **Renderers encontrados:**
  - `musicResponsiveListItemRenderer`: `14`.
  - `musicShelfRenderer`: `1`.
  - `musicCarouselShelfRenderer`: `1`.
  - `musicTwoRowItemRenderer`: `10` (en el carrusel «Lanzamientos para ti»).
  - Además: `musicResponsiveHeaderRenderer` (`1`).
- **Ruta a la lista principal de contenido:** `contents.twoColumnBrowseResultsRenderer.secondaryContents.sectionListRenderer.contents[0].musicShelfRenderer.contents[]`

Cabecera:
`H = contents.twoColumnBrowseResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.contents[0].musicResponsiveHeaderRenderer`

| Campo del modelo | Ruta relativa | Ejemplo / nota |
|---|---|---|
| Título del álbum | `H.title.runs[0].text` | `Discovery` |
| Tipo y año | `H.subtitle.runs[].text` | `Álbum` · `2001` (el año es el run numérico de 4 dígitos) |
| Artista | `H.straplineTextOne.runs[0].text` | `Daft Punk` |
| ID público del artista | `H.straplineTextOne.runs[0].navigationEndpoint.browseEndpoint.browseId` | `UCRr1xG_2WIDs18a6cIiCxeA` (`pageType = MUSIC_PAGE_TYPE_ARTIST`) |
| Número de pistas y duración | `H.secondSubtitle.runs[].text` | `14 canciones` · `1 hora y 1 minuto` |
| Miniatura / portada | `H.thumbnail.musicThumbnailRenderer.thumbnail.thumbnails[]` | `url`, `width`, `height`; la mayor es `544×544` |
| Descripción | `H.description.musicDescriptionShelfRenderer.description.runs[].text` | texto largo del álbum |
| ID de reproducción del álbum | `H.buttons[1].musicPlayButtonRenderer.playNavigationEndpoint.watchPlaylistEndpoint.playlistId` | `OLAK5uy_mz6eafmqdRHSaR4IwG0ll6J6rgv0_ZpGw` |

Pistas (cada elemento de `contents[]` es un `musicResponsiveListItemRenderer`):

| Campo del modelo | Ruta relativa | Ejemplo / nota |
|---|---|---|
| Título | `flexColumns[0].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text` | `One More Time` |
| ID de vídeo | `playlistItemData.videoId` | `FGBhQbmPwH8` |
| Duración | `fixedColumns[0].musicResponsiveListItemFixedColumnRenderer.text.runs[0].text` | `5:21` |
| Número de pista | `index.runs[0].text` | `1` (1-based) |
| Reproducciones | `flexColumns[2].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text` | `869 M reproducciones` |
| Artista | — | No viene por pista: `flexColumns[1].text` está vacío. Usar `H.straplineTextOne`. |
| Miniatura | — | No viene por pista (`thumbnail` ausente). Usar la portada de `H.thumbnail`. |

Carrusel secundario:
`contents.twoColumnBrowseResultsRenderer.secondaryContents.sectionListRenderer.contents[1].musicCarouselShelfRenderer`
- Título del carrusel: `header.musicCarouselShelfBasicHeaderRenderer.title.runs[0].text` (`Lanzamientos para ti`).
- Elementos: `contents[].musicTwoRowItemRenderer` con `title.runs[0].text`, `subtitle.runs[].text`, `thumbnailRenderer.musicThumbnailRenderer.thumbnail.thumbnails[]` y `navigationEndpoint.browseEndpoint` (`browseId`, `params`, `pageType = MUSIC_PAGE_TYPE_ALBUM`).

Paginación: no hay `continuations` ni token de continuación; la respuesta trae las 14 pistas.

## Browse de artista (`UCRr1xG_2WIDs18a6cIiCxeA`)

- **Fecha del sondeo:** 26 de diciembre de 2026.
- **Endpoint:** `POST https://music.youtube.com/youtubei/v1/browse?prettyPrint=false`
- **Cuerpo:** `{"browseId":"UCRr1xG_2WIDs18a6cIiCxeA"}` (canal público de Daft Punk).
- **Perfil de cliente usado:** `WEB_REMIX`, `clientVersion = 1.20261213.16.00`, `hl = es`, `gl = GT`.
- **Código HTTP:** `200`.
- **Tamaño de la respuesta:** `1962495` bytes (respuesta original, antes de sanitizar); `Fixtures/artist.json` ocupa `1696376` bytes.
- **Renderers encontrados:**
  - `musicResponsiveListItemRenderer`: `5`.
  - `musicShelfRenderer`: `1` («Canciones más escuchadas»).
  - `musicCarouselShelfRenderer`: `7`.
  - `musicTwoRowItemRenderer`: `70` (`10` por carrusel).
  - Además: `musicImmersiveHeaderRenderer` (`1`) y `musicDescriptionShelfRenderer` (`1`).
- **Ruta a la lista principal de contenido:** `contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.contents[0].musicShelfRenderer.contents[]`

Cabecera:
`H = header.musicImmersiveHeaderRenderer`

| Campo del modelo | Ruta relativa | Ejemplo / nota |
|---|---|---|
| Nombre del artista | `H.title.runs[0].text` | `Daft Punk` |
| Descripción | `H.description.runs[].text` | biografía del artista |
| Miniatura / banner | `H.thumbnail.musicThumbnailRenderer.thumbnail.thumbnails[]` | `url`, `width`, `height`; la mayor es `1080×450` |
| Oyentes mensuales | `H.monthlyListenerCount.runs[0].text` | `72,3 M usuarios mensuales` |
| Playlist de radio/mix | `H.playButton.navigationEndpoint.watchEndpoint.playlistId` | `RDAOni3jl65KF37F9JYsJM8DGg` |

Pestañas: solo `Música` (`contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.title`); `selected = true`.
La sección `contents[0]` es el `musicShelfRenderer` de canciones más escuchadas:
- Título de la sección: `contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.contents[0].musicShelfRenderer.title.runs[0].text` (`Canciones más escuchadas`).
- Enlace «Mostrar todo»: `...musicShelfRenderer.bottomEndpoint.browseEndpoint` (`browseId = VLOLAK5uy_lNVBcjNtiCwq-n95uoxJ-Gd4vsfMkyZNs`, `pageType = MUSIC_PAGE_TYPE_PLAYLIST`).

Pistas (cada elemento de `contents[]` es un `musicResponsiveListItemRenderer`):

| Campo del modelo | Ruta relativa | Ejemplo / nota |
|---|---|---|
| Título | `flexColumns[0].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text` | `Instant Crush (feat. Julian Casablancas)` |
| Artista(s) | `flexColumns[1].musicResponsiveListItemFlexColumnRenderer.text.runs[].text` | `Daft Punk` + separadores + `Julian Casablancas` |
| Reproducciones | `flexColumns[2].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text` | `1273 M reproducciones` |
| Álbum / metadato extra | `flexColumns[3].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text` | `Random Access Memories` |
| ID de vídeo | `playlistItemData.videoId` | `khnokW3Mw24` |
| Miniatura | `thumbnail.musicThumbnailRenderer.thumbnail.thumbnails[]` | `url`, `width`, `height` |
| Duración | — | No hay `fixedColumns` en estas pistas. |

Carruseles:
`S = contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.contents[1...7][]` (cada uno es `musicCarouselShelfRenderer`).
- Títulos en orden: `Álbumes`, `Singles y EPs`, `Vídeos`, `Actuaciones en directo`, `Destacado en`, `Listas de reproducción de Daft Punk`, `Puede que también te guste`.
- Título del carrusel: `header.musicCarouselShelfBasicHeaderRenderer.title.runs[0].text`.
- Botón «Más» cuando existe: `header.musicCarouselShelfBasicHeaderRenderer.moreContentButton.buttonRenderer.navigationEndpoint.browseEndpoint` (`browseId`, `params`, `pageType`).
- Elementos: `contents[].musicTwoRowItemRenderer` con:
  - Título: `title.runs[0].text`.
  - Subtítulo: `subtitle.runs[].text` (año, «Single • año», artistas o «Lista de reproducción • …»).
  - Miniatura: `thumbnailRenderer.musicThumbnailRenderer.thumbnail.thumbnails[]`.
  - Identificador/navegación: `navigationEndpoint.browseEndpoint.browseId` + `navigationEndpoint.browseEndpoint.browseEndpointContextSupportedConfigs.browseEndpointContextMusicConfig.pageType` (álbum/artista/playlist); en «Vídeos» y «Actuaciones en directo» es `navigationEndpoint.watchEndpoint.videoId` (y opcionalmente `playlistId`).
  - Relación de aspecto: `aspectRatio` (`MUSIC_TWO_ROW_ITEM_THUMBNAIL_ASPECT_RATIO_SQUARE` o `..._RECTANGLE_16_9`).

Descripción final: `contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.contents[8].musicDescriptionShelfRenderer.description.runs[].text`.

Paginación: no hay `continuations` ni token de continuación. Los carruseles usan `moreContentButton` con `browseEndpoint` para abrir la página completa.

## Browse de playlist (`VLRDCLAK5uy_n20FRYQXNt1p1wS55Nj2r14IouO5weaYU`)

- **Fecha del sondeo:** 26 de diciembre de 2026.
- **Endpoint:** `POST https://music.youtube.com/youtubei/v1/browse?prettyPrint=false`
- **Cuerpo:** `{"browseId":"VLRDCLAK5uy_n20FRYQXNt1p1wS55Nj2r14IouO5weaYU"}` (`VL` + `playlistId` público `RDCLAK5uy_n20FRYQXNt1p1wS55Nj2r14IouO5weaYU`, playlist «Presenting Daft Punk»).
- **Perfil de cliente usado:** `WEB_REMIX`, `clientVersion = 1.20261213.16.00`, `hl = es`, `gl = GT`.
- **Código HTTP:** `200`.
- **Tamaño de la respuesta:** `812995` bytes (respuesta original, antes de sanitizar); `Fixtures/playlist.json` ocupa `700968` bytes.
- **Renderers encontrados:**
  - `musicResponsiveListItemRenderer`: `25`.
  - `musicShelfRenderer`: `0`.
  - `musicCarouselShelfRenderer`: `0`.
  - `musicTwoRowItemRenderer`: `0`.
  - Además: `musicResponsiveHeaderRenderer` (`1`) y `musicPlaylistShelfRenderer` (`1`).
- **Ruta a la lista principal de contenido:** `contents.twoColumnBrowseResultsRenderer.secondaryContents.sectionListRenderer.contents[0].musicPlaylistShelfRenderer.contents[]`

Cabecera:
`H = contents.twoColumnBrowseResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.contents[0].musicResponsiveHeaderRenderer`

| Campo del modelo | Ruta relativa | Ejemplo / nota |
|---|---|---|
| Título de la playlist | `H.title.runs[0].text` | `Presenting Daft Punk` |
| Tipo y año | `H.subtitle.runs[].text` | `Lista de reproducción` · `2026` |
| Número de pistas y duración | `H.secondSubtitle.runs[].text` | `25 canciones` · `1 hora y 49 minutos` |
| Miniatura | `H.thumbnail.musicThumbnailRenderer.thumbnail.thumbnails[]` | `url`, `width`, `height`; la mayor es `544×544` |
| Descripción | `H.description.musicDescriptionShelfRenderer.description.runs[].text` | `Los hits más escuchados y sus temas esenciales.` |
| Propietario / canal | `H.facepile.avatarStackViewModel.text.content` | `YouTube Music` |
| ID de playlist en la respuesta | `contents.twoColumnBrowseResultsRenderer.secondaryContents.sectionListRenderer.contents[0].musicPlaylistShelfRenderer.playlistId` (también `targetId`) | `RDCLAK5uy_n20FRYQXNt1p1wS55Nj2r14IouO5weaYU`; en la petición se antepone `VL` |
| Reproducción desde el inicio | `H.buttons[1].musicPlayButtonRenderer.playNavigationEndpoint.watchEndpoint.videoId` y `.playlistId` | primer `videoId` + `RDCLAK5...` |

Pistas (cada elemento de `contents[]` es un `musicResponsiveListItemRenderer`):

| Campo del modelo | Ruta relativa | Ejemplo / nota |
|---|---|---|
| Título | `flexColumns[0].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text` | `Daft Punk - Da Funk (Official Audio)` |
| Artista | `flexColumns[1].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text` | `Daft Punk` |
| Duración | `fixedColumns[0].musicResponsiveListItemFixedColumnRenderer.text.runs[0].text` | `5:29` |
| ID de vídeo | `playlistItemData.videoId` | `PwILkY9gRrc` |
| ID de elemento en playlist | `playlistItemData.playlistSetVideoId` | `56B44F6D10557CC6` (opcional) |
| Miniatura | `thumbnail.musicThumbnailRenderer.thumbnail.thumbnails[]` | `url`, `width`, `height` (algunas son `400×225`) |

Nota: `flexColumns[2]` viene con `text` vacío en las 25 pistas. No hay `musicShelfRenderer` ni carruseles en esta respuesta.

Paginación:
- El token está en `contents.twoColumnBrowseResultsRenderer.secondaryContents.sectionListRenderer.continuations[0].nextContinuationData.continuation`.
- Para pedir la página siguiente: `POST /browse` con el mismo `context` y cuerpo `{"continuation":"<valor de continuation>"}` (pasar el valor tal cual, ya viene codificado con `%3D`).
- La respuesta trae 25 pistas y este token de continuación.

## Browse de inicio (`FEmusic_home`)

- **Fecha del sondeo:** 26 de diciembre de 2026.
- **Endpoint:** `POST https://music.youtube.com/youtubei/v1/browse?prettyPrint=false`
- **Cuerpo:** `{"browseId":"FEmusic_home"}`.
- **Perfil de cliente usado:** `WEB_REMIX`, `clientVersion = 1.20261213.16.00`, `hl = es`, `gl = GT`.
- **Código HTTP:** `200`.
- **Tamaño de la respuesta:** `1439766` bytes (respuesta original, antes de sanitizar); `Fixtures/home.json` ocupa `1210049` bytes.
- **Renderers encontrados:**
  - `musicResponsiveListItemRenderer`: `20` (en el carrusel «Mixes de canciones»).
  - `musicShelfRenderer`: `0`.
  - `musicCarouselShelfRenderer`: `2` («Mixes de canciones» y «Temas relajantes»).
  - `musicTwoRowItemRenderer`: `10` (en el carrusel «Temas relajantes»).
  - Además: `musicTastebuilderShelfRenderer` (`1`, sección de onboarding; no es contenido de catálogo).
- **Ruta a la lista principal de contenido:** `contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.contents[]`

Pestaña: `contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.title` = `Inicio`, `selected = true`, `endpoint.browseEndpoint.browseId = FEmusic_home`.

Secciones dentro de `contents[]`:
- `[0]` `musicCarouselShelfRenderer` «Mixes de canciones» (20 `musicResponsiveListItemRenderer`).
- `[1]` `musicCarouselShelfRenderer` «Temas relajantes» (10 `musicTwoRowItemRenderer`).
- `[2]` `musicTastebuilderShelfRenderer` (ignorable para catálogo).

Carruseles:
- Título: `contents[i].musicCarouselShelfRenderer.header.musicCarouselShelfBasicHeaderRenderer.title.runs[0].text`.
- Cabecera de la página: `contents.singleColumnBrowseResultsRenderer...sectionListRenderer.header.chipCloudRenderer.chips[]` (estados de ánimo como `Energía`).

Elementos de «Mixes de canciones» (`musicResponsiveListItemRenderer`):

| Campo del modelo | Ruta relativa | Ejemplo / nota |
|---|---|---|
| Título | `flexColumns[0].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text` | `Olimpo` |
| Artista y reproducciones | `flexColumns[1].musicResponsiveListItemFlexColumnRenderer.text.runs[].text` | `Neton Vega` + ` y ` + `Fuerza Regida` + ` • ` + `98 M reproducciones` |
| Álbum / metadato extra | `flexColumns[2].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text` | `Olimpo` |
| ID de vídeo | `playlistItemData.videoId` | `l26BnzGglFA` |
| Playlist/mix asociado | `overlay.musicItemThumbnailOverlayRenderer.content.musicPlayButtonRenderer.playNavigationEndpoint.watchEndpoint.playlistId` | `RDAMVMl26BnzGglFA` |
| Miniatura | `thumbnail.musicThumbnailRenderer.thumbnail.thumbnails[]` | `url`, `width`, `height` |
| Duración | — | No hay `fixedColumns` en estos elementos. |

Elementos de «Temas relajantes» (`musicTwoRowItemRenderer`):
- Título: `title.runs[0].text` (`Baladas Pop Latinas`).
- Subtítulo/artistas: `subtitle.runs[].text` (`Chayanne, Eros Ramazzotti, Ha*Ash, Camila`).
- Miniatura: `thumbnailRenderer.musicThumbnailRenderer.thumbnail.thumbnails[]`.
- Navegación: `navigationEndpoint.browseEndpoint.browseId` (`VLRDCLAK5uy_...`) + `pageType = MUSIC_PAGE_TYPE_PLAYLIST` (`params` opcional).

Paginación:
- El token está en `contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.continuations[0].nextContinuationData.continuation`.
- Para pedir la página siguiente: `POST /browse` con el mismo `context` y cuerpo `{"continuation":"<valor de continuation>"}` (pasar el valor tal cual).

## Sanitización de los cuatro fixtures nuevos

Se guardaron en `Tests/MusicphileCoreTests/Fixtures/{album,artist,playlist,home}.json` eliminando recursivamente:

- `responseContext`, `visitorData`, `trackingParams`, `clickTrackingParams` y `playbackTracking` (este último no aparecía en las respuestas `browse`).
- Cualquier clave que contenga `cookie`, `session`, `token`, `account` o `auth` (incluido `feedbackToken`).
- `channelId`, `channelIds`, `externalChannelId`, `ownerChannelId`, `userId` y `accountId`; también se elimina `browseId` si el endpoint es de tipo `MUSIC_PAGE_TYPE_USER_CHANNEL` (no apareció ninguno en estas cuatro respuestas).
- Se conservaron los `browseId` públicos de álbumes (`MPREb_...`), artistas (`UC...` con `pageType = MUSIC_PAGE_TYPE_ARTIST`) y playlists (`VL...`).
- Los query strings de URLs de imágenes (`i.ytimg.com`, `*.googleusercontent.com`, `*.ggpht.com`) se eliminaron; las URLs canónicas públicas de playlist conservan su `?list=...`.
- Comprobación: `grep -rniE "cookie|session|token|account|auth|visitorData|responseContext|trackingParams|clickTrackingParams|playbackTracking|feedbackToken|channelIds?|userId|accountId" album.json artist.json playlist.json home.json` no devuelve coincidencias.

## Inicio: mezclas vs. playlists (bloque 1)

En `Fixtures/home.json`, el carrusel «Mixes de canciones» (`contents[0].musicCarouselShelfRenderer`) está formado por 20 `musicResponsiveListItemRenderer`. Cada elemento:

- **NO tiene** `navigationEndpoint.browseEndpoint.browseId`.
- **NO tiene** `navigationEndpoint.watchEndpoint.playlistId`.
- **NO tiene** `navigationEndpoint.watchEndpoint.videoId`.
- Tiene `title` vacío (`""`).

Por tanto, **0 de 20 items** tienen un identificador utilizable. La sección «Mixes de canciones» se descarta por completo en `HomeParser` antes de construir el resultado: no se renderizan sus items, no hay enlace ni acción asociada.

> **Nota:** Los mixes de Inicio (`RDAMVM`, `RDTMAK`) no se reproducen desde InnerTube; se omiten.

El carrusel «Temas relajantes» (`contents[1]`) sí trae playlists reales con `navigationEndpoint.browseEndpoint.browseId` (`VLRDCLAK5uy_…`, `pageType = MUSIC_PAGE_TYPE_PLAYLIST`) y esas sí se abren como playlist.

## Top canciones de artista: «Ver todo» (bloque 3)

En `Fixtures/artist.json`, la sección `[0]` «Canciones más escuchadas» es un `musicShelfRenderer` con las canciones del artista. **No trae** `moreContentButton` ni ningún endpoint de paginación para «ver todas» las canciones. Por tanto no existe un `params` de «Ver todo» de canciones en el fixture; no se implementa paginación en esta tarea (`// TODO: paginación de canciones del artista`).

## Discografía de artista: «Ver todo» (bloque 2)

En `Fixtures/artist.json`, el estante «Álbumes» (`contents[1].musicCarouselShelfRenderer`) trae un botón «Más» en su cabecera:

- Ruta: `header.musicCarouselShelfBasicHeaderRenderer.moreContentButton.buttonRenderer.navigationEndpoint.browseEndpoint`.
- `browseId`: `MPADUCRr1xG_2WIDs18a6cIiCxeA`.
- `params`: `ggMIegYIARoCAQI%3D`.
- `pageType`: `MUSIC_PAGE_TYPE_ARTIST_DISCOGRAPHY`.

Ese `browseId` + `params` se envían a `POST /browse` para abrir la página completa de discografía del artista (método `InnerTubeClient.browseArtistAlbums(browseId:params:)`).

