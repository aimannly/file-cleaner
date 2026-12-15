<h1 align="center">File Cleaner</h1>

<p align="center">
  <strong>Un limpiador de archivos basura de Windows seguro y transparente, con interfaz de terminal.</strong>
</p>

<p align="center">
  <a href="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml"><img src="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml/badge.svg?branch=main" alt="Estado de CI"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/latest"><img src="https://img.shields.io/github/v/release/aimannly/file-cleaner?display_name=tag" alt="Última versión"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4"><img src="https://img.shields.io/badge/version-1.2.4-blue.svg" alt="Versión 1.2.4"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="Licencia MIT"></a>
  <a href="pyproject.toml"><img src="https://img.shields.io/badge/python-3.12%2B-blue.svg" alt="Python 3.12 o superior"></a>
  <img src="https://img.shields.io/badge/platform-Windows-0078D6.svg" alt="Windows">
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.id.md">Bahasa Indonesia</a> ·
  <a href="README.vi.md">Tiếng Việt</a> ·
  <a href="README.fr.md">Français</a> ·
  <strong>Español</strong> ·
  <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <img src="images/01-main-100x30.png" alt="Pantalla principal de File Cleaner" width="900">
</p>

File Cleaner es una herramienta de limpieza para Windows construida con Python
y [Textual](https://textual.textualize.io/). Elimina archivos temporales, cachés
y registros; desinstala programas mediante comandos validados; limpia los restos
que dejan los desinstaladores; y encuentra servicios y tareas programadas
huérfanos. Toda acción destructiva está protegida por un dry-run, confirmación
explícita, puntos de restauración del sistema e informes que nunca presentan un
fallo como un éxito.

> [!WARNING]
> File Cleaner elimina archivos y claves del registro de forma permanente.
> Empieza con un dry-run, lee el resumen con atención y conserva copias de
> seguridad de lo importante.

## Tabla de contenido

- [Novedades de la v1.2.4](#novedades-de-la-v124)
- [Características](#características)
- [Capturas de pantalla](#capturas-de-pantalla)
- [Requisitos](#requisitos)
- [Instalación](#instalación)
  - [Ejecutable independiente](#ejecutable-independiente)
  - [Desde el código fuente](#desde-el-código-fuente)
- [Uso](#uso)
- [Atajos de teclado](#atajos-de-teclado)
- [Flujo de limpieza](#flujo-de-limpieza)
- [Programas, restos y servicios huérfanos](#programas-restos-y-servicios-huérfanos)
- [Modelo de seguridad](#modelo-de-seguridad)
- [Informes](#informes)
- [Compilar un ejecutable independiente](#compilar-un-ejecutable-independiente)
- [Desarrollo](#desarrollo)
- [Estructura del proyecto](#estructura-del-proyecto)
- [Limitaciones](#limitaciones)
- [Contribución](#contribución)
- [Licencia](#licencia)

## Novedades de la v1.2.4

La versión 1.2.4 es una actualización de refuerzo de seguridad:

- **Catroot2 se cancela si el servicio no se detiene.** Si `cryptsvc` existe pero
  no puede detenerse ni consultarse, el renombrado de `catroot2` se cancela con
  un error claro; los servicios detenidos durante la ejecución igualmente se
  restauran.
- **La eliminación de caché de Explorer es fail-closed.** Si Explorer está en
  ejecución y no puede cerrarse, no se elimina ningún archivo de caché; la opción
  falla en lugar de producir resultados parciales.
- **Los runtimes anidados de PyInstaller están protegidos.** El paquete
  `_MEIPASS` en ejecución se comprueba en cada nodo de la eliminación recursiva,
  por lo que una carpeta `_MEI...` anidada bajo el objetivo nunca se elimina.
- **Menos falsos positivos de huérfanos.** Los servicios y tareas solo se tratan
  como huérfanos cuando su ejecutable falta con certeza; los errores de acceso,
  las unidades sin conexión y las variables exclusivas de la cuenta sin resolver
  se omiten por no poder verificarse en lugar de ofrecerse para eliminación.
- **Las raíces del sistema no son objetivos del catálogo.** Las coincidencias
  exactas de Windows, Program Files y ProgramData son rechazadas por
  `check_catalog_target()`; las subcarpetas legítimas siguen permitidas.
- **Documentación más clara de carpetas de perfil.** Las reglas de Custom Folder
  para subcarpetas de perfil están ahora documentadas con precisión; el
  comportamiento no cambia.

El ejecutable independiente y el archivo de la versión se compilan desde la
etiqueta `v1.2.4`, y el archivo solo contiene `FileCleaner.exe`.

## Características

**Limpieza**

- **52 objetivos revisados en 8 categorías**, con 4 ajustes predefinidos para
  casos comunes.
- **Dry-run primero.** Pulsa `D` para ver exactamente qué se eliminaría sin tocar
  ningún archivo.
- **Sin eliminaciones accidentales.** Una ejecución real requiere confirmación
  explícita, y las opciones avanzadas requieren un token de confirmación escrito.
- **Puntos de restauración del sistema** creados y verificados antes del trabajo
  destructivo. Si la creación falla, la limpieza se detiene salvo que aceptes
  explícitamente el riesgo.
- **Carpetas personalizadas validadas.** Solo rutas absolutas, sin comodines, sin
  `..`, sin rutas UNC, sin carpetas protegidas del sistema o del perfil y sin
  cadenas de junctions/symlinks.
- **Perfiles de selección** que guardan y restauran tu selección; las carpetas se
  vuelven a validar al cargar un perfil.
- **Análisis de tamaño de solo lectura** antes de ejecutar, más los cambios de
  espacio libre en los resultados.
- **Informes honestos** en TXT, CSV, JSON y HTML independiente.

**Programas, restos y huérfanos**

- **Explorador de programas instalados** (`U`) para entradas del registro y Appx,
  con filtro, actualización y vista previa de desinstalación en dry-run.
- **Comandos de desinstalación validados.** `UninstallString` se analiza en un
  vector de argumentos según las reglas de comillas de Windows — sin shell — y
  los comandos MSI se normalizan a `msiexec /x {GUID}`.
- **Limpieza de restos** tras una desinstalación: carpetas de instalación y clave
  de registro de desinstalación, con copia `.reg` antes de eliminar cualquier
  clave.
- **Sobrescritura de 3 pasadas best-effort** para archivos restantes, con sus
  limitaciones indicadas en la interfaz.
- **Eliminar en el siguiente reinicio** mediante `MoveFileExW` para archivos aún
  bloqueados.
- **Servicios y tareas huérfanos** (`O`): servicios y tareas programadas cuyo
  ejecutable objetivo falta con certeza, limpiados con copias `.reg`/`.xml` y
  verificación posterior. Los objetivos no verificables se omiten.
- **Copia de seguridad antes de eliminar.** Cada paso destructivo exporta primero
  su clave de registro o el XML de la tarea y cancela toda la operación antes de
  la primera eliminación si falla una copia.

**Interfaz de terminal**

- **Temas** con vista previa en vivo.
- **Interfaz en indonesio e inglés** (`L`).
- **Ayuda superpuesta** (`?`) que enumera todos los atajos.
- **Protección de tamaño mínimo** con un mensaje legible por debajo de 60x20
  celdas.

## Capturas de pantalla

| Principal (100x30) | Selector de tema | Carpetas personalizadas |
| --- | --- | --- |
| ![Pantalla principal](images/01-main-100x30.png) | ![Selector de tema](images/02-theme-picker-100x30.png) | ![Carpetas personalizadas](images/03-custom-folders-100x30.png) |

| Resumen dry-run | Confirmación de ejecución activa | Principal (60x20) | Demasiado pequeño (50x16) |
| --- | --- | --- | --- |
| ![Resumen dry-run](images/04-run-summary-100x30.png) | ![Confirmación de ejecución activa](images/05-active-confirm-100x30.png) | ![Principal en 60x20](images/06-main-60x20.png) | ![Terminal demasiado pequeño](images/07-too-small-50x16.png) |

## Requisitos

- Windows 10 u 11.
- Una terminal de al menos 60x20 celdas; la interfaz muestra un mensaje de
  bloqueo por debajo de ese tamaño.
- **Ejecutable independiente:** no requiere instalar Python.
- **Desde el código fuente:** Python 3.12 o superior y `textual` (se instala
  automáticamente).
- Se recomienda **acceso de administrador** para objetivos de todo el sistema,
  desinstalaciones de programas y limpieza de servicios/tareas. File Cleaner
  nunca se eleva por sí mismo; informa un error en su lugar.
- PyInstaller 6.22 o superior, solo para compilar el ejecutable.

## Instalación

### Ejecutable independiente

1. Abre la [versión v1.2.4](https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4)
   (o la [última versión](https://github.com/aimannly/file-cleaner/releases/latest)).
2. Descarga `FileCleaner-windows-x64.zip` y extrae `FileCleaner.exe`.
3. Ejecútalo desde Windows Terminal, PowerShell u otra terminal.

La versión actual es v1.2.4; ejecuta `FileCleaner.exe --version` para
confirmarlo. El archivo solo contiene el ejecutable (unos 14 MB). No está
firmado, por lo que Windows SmartScreen puede advertir en el primer inicio:
elige **More info → Run anyway**.

### Desde el código fuente

```powershell
git clone https://github.com/aimannly/file-cleaner.git
cd file-cleaner
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
```

`textual` es la única dependencia de ejecución; `pytest` se instala mediante el
extra `dev`.

## Uso

```powershell
python app.py
# o, tras instalar el paquete:
file-cleaner
# o:
python -m filecleaner
```

Las preferencias (idioma, tema, perfiles guardados) se almacenan en
`%LOCALAPPDATA%\FileCleaner\prefs.json`. Los informes y las copias de
registro/tareas se escriben bajo `%LOCALAPPDATA%\FileCleaner\reports`.

## Atajos de teclado

**Pantalla principal**

| Tecla | Acción |
| --- | --- |
| `Up` / `Down` | Moverse por la lista enfocada |
| `Tab` | Cambiar el foco entre paneles |
| `Space` / `Enter` | Alternar la opción resaltada |
| `P` | Aplicar un ajuste predefinido de selección |
| `M` | Perfiles de selección (aplicar, guardar, eliminar) |
| `U` | Programas instalados |
| `O` | Servicios y tareas huérfanos |
| `L` | Cambiar idioma (indonesio / inglés) |
| `T` | Elegir un tema (vista previa en vivo) |
| `A` | Añadir una carpeta personalizada |
| `Del` | Quitar la carpeta personalizada resaltada |
| `D` | Revisar e iniciar un **dry-run** |
| `R` | Revisar e iniciar una **ejecución real** |
| `?` | Ayuda superpuesta (cerrar con `Esc`, `?` o `Q`) |
| `Q` | Salir |
| `Esc` | Atrás / cancelar |

**Resumen y resultados de ejecución**

| Tecla | Acción |
| --- | --- |
| `S` | Analizar tamaño (solo lectura) antes de ejecutar |
| `Enter` | Iniciar o continuar tras un diálogo |
| `O` | Abrir la carpeta de informes al completar una ejecución |
| `?` | Ayuda superpuesta |

**Programas instalados**

| Tecla | Acción |
| --- | --- |
| `Enter` | Abrir la vista previa de desinstalación del programa seleccionado |
| `F` | Enfocar el filtro de nombre/editor |
| `R` | Volver a analizar programas instalados |
| `Esc` | Atrás |
| `?` | Ayuda superpuesta |

En la vista previa de desinstalación no se ejecuta nada antes de confirmar. Tras
una desinstalación correcta, pulsa `L` para buscar restos.

**Restos de programas**

| Tecla | Acción |
| --- | --- |
| `Space` | Seleccionar o deseleccionar un elemento |
| `X` | Activar o desactivar la sobrescritura de 3 pasadas para la carpeta |
| `B` | Programar archivos seleccionados para eliminarse en el siguiente reinicio |
| `D` | Eliminar los elementos seleccionados |
| `R` | Volver a analizar |
| `Esc` | Atrás |
| `?` | Ayuda superpuesta |

**Servicios y tareas huérfanos**

| Tecla | Acción |
| --- | --- |
| `Space` | Seleccionar o deseleccionar un elemento |
| `D` | Eliminar los servicios/tareas seleccionados |
| `R` | Volver a analizar |
| `Esc` | Atrás |
| `?` | Ayuda superpuesta |

El pie de la pantalla principal muestra el espacio libre de la unidad del
sistema. El resumen de ejecución añade las unidades que contienen carpetas
personalizadas, y los resultados muestran la instantánea antes/después y el cambio
de espacio libre.

## Flujo de limpieza

1. Selecciona opciones del catálogo y/o añade carpetas personalizadas.
2. Pulsa `D` para previsualizar. El dry-run informa qué se eliminaría sin
   eliminar nada.
3. Pulsa `R` para una ejecución real. Debes confirmar la advertencia de
   eliminación permanente.
4. Si hay opciones avanzadas seleccionadas, escribe el token de confirmación
   solicitado.
5. Se crea y verifica un punto de restauración del sistema antes de eliminar. Si
   falla, la limpieza se detiene salvo que aceptes explícitamente continuar sin él.
6. Si una opción requiere detener un servicio, se hace justo antes de su
   eliminación. Un servicio que no puede detenerse hace fallar la opción sin tocar
   sus archivos, y los servicios ya detenidos se reinician.
7. Los resultados e informes se muestran al finalizar la ejecución.

Las carpetas personalizadas eliminan el **contenido** de la carpeta, no la
carpeta en sí. Una carpeta de nivel superior como `D:\Temp` requiere una
confirmación adicional. Las carpetas personalizadas permanecen en la sesión
actual salvo que guardes la selección como perfil con `M`.

## Programas, restos y servicios huérfanos

### Programas instalados

Pulsa `U` para explorar lo que informan el registro y Appx. Las entradas del
registro abren una vista previa dry-run con el comando analizado, editor, versión,
tamaño y ubicación de instalación. Los comandos MSI se muestran como
`msiexec /x {GUID}`. El desinstalador solo se ejecuta tras confirmación explícita,
y primero se intenta un punto de restauración del sistema; si falla, se te
pregunta antes de continuar.

Cuando el desinstalador termina, File Cleaner verifica si la entrada del registro
sigue presente e informa honestamente el código de salida, incluidos los códigos
que requieren reiniciar Windows (3010 y 1641). La eliminación de Appx aún no está
disponible; las entradas Appx solo se listan como información.

### Restos de programas

Tras una desinstalación correcta, pulsa `L` para analizar la carpeta de
instalación y la clave de registro de desinstalación que dejó el programa.
Selecciona lo que quieras eliminar y después:

- `X` activa la **sobrescritura de 3 pasadas** para elementos de carpeta. La
  sobrescritura reescribe y vacía cada archivo antes de eliminarlo, pero no
  garantiza borrado físico en SSD, sistemas de archivos copy-on-write ni cachés
  de journaling/controlador.
- `B` programa archivos normales para eliminarse en el siguiente reinicio con
  `MoveFileExW`. Las carpetas y claves del registro no pueden programarse así.
- `D` elimina los elementos seleccionados. Cada clave de registro seleccionada se
  exporta primero a un archivo `.reg`; si falla cualquier copia o revalidación,
  **no se elimina nada**. Se intenta un punto de restauración antes de eliminar.

### Servicios y tareas huérfanos

Pulsa `O` para analizar servicios y tareas programadas cuyo ejecutable objetivo
(o, en servicios `svchost` compartidos, su DLL de servicio) falta con certeza. El
análisis es de solo lectura. Los objetivos que no pueden verificarse — por
errores de acceso, unidades sin conexión o variables específicas de la cuenta sin
resolver — se omiten en lugar de listarse como huérfanos.

Los elementos seleccionados se respaldan antes de eliminarse: exportación `.reg`
para una clave de servicio y XML de tarea para una tarea programada. Si falla una
copia, no se elimina ningún elemento. Los servicios se eliminan con
`sc.exe delete`, las tareas con `schtasks /Delete /F`, y el resultado se verifica
después. Las copias XML de tareas usan UTF-16 con BOM, el formato que acepta el
Programador de tareas mediante `schtasks /Create /XML`.

La eliminación de servicios y tareas requiere una terminal elevada. Sin ella,
File Cleaner muestra una advertencia e informa el fallo en lugar de fingir éxito.

## Modelo de seguridad

- El dry-run es de solo lectura.
- Una ejecución real requiere confirmación explícita.
- Las opciones avanzadas requieren un token de confirmación escrito.
- La creación de un punto de restauración del sistema se intenta y verifica antes
  de eliminar.
- Las claves del registro y el XML de tareas se exportan antes de eliminar, y una
  copia fallida cancela toda la operación antes de borrar nada.
- La aplicación nunca activa un aviso de elevación/UAC. Las opciones que necesitan
  derechos de administrador fallan con un error en lugar de fingir éxito
  silenciosamente.
- Un fallo al detener un servicio omite la eliminación de esa opción y reinicia
  los servicios ya detenidos; un servicio ausente solo es una advertencia.
- Los reparse points (junctions/symlinks) se eliminan como enlaces y nunca se
  siguen, por lo que no pueden redirigir una eliminación a otro lugar.
- La eliminación recursiva comprueba cada nodo contra el runtime de PyInstaller
  en ejecución, por lo que la aplicación no puede borrar sus propios archivos
  activos.
- Las raíces exactas de Windows, Program Files y ProgramData se rechazan como
  objetivos del catálogo; las subcarpetas válidas siguen permitidas.
- Los archivos de solo lectura reciben un reintento de permisos, como `-Force` en
  PowerShell.
- Las rutas de carpeta del usuario nunca se interpolan en un comando de shell.
- Las pruebas usan carpetas temporales y proveedores falsos de
  sistema/servicio/restauración; nunca eliminan datos reales del usuario.

Algunos objetivos del catálogo pueden informar `Access is denied` cuando la
aplicación no se ejecuta como administrador (por ejemplo `C:\Windows\Prefetch`).
Eso es esperado y se informa como fallo, no como objetivo vacío.

## Informes

Cada ejecución de limpieza completada escribe informes UTF-8 `.txt`, `.csv`,
`.json` y `.html` en la carpeta de informes. El informe HTML es independiente,
con CSS en línea y sin scripts, y cada valor dinámico se escapa como HTML. Pulsa
`O` en la pantalla de resultados para abrir la carpeta de informes.

Un fallo al escribir un informe se muestra en la pantalla de resultados pero
nunca oculta los resultados de la limpieza. Los objetivos fallidos, los omitidos y
los problemas de punto de restauración se registran con honestidad en lugar de
presentarse como éxito.

## Compilar un ejecutable independiente

PyInstaller es opcional y solo se necesita para la compilación independiente:

```powershell
python -m pip install -e ".[build]"
.\build.ps1
```

`build.ps1` ejecuta `FileCleaner.spec` y escribe `dist\FileCleaner.exe`. El spec
incluye `filecleaner/ui/app.tcss`, los archivos de datos y metadatos de Textual,
y los módulos de widgets y controladores cargados de forma diferida por Textual.
El ejecutable no está firmado, por lo que Windows SmartScreen puede advertir en
el primer inicio.

El flujo de CI compila el mismo spec en `windows-latest` para cada etiqueta `v*`
y adjunta `FileCleaner-windows-x64.zip` — que contiene solo `FileCleaner.exe` — a
la GitHub Release.

## Desarrollo

```powershell
# Ejecutar toda la suite de pruebas
.\.venv\Scripts\python.exe -m pytest -q

# Comprobar la compilación del paquete y las herramientas
.\.venv\Scripts\python.exe -m compileall -q filecleaner tests tools app.py
```

La suite de pruebas cubre la fidelidad del catálogo, validación de rutas,
ejecución dry-run y real del motor con falsos, análisis de tamaño, instantáneas
de disco, formatos de informe (incluido HTML), preferencias y perfiles,
localización, lógica de selección, planificación y verificación de
desinstalaciones, limpieza de restos y huérfanos, sobrescritura y pantallas
Textual headless (`App.run_test`).

El ensayo destructivo M3/M4 es una herramienta manual, no forma parte de pytest.
Solo toca objetos que crea él mismo: un árbol de carpetas temporal, una clave de
desinstalación `HKCU` única y una tarea programada desechable. Los elimina de
nuevo, incluso si falla:

```powershell
.\.venv\Scripts\python.exe tools\rehearsal_m3_m4.py --yes
```

Añade `--keep` para inspeccionar el sandbox y las copias. Sin una terminal
elevada, las comprobaciones de servicio y eliminación al reiniciar se informan
como omitidas. Lee el docstring de la herramienta antes de ejecutarla.

GitHub Actions (`.github/workflows/ci.yml`) ejecuta la suite de pruebas y la
comprobación de compilación byte en Windows con Python 3.12 y 3.13 para pushes a
`main`, pull requests, etiquetas de versión y ejecución manual.

## Estructura del proyecto

```
app.py                  Lanzador (delega en filecleaner.__main__:main)
FileCleaner.spec        Spec de PyInstaller para el ejecutable independiente
build.ps1               Envoltorio local de compilación one-file
tools/                  Herramientas manuales de ensayo (fuera del paquete)
filecleaner/
  __main__.py           Punto de entrada de consola (file-cleaner / python -m filecleaner)
  catalog.py            52 opciones, 8 categorías, 4 ajustes predefinidos
  selection.py          Estado de selección compartido entre UI y motor
  models.py             Dataclasses de plan/informe/resultado
  disk.py               Inspección de espacio en disco de solo lectura
  safety.py             Validación de rutas y comprobación de raíces protegidas
  fsops.py              Primitivas de eliminación (reparse points, reintento read-only)
  shred.py              Sobrescritura y eliminación best-effort
  services.py           Control de servicios al desbloquear una carpeta de caché
  restore.py            Proveedor de puntos de restauración (PowerShell en Windows)
  engine/               Motor de ejecución en Python puro (run_plan, estimate_plan)
  report.py             Renderizado de informes TXT/CSV/JSON/HTML
  prefs.py              Preferencias JSON y perfiles de selección
  i18n.py               Cadenas en indonesio/inglés y texto del catálogo
  uninstall.py          Descubrimiento de programas y planes de desinstalación validados
  uninstaller.py        Ejecuta planes y verifica el registro después
  leftovers.py          Análisis, copia, sobrescritura, borrado y programación de restos
  orphans.py            Análisis, copia, borrado y verificación de huérfanos
  system.py             API de Windows tras una interfaz inyectable
  ui/                   Pantallas, diálogos, ayuda, temas y TCSS de Textual
tests/                  Suite de pytest (solo fixtures y falsos)
images/                 Capturas de pantalla del README (PNG)
```

## Limitaciones

- Comportamiento de ejecución solo para Windows. La interfaz se importa en otras
  plataformas, pero las operaciones de limpieza específicas de Windows no están
  disponibles allí.
- La eliminación de Appx aún no está disponible; los paquetes Appx solo se listan
  como información.
- Los puntos de restauración del sistema requieren la Protección del sistema
  activada y normalmente derechos de administrador. El fallo se muestra y
  requiere confirmación antes de continuar.
- La limpieza de servicios/tareas y algunos objetivos del sistema requieren una
  terminal elevada. File Cleaner nunca se eleva por sí mismo.
- La sobrescritura es best-effort. Los SSD, sistemas de archivos copy-on-write, el
  journaling y las cachés del controlador pueden conservar bloques antiguos.
- El `FileCleaner.exe` independiente no está firmado, por lo que SmartScreen puede
  advertir en el primer inicio.

## Contribución

Las issues y pull requests son bienvenidas. Mantén la suite de pruebas en verde,
usa proveedores de sistema falsos en las pruebas y nunca hagas commit de
artefactos de compilación ni archivos locales. Ejecuta `pytest -q` y la
comprobación de compilación antes de abrir un pull request.

## Licencia

[MIT](LICENSE) © 2026 mantly.

File Cleaner se proporciona tal cual, sin garantía. Eres responsable de lo que
elimines — revisa el dry-run y conserva copias de seguridad.
