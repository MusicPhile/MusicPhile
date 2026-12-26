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
