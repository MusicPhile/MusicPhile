# AGENTS.md: Musicphile (cliente nativo de YouTube Music para macOS)

## Proyecto
- Cliente nativo de YouTube Music para macOS en Swift y SwiftUI.
- Estilo visual inspirado en Apple Music.
- Prioridades en orden: bajo consumo de RAM y CPU, rapidez, reproductor simple (solo reproducir música).
- Plataforma objetivo inicial: macOS 15.6 (Sequoia) o superior. Sin compatibilidad con macOS Monterey. iOS y Android vienen después; no escribir código para ellas todavía.
- Referencias: BitChord PC (GPL-3.0, solo leer como referencia, no copiar código) y Kaset (Swift nativo, MIT).

## Idioma
- Comentarios, nombres de commits y respuestas en español.
- Nombres de tipos, funciones y variables en inglés.

## Arquitectura
- Separar en capas: `Playback` (motor de reproducción), `Network` (cliente de YouTube Music), `Models`, `Views`.
- El motor de reproducción es un servicio independiente de las vistas. Las vistas solo leen estado y envían acciones.
- Una sola fuente de verdad para el estado de reproducción (canción actual, posición, cola, isPlaying). No duplicar propiedades.
- Usar `@Observable` (macOS 14+). No usar `ObservableObject` en código nuevo.

## Concurrencia
- Marcar con `@MainActor` todo lo que toque UI o estado observable.
- Usar `async/await` y `Task`. No usar `DispatchQueue.main.async` en código nuevo.
- Cancelar tareas al cambiar de canción o salir de una vista.
- No usar `@unchecked Sendable` sin comentario que justifique por qué es seguro.

## Rendimiento (prioridad alta)
- No cargar listas completas en memoria; usar `LazyVStack` y paginación.
- Caché de imágenes con límite explícito (50 MB) y descarga solo de miniaturas visibles.
- Progreso de reproducción con el observador periódico de `AVPlayer` a intervalo de 0.5 s o más. Nada de timers de alta frecuencia.
- Sin polling de red en segundo plano.
- Antes de cerrar una tarea que toque reproducción o caché, indicar cómo verificar memoria y CPU (Instruments).

## Seguridad y legal
- Credenciales y tokens solo en el Llavero (Keychain). Nunca en `UserDefaults`, archivos ni código.
- Solo reproducción por streaming. No descargar, guardar ni exportar audio.
- No hardcodear claves de API ni cookies en el código.

## Estilo de código
- Prohibido `!` (force unwrap) y `try!` fuera de pruebas.
- Errores tipados (`enum` con `Error`) y mostrados al usuario. No usar `print` como manejo de errores.
- Comentarios solo cuando el "por qué" no es obvio.

## Economía de tokens (obligatorio)
- Listar antes de leer (`ls`, `wc -l`). Leer solo lo que la tarea necesita y por rango de líneas (`sed -n '40,120p'`).
- No leer `DerivedData`, `build/`, `.build/`, `.git/`, dependencias ni archivos generados.
- Una tarea por sesión. Si la tarea parece grande, proponer un plan de 3 a 5 pasos con los archivos que cambiará y esperar confirmación.
- Máximo dos intentos para arreglar un mismo error. Después, parar, explicar qué se intentó y pedir decisión.
- No volver a leer un archivo ya leído en la sesión, salvo que haya cambiado.
- Ediciones puntuales. No reescribir archivos completos para cambiar pocas líneas.
- Antes de búsquedas web, análisis de muchos archivos o tareas largas, pedir permiso con una estimación de qué se va a leer.
- Respuestas cortas: lista de cambios (archivo, qué cambió, por qué). No repetir código que ya está guardado.
- Si la sesión se alarga, resumir el estado en `NOTAS.md` y sugerir abrir una sesión nueva que lea solo ese resumen.

## Flujo de trabajo
- Antes de escribir código, explicar en tres líneas el plan.
- Cambios pequeños y enfocados.
- No inventar APIs. Si no está seguro de que una API existe en macOS 14, decirlo y no usarla.
- Antes de dar una tarea por terminada, compilar y correr las pruebas.

## Comandos
- Build: `xcodebuild -scheme Musicphile -destination 'platform=macOS' build` (ajustar si el esquema tiene otro nombre)
- Pruebas: `xcodebuild -scheme Musicphile -destination 'platform=macOS' test`
- Lint: `swiftlint` (si está instalado)
