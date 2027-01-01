# MP4Flow

[English](../../README.md) · [简体中文](README.zh-CN.md) · [Français](README.fr.md) · [Русский](README.ru.md) · [Español](README.es.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

<p align="center"><img src="../promotion/mp4flow-overview-es.webp" width="790" alt="MP4Flow — Convierte a MP4. Edita con facilidad. Convierte por lotes, corta, recorta y une vídeos."></p>

**Un editor y conversor de video ligero y fácil de usar para macOS.** Gratis, de código abierto y local. La reproducción compatible puede instalarse cuando sea necesaria; la conversión puede requerir FFmpeg y ffprobe instalados localmente.

[**Descargar para Mac**](https://github.com/ixiehao/MP4Flow/releases/latest) · [Sitio oficial](https://ixiehao.github.io/MP4Flow/es/) · [Informar de un problema](https://github.com/ixiehao/MP4Flow/issues/new/choose)

**Requisitos:** macOS 13+ · Mac con Apple Silicon o Intel · FFmpeg y ffprobe (instalación abajo).

<img src="../../website/assets/screens/mp4flow-v150-queue-es-1120.webp" alt="MP4Flow en español con fragmentos de Tears of Steel en la cola de conversión" width="790" />

## Funciones principales

| Función | Para qué sirve |
| --- | --- |
| **Conversión inteligente** | Convierte un video o varios a la vez. Copia sin recodificar cuando sea posible y usa aceleración por hardware si está disponible. |
| **Unir clips** | Une clips sin editar en el orden de la cola. Unión directa si son compatibles, o con recodificación para igualar formatos. |
| **Ajustes de exportación** | Fija un tamaño objetivo, elige pistas de audio y conserva o incrusta subtítulos de texto. |
| **Recuperar la cola** | Guarda la cola y los ajustes. Al volver a abrir, reinicia las tareas pendientes. |
| **Cortar** | Abre **Cortar → Varios tramos**. Divide un video en varios tramos. Previsualiza, elimina o restaura cada tramo y exporta los que conserves en un solo MP4. Usa la rueda del ratón o el trackpad sobre la vista previa para cambiar la posición. Mantén pulsada la tecla Option para afinarla. |
| **Recortar** | Arrastra el marco o introduce las dimensiones para quitar bordes. |
| **Girar** | Gira el video 90° o 180° manteniendo sus proporciones. |
| **Corregir proporción** | Corrige imágenes estiradas con vista previa en tiempo real y proporciones predefinidas o personalizadas. |
| **Aclarar imagen** | Ajusta el brillo y aclara las sombras con suavidad. Mira el resultado mientras editas. |
| **Reducir ruido** | Reduce el grano en escenas oscuras. Activa una reducción ligera de ruido cuando la necesites. |

[NextFramePlayer](https://github.com/ixiehao/NextFramePlayer) es un reproductor de video nativo para macOS con navegación precisa por fotogramas. Su NextFramePlayerKit 0.3.1 proporciona la vista previa de corte de MP4Flow.

En la cola, abre **Editar video** para recortar o corregir la proporción. El brillo y el ruido se ajustan en **Ajustes de imagen**. Pulsa **Aplicar** y luego **Iniciar** para exportar.

Los ajustes de imagen requieren recodificar y no admiten HDR. La reducción de ruido está desactivada por defecto y puede suavizar los detalles.

También puedes cambiar la resolución de salida. Todo el procesamiento de video se hace en tu Mac.

## Descargar e instalar

1. **Instala la app.** [última versión](https://github.com/ixiehao/MP4Flow/releases/latest). Abre el DMG correspondiente a tu Mac y arrastra la app a Aplicaciones. Ambas versiones tienen firma Developer ID y notarización de Apple. Intel se probó con Rosetta; quedan pendientes las pruebas en hardware Intel y macOS anteriores compatibles.

El motor opcional usa FFmpeg y libmpv bajo LGPL 2.1 o posterior. Cada app incluye las licencias y las instrucciones de sustitución; el código fuente correspondiente, los parches y las herramientas de compilación están disponibles por separado en la misma versión. [Código fuente y herramientas de compilación](https://github.com/ixiehao/MP4Flow/releases/latest).

Cuando lo necesites, instala el motor compatible desde el menú Ayuda o el editor de recorte.

2. **Configura FFmpeg y ffprobe.** Abre MP4Flow y elige «Ayuda → Comprobar dependencias…» en la barra de menús.

   - **¿Ya tienes Homebrew?** Si faltan las herramientas, pulsa «Instalar dependencias».
   - **¿No tienes Homebrew?** Sigue las instrucciones oficiales y completa los «Next steps» si aparecen. Vuelve a MP4Flow y pulsa «Instalar dependencias». [Abrir Homebrew](https://brew.sh/)

   MP4Flow vuelve a comprobar FFmpeg y ffprobe automáticamente. Cuando ambos estén listos, puedes empezar a convertir. [Requisitos de Homebrew](https://docs.brew.sh/Installation#macos-requirements)

3. **Convierte tu primer video.** Añádelo a MP4Flow, mantén **Conversión inteligente**, elige la calidad y pulsa **Iniciar**.

Por defecto, el resultado se guarda junto al original sin sobrescribir archivos existentes. Pulsa **Abrir carpeta** para encontrarlo. Cambia el idioma desde **Idioma** en la barra de menús del Mac o elige **Seguir el sistema**.

## Funciones en imágenes

| **Cortar** | **Recortar** |
| :---: | :---: |
| <img src="../../website/assets/screens/mp4flow-v162-trim-es-840.webp" alt="Cortar — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-crop-es-840.webp" alt="Recortar — MP4Flow · Tears of Steel" width="405" /> |
| **Corregir proporción** | **Brillo y reducción de ruido** |
| <img src="../../website/assets/screens/mp4flow-v150-aspect-es-840.webp" alt="Corregir proporción — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-adjust-es-840.webp" alt="Brillo y reducción de ruido — MP4Flow · Tears of Steel" width="405" /> |

**Ajustes de exportación**

<img src="../../website/assets/screens/mp4flow-v161-export-es-960.webp" alt="Ajustes de exportación — MP4Flow" width="620" />

Video de ejemplo: [Tears of Steel](https://mango.blender.org/) · (CC) Blender Foundation | mango.blender.org · [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Fragmentos editados; capturas recortadas y redimensionadas. [Créditos](../MEDIA-CREDITS.md).

## ¿Necesitas ayuda?

- **¿No encuentra FFmpeg o ffprobe?** Tras instalarlos, abre **Diagnóstico → Comprobar de nuevo**. MP4Flow no incluye estas herramientas.
- Firma Developer ID y notarización de Apple.
- **¿Falló la conversión?** Pulsa **Reintentar**. Si falla una edición o ampliación, crea primero un MP4 con **Conversión inteligente** y añade ese archivo nuevo. Si persiste, [informa del error](https://github.com/ixiehao/MP4Flow/issues/new/choose) con las versiones de macOS y de la app. No adjuntes videos privados.

## Antes de convertir

MP4Flow omite las portadas y conserva el primer video real y todas las pistas de audio por defecto. En **Ajustes de exportación**, elige el audio, una pista de subtítulos de texto o un tamaño objetivo. El tamaño es aproximado; comprimir puede reducir la calidad. Los metadatos del contenedor y los capítulos se eliminan por defecto; el mismo panel permite conservarlos si necesitas el título, el autor o los capítulos.

Incrustar subtítulos de texto requiere FFmpeg con libass, como `brew install ffmpeg-full`. Los subtítulos se omiten por defecto. La cola y los ajustes se guardan en tu Mac; pulsa **Iniciar** para reiniciar las tareas pendientes.

<details>
<summary>Opcional: ampliación inteligente</summary>

Esta función experimental requiere Apple Silicon, macOS 27+ y un factor de ampliación admitido por VideoToolbox de Apple. No se puede combinar con recorte, giro, corrección de proporción ni ajustes de imagen. macOS puede descargar un modelo del sistema en el primer uso. Cambiar la resolución de forma normal no recupera detalles perdidos.

</details>

## Código abierto y licencias

Por [ixiehao](https://github.com/ixiehao) · [Licencia MIT](../../LICENSE). Usa las fuentes de macOS y [Tabler Icons Outline](https://github.com/tabler/tabler-icons) ([aviso MIT](../../AppResources/ASSET_NOTICES.md)). FFmpeg se instala por separado; su licencia depende de la compilación.

[Compilar el código](../DEVELOPMENT.md) · [Contribuir](../CONTRIBUTING.md) · [Privacidad](../legal/PRIVACY.md) · [Avisos de terceros](../legal/NOTICE.md)
