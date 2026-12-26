# Integración con el Centro de control y teclas multimedia

## Archivos

- `Sources/MusicphileCore/System/NowPlayingController.swift`: estados (`PlaybackState`), constructor puro de `nowPlayingInfo` (`NowPlayingInfoBuilder`), comandos remotos, portada y actualización de `MPNowPlayingInfoCenter`.
- `Sources/MusicphileCore/PlaybackService.swift`: estados `playing`, `paused`, `idle`, `failed`; métodos `play()`, `pause()`, `togglePlayPause()`, `seek(to:)`, `next()` y `previous()`; notificación explícita mediante `nowPlayingController?.update(state:...)`.
- `MusicPhileApp.swift`: crea `NowPlayingController(playback:)` y lo asigna a `PlaybackService.nowPlayingController`, de modo que el controlador viva mientras viva el servicio de reproducción.
- `Tests/MusicphileCoreTests/NowPlayingTests.swift`: pruebas puras del diccionario y del estado.

## Diccionario Now Playing

`NowPlayingInfoBuilder.makeNowPlayingInfo(track:state:position:duration:artwork:)` construye el diccionario completo con:

- `MPMediaItemPropertyTitle`
- `MPMediaItemPropertyArtist`
- `MPMediaItemPropertyPlaybackDuration`
- `MPNowPlayingInfoPropertyElapsedPlaybackTime`
- `MPNowPlayingInfoPropertyPlaybackRate` (`1.0` en `playing`, `0.0` en `paused`)
- `MPMediaItemPropertyArtwork` cuando la portada ya está disponible

En `idle` y `failed` el constructor devuelve un diccionario vacío; el controlador pone `MPNowPlayingInfoCenter.default().nowPlayingInfo` a `nil` y `playbackState = .stopped`. En `playing` y `paused` establece `playbackState` a `.playing` y `.paused` respectivamente; en macOS este valor es obligatorio para que el Centro de control y las teclas multimedia traten la app como reproductor activo.

Al cambiar de pista se reemplaza el diccionario completo y se cancela la descarga de portada anterior. Al pausar, reanudar o hacer seek se actualizan solo `MPNowPlayingInfoPropertyElapsedPlaybackTime` y `MPNowPlayingInfoPropertyPlaybackRate` mediante `makePositionUpdate(state:position:)`. No hay timers ni actualizaciones por frame: macOS calcula el avance con `playbackRate` y la última posición conocida.

La duración se obtiene una vez del asset de audio y, cuando llega, se actualiza solo la clave de duración sin tocar la posición.

## Portada

- Descarga con `URLSession` desde `thumbnailURL` una vez por pista.
- Decodifica con ImageIO (`CGImageSourceCreateThumbnailAtIndex`) y reduce manteniendo proporción a un máximo de 600 × 600 px. El bitmap reducido se genera de forma anticipada, fuera del callback de `MPMediaItemArtwork`.
- Crea `MPMediaItemArtwork` y actualiza solo `MPMediaItemPropertyArtwork`.
- Si falla la descarga o la decodificación, continúa sin portada.
- No escribe en disco y solo conserva la imagen de la pista actual.
- La `Task` de descarga se cancela al cambiar de pista o limpiar el estado.

## Comandos del Centro de control

### Soportados (`isEnabled = true` y `addTarget`)

| Comando | Acción |
| --- | --- |
| `playCommand` | `PlaybackService.play()` |
| `pauseCommand` | `PlaybackService.pause()` |
| `togglePlayPauseCommand` | `PlaybackService.togglePlayPause()` |
| `nextTrackCommand` | `PlaybackService.next()` |
| `previousTrackCommand` | `PlaybackService.previous()` |
| `changePlaybackPositionCommand` | `PlaybackService.seek(to:)` usando `MPChangePlaybackPositionCommandEvent.positionTime` |

### No soportados (`isEnabled = false`)

No aparecen en el Centro de control:

- `stopCommand`
- `enableLanguageOptionCommand`
- `disableLanguageOptionCommand`
- `changePlaybackRateCommand`
- `changeRepeatModeCommand`
- `changeShuffleModeCommand`
- `skipForwardCommand` / `skipBackwardCommand` (saltos de 15 s)
- `seekForwardCommand` / `seekBackwardCommand`
- `ratingCommand`
- `likeCommand`
- `dislikeCommand`
- `bookmarkCommand`

## Ventana cerrada

La app usa el ciclo de vida `SwiftUI.App` con `WindowGroup` y no implementa `applicationShouldTerminateAfterLastWindowClosed`. Cerrar la última ventana no termina el proceso; `PlaybackService`, `NowPlayingController` y los handlers de `MPRemoteCommandCenter` siguen retenidos mientras la app continúa en el menú y en el Centro de control. Los handlers usan `Task { @MainActor in ... }`, por lo que responden aunque la vista no esté montada.

## Verificación

- `cd MusicPhile && swift test`
- `xcodebuild -project MusicPhile.xcodeproj -scheme MusicPhile -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`
- Medición de rendimiento en reproducción continua: ver `docs/performance.md`.
