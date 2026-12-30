# Compatibilidad con macOS

## Versiones objetivo

- **Mínimo soportado:** macOS 15 Sequoia 15.6. La app no es compatible con macOS Monterey ni con versiones anteriores a 15.6.
- **Arquitectura:** builds para Intel (x86_64); Apple Silicon (arm64) aún no se ha probado oficialmente.
- **Sin Liquid Glass:** la app no depende de `glassEffect` y usa materiales nativos (`regularMaterial`).

## Notas de implementación

- Navegación principal con `NavigationSplitView` y `NavigationStack`.
- Panel de cola mediante `.inspector(isPresented:)` (disponible desde macOS 14+).
- Estado observable con la API moderna de SwiftUI y Combine para servicios que exponen `ObservableObject`.

## Lista de prueba manual

- [ ] Abrir la app en macOS 15.6.
- [ ] Buscar canciones, álbumes, artistas y playlists.
- [ ] Abrir un álbum.
- [ ] Abrir un artista (y sus vistas de «Top canciones» y «Álbumes»).
- [ ] Abrir una playlist.
- [ ] Reproducir una pista.
- [ ] Pausar y reanudar.
- [ ] Cambiar de pista (anterior y siguiente).
- [ ] Usar la barra de progreso (seek).
- [ ] Abrir y cerrar la cola.
- [ ] Verificar el Centro de control y teclas multimedia.
