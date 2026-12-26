# Reglas de la cola de reproducción

## Modelo

- `QueueEntry` (`Sources/MusicphileCore/Queue/QueueEntry.swift`): `id: UUID`, `track: Track`, `section: QueueSection` y `originalIndex: Int`. El `UUID` es la identidad de la entrada, por lo que una misma canción puede aparecer varias veces como entradas distintas.
- `PlaybackQueue` (`Sources/MusicphileCore/Queue/PlaybackQueue.swift`): `entries`, `currentIndex`, `isShuffled` y `repeatMode`. Es la única fuente de verdad; no se mantienen listas duplicadas de pistas.
- `QueueSection`: `context`, `user`, `autoplay`.
- `QueueRepeatMode`: `off`, `all`, `one`.
- Sin SwiftUI ni AVFoundation en la cola: es lógica pura y `Sendable`.

## Reglas

1. **Contexto desde una pista intermedia:** `startContext(_:startingAt:)` conserva todas las pistas del contexto, incluidas las anteriores a la seleccionada, y deja `currentIndex` en esa pista para poder volver atrás.
2. **Reproducir a continuación:** `playNext(_:)` inserta al inicio de la sección `user`.
3. **Añadir a la cola:** `addToQueue(_:)` inserta al final de la sección `user`.
4. **Orden de secciones:** siempre `context`, después `user`, después `autoplay`.
5. **Cambio de contexto:** `startContext(_:startingAt:)` reemplaza el contexto y limpia el autoplay anterior, pero conserva la sección `user`.
6. **Saltar a autoplay:** `selectEntry(at:)` o `selectEntry(id:)` sobre una entrada `autoplay` la convierte en el nuevo `context` (única entrada de contexto) y descarta las demás entradas de `autoplay`; `user` se conserva.
7. **Shuffle:** `toggleShuffle()`, `setShuffle(_:)` o asignar `isShuffled` reordena únicamente `context` y `autoplay` por separado. `user` nunca se mezcla ni cambia de orden. La entrada actual sigue siendo la misma entrada (se actualiza `currentIndex`).
8. **Desactivar shuffle:** restaura `context` y `autoplay` ordenando por `originalIndex`. `user` permanece igual.
9. **Avance y repetición:** `next()` con `.one` devuelve la misma entrada; con `.all` vuelve al inicio al terminar; con `.off` devuelve `nil` al final sin mover `currentIndex`. `previous()` retrocede una entrada y con `.all` envuelve al final.
10. **Anterior en reproducción:** la cola solo expone `previous()`. `PlaybackService.previous()` decide con `previousAction(currentTime:)`: dentro de los primeros 3 segundos (incluido 3.0) vuelve a la pista anterior; después reinicia la pista actual con `seek(to: .zero)`.

## Integración en `PlaybackService`

- `PlaybackService` es el único que toca `AVPlayer` y mantiene `queue` como estado observable. `nowPlaying` se deriva de `queue.currentEntry?.track`.
- `play(_:in:)` y `play(_:startingAt:)` inician contexto; `playEntry(_:)` reproduce una entrada de la cola.
- La notificación `AVPlayerItem.didPlayToEndTimeNotification` dispara `queue.next()` y reproduce la siguiente entrada. No hay timers.
- Al iniciar una pista, si quedan menos de 2 entradas después de `currentIndex`, se solicita `InnerTubeClient.radio(for:)` (`POST /youtubei/v1/next` con `playlistId = RDAMVM<videoId>`) y el resultado se añade a `autoplay`.
- Al cambiar de contexto o de pista se invalida la generación de la petición de radio y se cancela la `Task` pendiente. La resolución de URL de audio también cancela la petición anterior.
- `SpikeView` muestra la cola en una `List`, resalta la entrada actual, permite reproducir cualquier fila y ofrece Anterior, Siguiente, Shuffle y Repetir. El menú contextual de cada resultado de búsqueda permite “Reproducir a continuación” o “Añadir a la cola”.

## Verificación

- Pruebas: `cd MusicPhile && swift test` (incluye `Tests/MusicphileCoreTests/PlaybackQueueTests.swift` con una prueba por regla).
- Compilación de la app: `xcodebuild -project MusicPhile.xcodeproj -scheme MusicPhile -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`.
- Memoria y CPU (Instruments): perfil `Time Profiler` y `Allocations` durante búsqueda, reproducción, salto entre pistas y precarga de radio. Comprobar que el uso de memoria se mantiene estable al avanzar varias pistas (la cola conserva una sola lista de entradas), que no hay crecimiento continuo de tareas pendientes al cambiar de contexto y que el hilo principal permanece ocioso entre eventos (sin timers de polling).
