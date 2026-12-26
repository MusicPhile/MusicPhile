# Errores y mensajes de usuario

## Modelo único

`Sources/MusicphileCore/Errors/MusicphileError.swift` define `MusicphileError`, un `enum` `Error`, `Sendable` y `Equatable`. Todos los fallos de red, InnerTube, parsing y reproducción se convierten a este tipo mediante `MusicphileError(from:query:)` / `MusicphileError.map(_:query:)`.

Los errores de red se registran con `os.Logger` (`subsystem = com.musicphile`, `category = errors`) incluyendo el caso y el código original. No se registran URLs completas, cookies ni cuerpos de respuesta.

## Casos y mensajes

| Caso | Origen / mapeo | `userMessage` |
|---|---|---|
| `networkUnavailable` | `URLError.notConnectedToInternet`, `networkConnectionLost`, `cannotFindHost`, `cannotConnectToHost`, `dnsLookupFailed`, `dataNotAllowed`, `internationalRoamingOff`, `callIsActive`, `secureConnectionFailed` | No hay conexión a internet. |
| `timeout` | `URLError.timedOut` | La conexión tardó demasiado. Inténtalo de nuevo. |
| `serviceUnavailable(statusCode:)` | HTTP 5xx (`InnerTubeError.http`) | El servicio de música no está disponible en este momento. Inténtalo más tarde. |
| `rateLimited` | HTTP 429 | YouTube Music está recibiendo demasiadas solicitudes. Inténtalo de nuevo en unos minutos. |
| `unexpectedResponse` | JSON inválido, error de API, HTTP distinto de 2xx/429/5xx, falta de estructura esperada, `InnerTubeError.noStreamingData` | No pudimos interpretar la respuesta del servicio de música. |
| `noResults(query:)` | Respuesta válida de búsqueda sin pistas | No encontramos resultados para «&lt;consulta&gt;». |
| `notPlayable(reason:)` | `playabilityStatus.status` distinto de `"OK"`; `reason` viene de la respuesta | YouTube no permite reproducir esta pista. |
| `noAudioStream` | No hay formatos `audio/mp4` utilizables (`InnerTubeError.noAudioFormat`) | No pudimos cargar el audio de esta pista. |
| `cipheredStream` | El formato solo trae `signatureCipher` | No pudimos cargar el audio de esta pista. |
| `playbackFailed` | `AVPlayerItem.failedToPlayToEndTimeNotification`, `status == .failed` o error de dominio `AVFoundationErrorDomain` | No pudimos reproducir esta pista. |

Ningún `userMessage` incluye códigos HTTP, nombres de tipos ni detalles técnicos. Todos terminan en punto.

## Separación parser / sin resultados

`SearchParser.searchResult(from:query:)` exige que la respuesta tenga la estructura esperada (`contents` como diccionario):

- Si la estructura es válida pero no hay pistas, lanza `MusicphileError.noResults(query:)`.
- Si falta la estructura esperada, lanza `MusicphileError.unexpectedResponse`.

Así un cambio de esquema del servicio no se presenta al usuario como una búsqueda sin resultados.

## Interfaz

`App/Views/StatusMessageView.swift` muestra icono, mensaje y, cuando corresponde, un botón de acción (`Reintentar` por defecto). Se usa en:

- **Búsqueda**: `SearchState` es un único enum con `idle`, `loading`, `loaded([Track])`, `empty(query)` y `failed(MusicphileError)`. Nunca se muestra una `List` vacía sin explicación. Si empieza una búsqueda nueva, se cancela la tarea anterior y su error de cancelación se ignora.
- **Estado sin conexión**: `failed(.networkUnavailable)` muestra «No hay conexión a internet.» con botón «Reintentar».
- **Sin resultados**: `empty(query)` muestra «No encontramos resultados para «consulta».» con botón «Reintentar».
- **Barra de reproducción**: mientras resuelve el stream se muestra «Cargando…». Si falla la resolución o AVPlayer, se muestra «Error: &lt;mensaje&gt;» con botón «Siguiente pista» para avanzar en la cola sin cerrarla. La cola y la lógica de reproducción no cambian; no hay avance ni reintento automático.
- **Pista no reproducible**: `notPlayable` conserva el `reason` en el error tipado, se registra en logs y la interfaz muestra «Error: YouTube no permite reproducir esta pista.» con opción de pasar a la siguiente pista.

## Pruebas

`Tests/MusicphileCoreTests/ErrorMappingTests.swift` cubre:

- Mapeo de `URLError` relevantes a `networkUnavailable` y `timeout`.
- Mapeo de todos los `InnerTubeError` existentes a los casos nuevos.
- Errores de AVFoundation a `playbackFailed`.
- Respuesta de búsqueda válida vacía → `noResults`; estructura inesperada → `unexpectedResponse`.
- `playabilityStatus` distinto de `OK` → `notPlayable(reason:)`.
- Mensajes no vacíos y terminados en punto, sin códigos HTTP.
- Cliente real con `URLProtocol` de prueba: error de red y HTTP 503/429.
