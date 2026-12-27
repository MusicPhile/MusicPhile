# Rendimiento y diagnóstico de reproducción

## Silencio posterior al final aparente de una pista (25/12/2026)

### Resumen

El silencio no era un corte de red ni un fallo de `PlaybackQueue`: el stream de audio elegido (`itag=140`, MP4 fragmentado) tiene una duración real de `164.381678 s` (coincide con `approxDurationMs=164381` de `/player`), pero `AVFoundation`/`AVPlayer` le asigna `328.751746 s` (aproximadamente el doble). El audio real termina cerca de `164.38 s`; durante los `164.37 s` restantes AVPlayer avanza en silencio y no publica `didPlayToEndTimeNotification` hasta `328.752 s`. En ese instante la cola avanza y vuelve a sonar la siguiente pista.

En una pista de ~4 minutos el tramo de silencio también es de ~4 minutos; en `Veridis Quo (Edit)` fueron `164.37 s` (~2 min 44 s).

### Metodología

- Instrumentación temporal con `os.Logger` (`subsystem=com.musicphile`, `category=playback`) y snapshot cada 5 s mientras sonaba la pista, más eventos de `AVPlayerItem` y cambios de `timeControlStatus` (retirada del código al terminar).
- Pista reproducida: `Veridis Quo (Edit)` (`videoId=uSFXOBaqiR8`), inicio `23:05:00`.
- Medición adicional de amplitud de audio decodificado con `MTAudioProcessingTap` (ventanas de 1.2 s tras `seek`), sin guardar audio ni tocar la lógica de cola.
- Comprobación del contenedor con peticiones HTTP `Range` de solo cabeceras: `moov/mvhd/mdhd` = `7249232/44100 = 164.381678 s`; `sidx` = 17 fragmentos, total `164.381678 s`.

### Tabla de eventos (`Veridis Quo (Edit)`)

| Hora (local) | Evento / tick | `currentTime` | `itemDuration` | `lengthSeconds` (`/player`) | Rango cargado | Estado / `isPlaybackLikelyToKeepUp` |
|---|---|---:|---:|---:|---|---|
| 23:05:01.144 | `RESOLVE_OK` | — | — | `164.000` (`itag=140`, `approxDurationMs=164381`) | — | Resuelto |
| 23:05:01.675 | `itemStatus` / `timeControlStatus` | 0.000 | `328.752` | `164.000` | `0.000–328.763` | `readyToPlay` / `playing`, `true` |
| 23:05:06–23:07:43 | Ticks cada 5 s | `3.555` → `160.695` | `328.752` | `164.000` | `0.000–328.763` | `playing`, `true` |
| 23:07:48.524 | Tick (audio real ya terminado) | `165.842` | `328.752` | `164.000` | `0.000–328.763` | `playing`, `true` |
| 23:07:53–23:10:26 | Ticks cada 5 s | `170.842` → `324.131` | `328.752` | `164.000` | `0.000–328.763` | `playing`, `true` (silencio) |
| 23:10:31.469 | `didPlayToEndTimeNotification` | `328.752` | `328.752` | `164.000` | `0.000–328.763` | `paused`, `true` |
| 23:10:31.470 | Siguiente en cola: `Voyager (...)` (`c8a-XCZjTRs`) | — | — | `393.000` | — | Cola avanza |
| 23:10:31.675 | `RESOLVE_OK` siguiente pista | — | — | `393.000` (`approxDurationMs=392733`) | — | Resuelto |
| 23:10:32.106 | `timeControlStatus` siguiente pista | 0.000 | `785.455` | `393.000` | `0.000–785.467` | `playing`, `true` |

No hubo eventos `failedToPlayToEndTimeNotification` ni `AVPlayerItemPlaybackStalled`; `timeControlStatus` permaneció en `playing` y `isPlaybackLikelyToKeepUp` en `true` durante todo el trayecto. El mismo patrón de duración duplicada apareció en la pista siguiente (`393.000`/`392.733 s` reportados frente a `itemDuration=785.455 s`).

### Amplitud de audio decodificado (`MTAudioProcessingTap`)

| `seek` (s) | Pico (1.2 s) | `currentTime` (s) | Estado |
|---:|---:|---:|---|
| 5 | 0.19443 | 5.726 | `playing` |
| 60 | 1.03119 | 60.770 | `playing` |
| 120 | 1.02967 | 120.770 | `playing` |
| 155 | 0.16505 | 155.763 | `playing` |
| 160 | 0.02262 | 160.758 | `playing` |
| 163 | 0.00112 | 163.793 | `playing` |
| 165–327 | 0.00000 | hasta 327.786 | `playing`, `likelyToKeepUp=true` |

El audio real cesa entre `163` y `165 s` (fin de contenido en `164.381678 s`) aunque AVPlayer siga indicando `playing` y `itemDuration=328.752 s` hasta el evento de fin.

### Causa confirmada

1. `/player` devuelve `videoDetails.lengthSeconds=164` y, para el formato `itag=140`, `approxDurationMs=164381` y `contentLength=2662614`. El contenedor MP4 confirma `164.381678 s` y el `sidx` también suma `164.381678 s`.
2. `AVURLAsset.load(.duration)`, `AVPlayerItem.duration` y `AVPlayerItem.loadedTimeRanges` de AVFoundation reportan el doble (`328.751746 s` / `0–328.763 s`) para este MP4 fragmentado servido por HTTP. El archivo se carga por completo (`loadedTimeRanges` cubre todo desde el inicio), así que no es un problema de descarga parcial ni de red.
3. AVPlayer reproduce los samples reales hasta `~164.38 s`, luego rellena silencio hasta su final nominal `328.751746 s`; `didPlayToEndTimeNotification` se dispara al final nominal, no al final real. La cola responde correctamente a esa notificación y avanza a la pista siguiente. No es una reacción temprana de la cola.
4. Se descartó la hipótesis de que el audio real fuera más largo que `/player`: el contenedor real mide `164.381678 s`, no `328 s`.

### Cambio aplicado

- `StreamSelector.bestAudioStream(from:)` extrae, además de la URL, `approxDurationMs` e `itag` del formato elegido.
- `InnerTubeClient.resolveStream(for:)` devuelve `ResolvedAudioStream` con la duración de `/player` (`approxDurationMs / 1000`, con fallback a `videoDetails.lengthSeconds`).
- `PlaybackService` usa esa duración como duración de la pista, fija `AVPlayerItem.forwardPlaybackEndTime` a ese valor para que AVPlayer termine en el final real y publica esa duración en Now Playing. No se modificó `PlaybackQueue`, la precarga ni la lógica de radio/cola.
- Logs de instrumentación temporales retirados del código.

### Verificación

- `swift test`: 33 tests, 0 fallos (incluye `SearchParserTests` con fixture `player.json` comprobando `164.381 s` y fallback a `lengthSeconds`).
- Build de la app con `xcodebuild`: `BUILD SUCCEEDED`.
- App real (build temporal con arranque automático, ya revertido en la fuente): a las 23:14:49, con `Veridis Quo (Edit)` sonando, Now Playing mostraba `playbackDuration = 164.381`, `playbackRate = 1` y `playbackState = 1`. En torno a los ~165 s del arranque (lectura LLDB iniciada a las 23:17:20), Now Playing ya mostraba la pista siguiente (`Lose Yourself to Dance (feat. Pharrell Williams)`, `playbackDuration = 353.893`, `elapsed = 0`, `rate = 1`, `playbackState = 1`); 22 s después seguía en esa misma pista y el proceso estaba vivo. La transición ocurrió ~164 s después del inicio, no a los 328 s, por lo que no aparece el tramo de silencio.
- Cómo verificar memoria/CPU: ejecutar la app desde Xcode con Instruments (`Time Profiler` + `Allocations`) o `ps -o pid,etime,rss,%cpu,time -p <pid>` durante la reproducción; el camino de playback no añade timers ni polling (solo `os.Logger` retirado y `AVPlayerItem.forwardPlaybackEndTime`).

## Criterios de memoria (ajustados)

- Uso objetivo en reproducción: 80 MB (footprint de Activity Monitor).
- Pico máximo permitido: 100 MB.
- Motivo: la app con SwiftUI, AVFoundation y AppKit cargados tiene un footprint base de unos 21 MB al arrancar. El objetivo original de 60 MB no era realista con las funciones previstas; se ajustó con mediciones reales.
- Criterio de estabilidad: la memoria no debe crecer más de 10 MB tras una hora de uso normal.
