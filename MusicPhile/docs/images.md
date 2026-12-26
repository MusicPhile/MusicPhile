# Carga y caché de imágenes

## Componentes

- `Sources/MusicphileCore/Images/ImageCache.swift`: caché en memoria y en disco.
- `Sources/MusicphileCore/Images/ImageLoader.swift`: `actor ImageLoader` que resuelve imágenes en orden memoria → disco → red, deduplica descargas y propaga cancelaciones.
- `App/Views/CachedImage.swift`: vista SwiftUI usada por `SpikeView` en lugar de `AsyncImage`.

## Límites

- Memoria: `NSCache<NSURL, NSImage>` con `totalCostLimit = 30 MB` (`30 * 1024 * 1024` bytes) y `countLimit = 200`.
- El coste de cada entrada es `ancho × alto × 4` bytes de la imagen decodificada.
- La clave de memoria combina URL y tamaño de decodificación (`"\(url)#160"` o `"\(url)#600"`), para no mezclar miniaturas y portadas.
- Disco: carpeta `Caches/com.musicphile/images` con límite de `80 MB`.
- Nombre de archivo en disco: SHA-256 hexadecimal de la URL, sin guardar la URL completa.
- El disco almacena los bytes originales descargados; al leerlos se decodifican al tamaño pedido. Los logs (si existen) usan solo un hash corto de 8 caracteres.

## Tamaños de decodificación

- `CachedImage` recibe `url`, `size` (ancho y alto en puntos) y `cornerRadius`.
- Calcula `size × displayScale` y decodifica a ese tamaño real, con tope de **160 px** para miniaturas (hasta 160 pt) y **600 px** para portadas grandes. Así una miniatura de 44 pt en pantalla 2x se decodifica a 88 px, no a 160 px.
- La clave de memoria incluye ese tamaño real (`"\(url)#88"`), de modo que no se mezclan tamaños distintos.
- La decodificación usa `CGImageSourceCreateThumbnailAtIndex` con `kCGImageSourceThumbnailMaxPixelSize`, `kCGImageSourceCreateThumbnailFromImageAlways` y `kCGImageSourceCreateThumbnailWithTransform`, de modo que no se decodifica la imagen completa.
- `ImageLoader` limita cualquier `maxPixel` recibido al rango `1...600`.
- `CachedImage` usa `.task(id: url)` para cargar y cancelarse automáticamente al desaparecer o cambiar la URL. Mientras carga (o si `url` es `nil`) muestra un placeholder gris claro.

## Disco y LRU

- Al leer un archivo se actualiza su fecha de acceso (`contentAccessDate`).
- Al escribir, si el total supera `80 MB`, se ordenan los archivos por fecha de acceso ascendente y se eliminan los menos usados recientemente hasta quedar dentro del límite.
- `ImageLoader.scheduleStartupDiskCleanup()` lanza la limpieza al arrancar la app en un `Task.detached(priority: .utility)`, nunca en el hilo principal. Se invoca desde `MusicPhileApp.init`.
- No hay timers ni polling: la limpieza ocurre solo al arrancar y al superar el límite de escritura.

## Red, deduplicación y cancelación

- Las descargas usan `URLSession` compartido (inyectable en pruebas) con una sola petición por URL y sin reintentos automáticos. Un error o respuesta no 2xx devuelve `nil`.
- `ImageLoader` mantiene un diccionario de descargas en curso por URL. Varias vistas que piden la misma imagen comparten la misma tarea de red.
- Cada petición registra un `waiter`; si una vista cancela su tarea, se elimina su waiter. Solo se cancela la descarga subyacente cuando no queda ningún otro waiter, y entonces se cancela la `URLSession` real.
- Un `URLProtocol` de prueba (`CountingURLProtocol`) verifica que dos peticiones simultáneas generan una sola descarga y que cancelar la única petición llama a `stopLoading`.

## Verificación de memoria y CPU

- Ejecutar la app desde Xcode con Instruments (`Time Profiler` y `Allocations`) o medir RSS con `ps -o pid,etime,rss,%cpu,time -p <pid>`, buscando la app `MusicPhile`.
- Para medir el efecto de las búsquedas: anotar RSS tras la primera búsqueda (con miniaturas visibles), repetir 20 búsquedas con términos distintos y comparar. El objetivo es un crecimiento menor de `15 MB`; la caché de memoria está acotada a `30 MB` y la de disco a `80 MB`.
- Para comprobar que se evita una nueva descarga, el test `testLoadingSecondTimeUsesCacheWithoutNetworkRequest` y los logs de red/`URLProtocol` muestran una sola petición para la misma URL.
- En reproducción continua, medir RSS con `ps` o Instruments; el cargador de imágenes no ejecuta timers ni trabajo periódico y libera las tareas al desaparecer las vistas.
