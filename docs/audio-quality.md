# Calidad de audio y volumen

## Control de volumen de la app

El control de volumen de `BottomPlayerBar` mueve `AVPlayer.volume` (rango 0 a 1)
a través de `PlaybackService.setVolume(_:)`. El último valor se guarda en
`UserDefaults` bajo la clave `playbackVolume` y se restaura al arrancar.

### Limitación en macOS

En macOS, una app no controla el volumen maestro del sistema desde `AVPlayer`.
`AVPlayer.volume` regula solo el volumen de esta app, dentro del volumen del
sistema. Por eso el control no puede sincronizarse con el volumen del sistema
sin usar CoreAudio.

Esta versión no lee el volumen del sistema: el icono de la barra
(`speaker.slash`, `speaker.wave.1`, `speaker.wave.2`, `speaker.wave.3`)
refleja únicamente el nivel de volumen de la app.

// TODO: sincronizar con el volumen del sistema vía CoreAudio (opcional)
