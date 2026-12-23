# Guía para otros ports

Qué se puede reutilizar de *El Tesoro de los Rudras* para otro juego de SNES, en qué orden conviene trabajar y qué
errores ya hemos cometido. Los detalles están en [NOTAS.md](NOTAS.md); aquí, solo lo que sirve para otro juego.

## Empezar
1. Copia `app/` y `tools/` al repositorio nuevo, con sus submódulos en los mismos commits (`.gitmodules`, `git submodule status`).
2. Cambia lo que identifica a la aplicación: `applicationId`, nombre, icono, portada, dirección de `Updates.kt`, extensión de
   las copias y autores. Los nombres internos (`com.sebappz.dsnes`) son de DSnes y pueden quedarse.
3. **Crea una clave de firma nueva** y dásela a la persona al momento. No va en el repositorio. Si se pierde, nadie podrá
   actualizar sin desinstalar y perder la partida.
4. Mantén la licencia (GPLv3) y los créditos de DSnes, bsnes, bsnes-hd, librashader, slang-shaders y rcheevos.
5. Antes de añadir nada, que el juego arranque, suene, guarde y se cierre bien en un aparato de verdad.

## Qué se reutiliza
Rutas desde `app/android/app/src/main/`; `K/` es `kotlin/com/sebappz/dsnes/`.

| Parte | Dónde | Para otro juego |
|---|---|---|
| Emulación, estados, rebobinado, velocidad, trucos | `cpp/dsnes_emu.cpp` | Sirve; hay que separar las llamadas a lo de Rudras |
| Sonido sin cortes a X2 y X3 | `cpp/sound_queue.h` | Tal cual |
| Acceso a la RAM y a la ROM en memoria | `cpp/wram.cpp` | Tal cual |
| Filtros de imagen | `K/ShaderStore.kt`, `cpp/shaders/` | Tal cual |
| Dos pantallas, o una con panel | `K/BottomScreen*.kt`, `K/CardDeal.kt`, `K/EdgeSwipe.kt` | Tal cual |
| Pausa, opciones, tutorial, mando | `K/EmulatorMenu.kt`, `MenuListPage.kt`, `Tutorial.kt`, `lib/controls/` | Cambian los textos |
| Partidas: exportar, importar, copias | `K/SaveFile.kt`, `DsnesBackup.kt` | Cambian el tamaño y el nombre |
| Parches IPS y versiones por idioma | `K/RomPatch.kt`, `RudraVersions.kt`, `RudraRom.kt` | Cambian las sumas y los títulos; no lee BPS |
| Aviso de versiones | `K/Updates.kt` | Cambia la dirección |
| Logros | `cpp/achievements/`, `K/Ra*.kt` | Tal cual |
| Idiomas de la aplicación | `lib/i18n/`, `emuMenuKeys` en `library_controller.dart` | Un texto nuevo va en los cinco idiomas **y** en esa lista |
| Panel | `lib/profiles/` | El motor sirve; las páginas se hacen para cada juego |
| Aspecto de ventanas | `K/GameStyle.kt`, `lib/ui/` | Se rehace imitando las ventanas del juego |
| 16:9 | `cpp/wide_map.cpp`, `wide_people.h` | Sirve la idea; las direcciones son otras |
| Combates, mantras, diálogos, tocar para andar | `cpp/rudra_*`, `write_mantra.h`, `journal.h`, `touch_play.h` | Solo de Rudras; sirven de ejemplo |

## Si hay varios juegos en una aplicación
- Todo lo de un juego, detrás de una misma interfaz (reconocer la ROM, leer el estado, páginas del panel, 16:9, táctil) y en su
  carpeta. La base no pregunta nunca qué juego es.
- Partidas, estados y ajustes, separados por juego **y por idioma** desde el primer día. Aquí hubo que separarlos después.
- Una sola aplicación, una clave y un aviso de versiones para todos.
- Primero la base con todos arrancando; luego, un juego entero; después, los demás.

## Averiguar cómo guarda los datos un juego
Herramientas en `tools/taller/`, para un ordenador con Linux. `TALLER` es una carpeta de fuera del repositorio, con las ROM y las capturas.

| | |
|---|---|
| `nucleo.sh` | Compila el emulador para el ordenador |
| `emu.py` | Jugar sin pantalla desde Python: botones, capturas, estados, buscar y escribir en la RAM |
| `dis65816.py` | Desensamblar un trozo de la ROM (HiROM y LoROM) |
| `movil.sh` | Tocar, deslizar, capturar y grabar en un Android por `adb` |
| `apk.sh` | Compilar, firmar y comprobar la versión del APK |
| `revisa_apk.py` | Buscar en el APK trozos de las ROM o textos privados |

Método:
1. Empieza por los trucos conocidos ([libretro-database](https://github.com/libretro/libretro-database)): dan direcciones de vida, dinero y objetos.
   Suelen ser de otra región, y pueden no coincidir.
2. Encuentra cada dato por comparación: anota el valor, cámbialo jugando, busca otra vez.
3. **Un dato vale cuando lo escribes y el juego lo enseña cambiado.** Que coincida una vez no basta.
4. Repite la comprobación en cada idioma y región que se admita.
5. Apunta en las notas la dirección, el tipo y cómo se comprobó.

## Imagen en 16:9
- El modo panorámico de bsnes-hd dibuja a los lados lo que haya en la VRAM: el fondo se repite y las cajas de texto se
  duplican. Lo que funcionó: dibujar los laterales aparte, leyendo el mapa completo que el juego tiene en RAM.
- Los personajes desaparecen al salir de la zona 4:3 porque lo decide el juego. Hay que encontrar esos límites en su código y
  cambiarlos en la copia de la ROM en memoria. Se buscan en **los dos lados** y también en puertas y cambios de zona.
- Fuera de los mapas (menús, combates, portada) no hay nada que enseñar a los lados: decidir pronto qué va ahí, con muestras.

## Cambiar algo del juego
- Se cambia la copia de la ROM en memoria, nunca el archivo de la persona. Antes de escribir se comprueba que los bytes son los
  esperados; si no, no se toca.
- Un cambio en la memoria o en la ROM se compara con el juego sin él durante muchos fotogramas.
- Todo lo añadido se puede quitar desde *Opciones*, y lo que pueda destripar algo va apagado.

## Errores que ya hemos cometido
- **Al desinstalar se pierden las partidas.** Decirlo arriba en cada versión, y tener una copia fuera de la aplicación.
- Una animación esperaba a que se dibujara algo que ya estaba oculto: tres segundos congelada. Cada pantalla espera solo a lo suyo.
- Los gestos junto al borde chocan con el «atrás» de Android (`systemGestureExclusionRects`), y la zona era estrecha para otras manos.
- Probar solo con dos pantallas, o solo con una. Todo lo de pantallas se prueba **de las dos formas**.
- Dar por bueno un APK viejo: comprobar versión y contenido, no el tamaño.
- Mezclar estilos en los retratos. Unos puntos del mismo tamaño, la misma paleta y muestras antes de hacerlos todos.
- Identificar a un personaje por su dibujo: dos usaban la ficha de otros dos. Mandan los datos.
- Direcciones del panel que valen 0 hasta que se abre un menú: se ocultan mientras tanto.
- Una etiqueta de GitHub no se mueve al volver a publicar: se borra o se usa otra, y se crea con el código ya en `main`.

## Publicar
1. Pruebas de Dart (`flutter test`), de Kotlin (`./gradlew :app:testDebugUnitTest`) y de C++ (`cpp/tests`).
2. Sube el número en `pubspec.yaml`, también el de después del `+`.
3. `apk.sh` y `revisa_apk.py`. Los avisos de los parches son normales; cualquier otro, no.
4. `docs/VERSION-x.y.z.md`, con la línea `**En breve:**`: es la que enseña el aviso de la aplicación.
5. A `main`, y después la Release con una etiqueta nueva que lleve el número.

En el repositorio no entran ROM, parches, carátulas, partidas ni claves. En el APK público, los parches solo si se decide así, y
siempre con sus autores y sus páginas.
