<p align="center"><img src="app/assets/branding/logo.png" width="120" alt="Icono de El Tesoro de los Rudras"></p>

<h1 align="center">El Tesoro de los Rudras</h1>

<p align="center"><img src="app/android/app/src/main/res/drawable-nodpi/cover_drawn.png" width="640" alt="Cuatro viajeros miran una torre ante la luna"></p>

<p align="center"><i>Rudra no Hihou</i> (SNES, 1996) en Android: totalmente táctil, para móviles y consolas de una o dos pantallas.<br>
(basado en <a href="https://github.com/zhelon/DSnes">DSnes</a>)<br>
<a href="#english">English below</a></p>

Una aplicación para un solo juego: la abres y aparece su portada.

**Se juega bien tanto en dispositivos de doble pantalla como de pantalla única.** Está hecha para ser
totalmente táctil y una buena experiencia en teléfonos móviles: caminas, hablas, eliges, combates y escribes
tocando el propio juego, sin botones dibujados encima. Si tienes un mando, también funciona.

**No incluye el juego, ni su música, ni su logo.** Necesitas tu propia ROM japonesa. Los parches de traducción al
español y al inglés van dentro del APK, gracias a [sus autores](#créditos-y-licencia). La portada y los temas se generan en tu consola a partir de ella.

## Qué hace

- **Mapas en 16:9**: se ve más escenario a los lados, sin estirar la imagen. Los combates y
  los menús siguen en 4:3, con la luna y la torre de la introducción a los lados. Se puede quitar en *Imagen*.
- **El menú del juego, siempre a la vista** en el panel y sin spoilers: el grupo con su retrato (original o retocado: se cambia al tocarlo), nombre, clase, vida, atributos, ataque, defensa y equipo; el dinero y los días pasados; los objetos y los mantras, con lo que hace cada uno.
- **Combate** en el panel: vida de cada enemigo, su punto débil y cuáles de tus mantras le hacen más daño. Se abre solo al empezar la pelea.
- **Se juega con el dedo o con mando**, sin botones dibujados en pantalla: tocas un sitio y el personaje va hasta allí;
  tocas a alguien y le habla; tocas una opción o un enemigo y lo elige. El teclado del juego se toca como el de un móvil.
- **Las pantallas se cambian como cartas**: desliza hacia arriba por el lateral derecho para traer el panel a la pantalla del juego.
- **Menú de combate táctil** en el panel: atacar, mantras, objetos, defender y a quién. Se puede mezclar con los botones.
- **Usar objetos** desde el panel, sin abrir el menú del juego.
- **Diálogos**: los últimos 200, con quién habla y dónde, por si te pierdes algo. En español y en inglés.
- **Mapas** en el panel, que el juego no trae: el del mundo, con los nombres de los sitios visitados, y el de la zona en la
  que estás, con las puertas que has cruzado. Se descubren a medida que avanzas.
- **Cuaderno de mantras**: los tuyos, los escritos en las otras historias y los nombrados en los diálogos.
- **Comodidades**, cada una con su interruptor: texto rápido, más de nueve de cada objeto, combate automático y
  guardado automático (tres copias).
- **Reproductor** con los temas del juego. La partida espera mientras escuchas.
- **Idiomas**: inglés, con el parche de Aeon Genesis, español, con el de Lukas, o el japonés original. Se eligen en la
  primera pantalla. Cada uno tiene su portada y guarda sus partidas, y los menús y el panel hablan el del juego
  (en japonés, el de la aplicación).
- **Imagen**: la versión original siempre está disponible. También hay una versión retocada, con luz según
  la escena, sombras bajo los personajes y contornos redibujados, y píxel HD, televisor CRT, suavizado HD y LCD.
- **Formato**: mapas en 16:9 o el 4:3 original.
- **Logo en español**, hecho en tu dispositivo con las letras del propio logo del juego.
- **Exportar e importar el archivo de guardado** (`.srm`), para llevar la partida a otro dispositivo o emulador.
- **Velocidad** X1, X2 y X3, **rebobinado** y 4 ranuras de guardado rápido con imagen y fecha.
- **34 trucos** que se activan uno a uno, entre ellos doble experiencia, la mitad de daño y la mitad de combates.
- **RetroAchievements** con tu cuenta, en modo *softcore*.

## Instalación

1. Descarga el APK desde *Releases* e instálalo. Hace falta Android 8 o posterior y un
   procesador ARM de 64 bits.
2. Pon en una carpeta la ROM japonesa sin modificar (CRC32 `5D8CB7AC`).
   No hace falta aplicarle ningún parche.
   Al abrir se ve una ilustración hecha para esta aplicación. Si prefieres la carátula del juego, añade también su imagen (`.jpg`, `.png` o `.webp`), con el nombre
   `caratula` si hay más imágenes en la carpeta. La aplicación no la incluye.
3. Abre la aplicación y elige esa carpeta. Encuentra el juego aunque el archivo tenga otro nombre.
   La primera vez, la portada tarda un poco en prepararse.

Si tenías la versión anterior, llamada Hihou, instala esta encima: conserva partidas, estados y ajustes.

## Controles

| Botón | Acción |
|---|---|
| L2 | Menú de pausa: guardar, cargar, velocidad, imagen, comodidades, trucos e idioma |
| R2 (mantener) | Un paso más de velocidad |
| L3 (mantener) | Rebobinar |

| Con el dedo | Acción |
|---|---|
| Tocar un sitio del mapa | Ir hasta allí, rodeando obstáculos |
| Tocar a alguien, un cofre o un cartel | Acercarse y hablar o abrir |
| Dejar el dedo en el mapa | El personaje lo sigue |
| Tocar una opción, un enemigo o una letra | Elegirla |
| Dejar el dedo sobre una opción | Botón Y (copiar un mantra) |
| Deslizar dentro de un menú | Pasar de página o cambiar un valor |
| Tocar durante un diálogo | Seguir |
| Botón flotante ≡, en los mapas | Menú del juego. Mantenido: menú de pausa |
| Casilla con la flecha, en los menús | Atrás. Mantenida: menú de pausa |
| Deslizar por el lateral derecho | Arriba: el panel viene a la pantalla del juego. Abajo: vuelve |

## Una o dos pantallas

- **Dos pantallas** (AYN Thor y similares): el juego arriba y el panel abajo. Al deslizar se intercambian, y el juego se sigue tocando abajo.
- **Una pantalla**: se abre en horizontal, con el juego a pantalla completa; el panel ocupa su lugar al deslizar por el lateral derecho. En
  *Ajustes → General* se puede cambiar a vertical, con el juego arriba y el panel debajo.

Los mapas en 16:9 funcionan con la pantalla en horizontal, tengas una o dos.

Los botones flotantes se esconden al usar un mando, y su opacidad se cambia en *Comodidades*. Allí también se puede desactivar la animación del cambio de pantallas.

## Qué se ha probado

Se ha ejecutado en un Android 13 virtual, con una y con dos pantallas. Falta probarlo en consolas
reales.

Los mapas en 16:9 se han probado en las primeras zonas de Sion: castillo, interiores, diálogos y menú.
Faltan los combates y el resto del juego. El escenario se ve hasta el borde, pero los personajes
desaparecen poco después de salir de la zona 4:3. Donde el mapa se acaba, el lado queda en negro.

El estado de cada función está en
[docs/NOTAS.md](docs/NOTAS.md).

## Para compilar

```sh
git clone --recurse-submodules <este repositorio>
cd app
tool/build_librashader.sh arm64-v8a
flutter build apk --release --target-platform android-arm64 --android-project-arg onlyAbi=arm64-v8a
```

- `app/`: la aplicación ([más detalles](app/README.md))
- `docs/NOTAS.md`: notas técnicas
- `data/`: trucos, también en formato RetroArch
- `tools/aplicar_parche.py`: aplica un parche IPS en un ordenador

## Créditos y licencia

- Port de **EstebanTet**, con Claude.
- Traducción al español: [**Lukas**](https://www.romhacking.net/translations/2207/) (versión 1.02), a partir de
  la inglesa de Gideon Zhi ([Aeon Genesis](https://aeongenesis.net/projects/rnh)).
- Traducción al inglés: [**Aeon Genesis**](https://aeongenesis.net/projects/rnh) (versión 2.10): Gideon Zhi, Ian Kelley,
  NinjaC64, satsu, Klarth, MKendora y Moriyosi.
- Los dos parches van en el APK sin modificar. Son de sus autores y no los cubre la licencia de este código. No están en
  este repositorio: para compilar con ellos, ponlos en una carpeta `juego` y usa `-P ownGame=<carpeta que la contiene>`.
- Basado en [DSnes](https://github.com/zhelon/DSnes) 0.15.1, de zhelon (Sebappz) y colaboradores. Puedes
  [apoyar su trabajo](https://ko-fi.com/sebappz).
- Emulación: bsnes y bsnes-hd. Filtros: librashader y slang-shaders. Logros: rcheevos.
- Letras: Press Start 2P (CodeMan38) y Pixelify Sans (Stefie Justprince), con licencia OFL.
- Trucos: [libretro-database](https://github.com/libretro/libretro-database).

Licencia GPLv3 ([app/LICENSE](app/LICENSE)). Si compartes el APK, comparte también este código.
Proyecto de aficionados sin relación con Square Enix. *Rudra no Hihou* pertenece a sus dueños.

## English

*El Tesoro de los Rudras* ("Treasure of the Rudras") is an app for a single game, *Rudra no Hihou*
(SNES), on Android (based on [DSnes](https://github.com/zhelon/DSnes)).

**It plays well on both dual-screen and single-screen devices.** It is made to be fully touch-driven and a good
experience on phones: you walk, talk, choose, fight and type by touching the game itself, with no buttons drawn on top. Gamepads work too.

**It contains no game data, music or logo.** The English and Spanish translation patches come inside the APK. You need your own Japanese ROM
(CRC32 `5D8CB7AC`). The title screen and the music are made on your device from it.

Maps are shown in 16:9 with more scenery at the sides, never stretched; battles and menus stay in 4:3 with the introduction's moon and tower at the sides. It has a
spoiler-free party and mantra panel, what the game's menu holds (party, gear, items, mantras), enemies' hit points and weaknesses, a touch battle menu, items used from the panel, a log of the latest dialogues (English and Spanish), maps of the world and of each place revealed as you go, a mantra notebook, party portraits, save file export and import (`.srm`), optional comforts (fast text, more than nine of each item, automatic battle, autosave), a soundtrack player, an English / Spanish / Japanese selector on the first screen, each with its own title and with menus to match, picture
a retouched picture with light, shadows and redrawn outlines (the original is always a choice), filters (HD pixel, CRT, LCD and more), X2/X3 speed, rewind, save states, 34 cheats (double experience, half damage and half the random battles among them) and
RetroAchievements (softcore).

1. Install the APK from *Releases* (Android 8 or later, 64-bit ARM).
2. Put the unmodified ROM in a folder. It needs no patching.
3. Open the app and choose that folder.

You play by touching the picture (where to go, whom to talk to, what to choose) or with a gamepad; there is no on-screen pad. Swiping up along the right side brings the panel to the game's screen. L2 opens the menu, holding R2 speeds up and holding L3 rewinds. It has run on a virtual
Android 13 device, not on real handhelds yet. 16:9 beyond the first areas and in
battles is untested. License: GPLv3.

Credits: port by **EstebanTet**, with Claude. Spanish translation by [**Lukas**](https://www.romhacking.net/translations/2207/) (1.02), made from the
English one by Gideon Zhi ([Aeon Genesis](https://aeongenesis.net/projects/rnh)). English translation by **Aeon Genesis** (2.10): Gideon Zhi, Ian Kelley, NinjaC64, satsu, Klarth, MKendora and Moriyosi. The patches are their authors' work, unmodified, and not under this code's license. Based on [DSnes](https://github.com/zhelon/DSnes)
by zhelon (Sebappz) and contributors.
