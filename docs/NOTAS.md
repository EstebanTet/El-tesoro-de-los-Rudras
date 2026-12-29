# Notas técnicas

## ROM y parche
- ROM japonesa: 4 MiB, sin cabecera, CRC32 `5D8CB7AC`, HiROM rápida, 8 KiB de SRAM.
- Traducción española 1.02 (IPS), de Lukas (13-04-2014, [ficha](https://www.romhacking.net/translations/2207/)), aplicada sin cabecera: CRC32 `A097D8B5`.
  Título interno `RUDRA AGTP V2.0` (parte de la traducción inglesa de Aeon Genesis)
  y checksum interno correcto (`CC05`).
- Arranca con bsnes-hd: intro, nombres, primer escenario de Sion y menú, en español.

## Texto de la versión española
- Letras sin acento: ASCII + 107 (`a` = `$CC`, `A` = `$AC`). Espacio: `$50`.
  Algunos textos (títulos, términos resaltados) usan ASCII + 133.
- Descripciones de objetos hacia `$F00000`; ayuda sobre mantras hacia `$F2C3xx`;
  palabras de mantras hacia `$FF5Axx`.

## Pantalla (banco `$C0`, para el 16:9)
- Las escrituras a los registros de scroll están cerca de `$C0026F`-`$C00288`,
  en las mismas direcciones en la versión japonesa y la española.

## Base del proyecto
[DSnes](https://github.com/zhelon/DSnes) 0.15.1 (GPLv3), reducido a un solo juego. De ahí vienen el emulador
integrado (bsnes-hd), la segunda pantalla, los filtros, los estados y los logros. Se han quitado la
biblioteca, RetroArch, las carátulas, el actualizador y los demás juegos.
- Las direcciones de RAM del panel están en `assets/profiles/rudra.json`; el panel, en `lib/profiles/rudra/`.
- Se conservan el identificador `io.github.hihou`, los nombres internos y el formato del respaldo: así la
  aplicación se actualiza encima de la anterior y abre sus respaldos.
- La ROM se reconoce por su título interno (`RudraRom.kt`), no por el nombre del archivo.

## bsnes-hd
- Pantalla negra en los mapas con el PPU rápido: ocurre con `bsnes_mode7_scale=disable`
  si `bsnes_mode7_igwin` queda en su valor por defecto. La app pone `igwin=none`.
- 16:9 en todas las escenas: `bsnes_mode7_widescreen=16:9`, `bsnes_mode7_wsMode=all`.
  Estado en el primer mapa (imagen de 384x216):
  - los laterales del fondo repiten el lado opuesto (96-100 % de píxeles iguales a 256
    de distancia): hay que modificar la carga de mapas del juego;
  - la caja de diálogo se duplica en los laterales y su sombra no llega a ellos;
    `wsbg3=off` con `igwin` `all` u `outside and always` no lo corrige;
    con `igwin=none` los laterales quedan negros.

## RAM (versión española)
Verificadas escribiendo valores y viendo el cambio en el menú, con Sion solo:

| Dirección | Tipo | Dato |
|---|---|---|
| `$7E0C08` | u16 | PV actuales |
| `$7E0C0A` | u16 | PV máximos |
| `$7E0C0C` | u8 | PM actuales |
| `$7E0C0D` | u8 | PM máximos |
| `$7E091B` | u16 o más | Dinero (Ragu) |

Ampliado con los códigos de [libretro-database](https://github.com/libretro/libretro-database),
hechos para la ROM japonesa. La traducción conserva las direcciones comprobadas.

Ficha de personaje: `$7E0C00 + $80 * n` (n = 0 a 3).

| Desplazamiento | Dato | Personaje 1 en español |
|---|---|---|
| `+$05` | Nivel | Leído: 1 |
| `+$06` u16 | EXP para subir | Leído: 33, igual que en Estado |
| `+$08`, `+$0A` u16 | PV actuales y máximos | Probado |
| `+$0C`, `+$0D` u8 | PM actuales y máximos | Probado |
| `+$10` a `+$13` u8 | Fuerza, agilidad, velocidad, espíritu, sin equipo | Probado |
| `+$20` a `+$23` u8 | Los mismos con el equipo: los que muestra Estado | Leído: 12, 5, 7, 4 |
| `+$1F`, `+$34`, `+$37` u8 | Ataque, defensa y defensa mágica | Leído: 27, 11, 3, igual que en Estado |
| `+$01` (5 bits) | Clase: nombre en `$C3:2EE0`, 12 letras | Probado: también cambia el dibujo |
| `+$39` | Nombre en `$C3:1608`, 12 letras | Probado del 0 al 16 |
| `+$26` bit 5 | Maldición que reduce los atributos a la mitad | Probado |

El juego suma el equipo en `$C0:6385`-`$C0:6666`. Los nombres 0 a 3 los elige el jugador y salen de la RAM:
`$7E:FCD0`, 8 letras (española), o `$7E:09B4`, 6 (japonesa). El código de `$C0:267B` dice cuál.

- `$7E091B`: dinero, al menos 24 bits.
- `$7E0923`: combates aleatorios. Probado: con 0, ninguno en 436 pasos; sin el truco, a los 14.
- `$7E075D`, `$7E075F`: mandos; el bit `$80` es el botón B (correr). Forzarlo mantiene B
  pulsado, así que puede interferir en los menús.
- `$7E0E23` u16: parece la posición X en píxeles. +48 andando y +80 corriendo en 48 fotogramas.

Lista de trucos con su estado: `data/trucos.json`.

- `$7E092F`: tiempo pasado; la tabla `$E2:E700` lo convierte en los días del menú (uno cada 16). Probado.

Letras de la ROM japonesa: hiragana desde `$2A`, `$7A` es `ー`, katakana desde `$7B`, `A` es `$E6`, cifras desde `$20`.

## Funciones pedidas
| Función | Estado |
|---|---|
| Estados de guardado | Hechos: 6 ranuras, con el disquete o en el menú de pausa (L2). `.exit`: el de salir o pasar a segundo plano, para *Continuar* |
| Velocidad X1 / X2 / X3 | Hecha: fija en el menú; R2 sube un paso mientras se mantiene |
| Rebobinado | Hecho: mantener L3. Un estado cada 6 fotogramas, 96 MB como máximo |
| Trucos | Hechos: 34, en el menú de pausa |
| Idioma | Hecho: español o japonés desde la ROM japonesa |
| Imagen | Hecha: Original, Píxel HD, CRT, Suavizado HD y LCD (12 filtros) desde el menú de pausa |
| RetroAchievements | Hecho, modo softcore. Falta comprobar el hash |
| Portada y reproductor | Hechos: logo y música salen de la ROM (`cpp/rudra_stage.h`) |
| Mapas en 16:9 | Hechos (`cpp/wide_map.cpp`). Falta probar combates y zonas posteriores |
| Mapa del mundo | Hecho (`cpp/map_store.h`, `rudra_map.dart`): pestaña del panel |
| Objetos, equipo y mantras | Hecho (`cpp/rudra_battle.cpp`, `rudra_bag.dart`): lo que enseña el menú del juego |
| Combate | Hecho (`cpp/rudra_battle.cpp`, `rudra_battle.dart`): vida, debilidad y mantras útiles |
| Una pantalla | Hecha, con la portada adaptada |
| Jugar con el dedo | Hecho (`cpp/touch_play.h`): sustituye a los botones en pantalla |
| Cambiar las pantallas | Hecho (`CardDeal.kt`, `EdgeSwipe.kt`): deslizar por el lado derecho. Zona de 56, 110 o 170 dp (un tercio de la pantalla como mucho), 40 dp de recorrido y hasta 45°. A más de 56 dp del borde, en menos de 0,7 s: más lento, el dedo guía al personaje. Con el panel, tres cuartos de la zona y 48 dp, por las listas; y hacia abajo, desde cualquier punto de los 90 dp de arriba. El gesto «atrás» del móvil se aparta de ese borde |

Hecho significa programado y con pruebas. En un Android 13 virtual (x86_64, sin aceleración) se ha
visto: elegir la carpeta, portada, cambio de idioma, de imagen y de tema, menú de pausa, carga de un
estado, panel con datos reales y segunda pantalla. No se ha podido juzgar ahí ni la velocidad ni el
sonido. También se ha probado en una AYN Thor, en un Samsung Galaxy S26 Ultra y en otros dispositivos Android.

Los 12 filtros se han dibujado en un PC con OpenGL ES 3.2 y el mismo código. En el Android virtual
(OpenGL ES 3.0) Pixel AA sale en negro sin dar error: la app lo detecta y muestra la imagen sin filtro.

Rebobinado medido con el juego real en un PC: 100 de 100 imágenes idénticas al volver
atrás, 5,9 MB por minuto en un mapa tranquilo.

### Idiomas
- Hay que elegir la ROM japonesa sin parchear. Los parches `.ips` o `.bps` se buscan en la
  carpeta de ROMs; su nombre debe contener `rudra` o `rudora`.
- El idioma se reconoce por el resultado: título `RUDRA AGTP` y la primera letra de la primera clase (`$C3:2EE0`):
  C de Cazador, español; H de Hunter, inglés. CRC32: español 1.02 `A097D8B5`, inglés 2.10 `2D7BD150`, 2.00 `5B029EDB`.
- El parche inglés 2.00 está hecho para ROM con cabecera de copiador: cada parche se prueba sin ella y con ella.
  Los dos ingleses se diferencian en 106 bytes. Con los dos en la carpeta gana el más nuevo.
- Nombres, objetos, clases, sitios y descripciones están en las mismas direcciones que en el español. `$35` es el
  apóstrofo y `$38` el guion.
- `-P ownGame=<carpeta>` admite solo parches: así se compila el APK que se reparte, que los lleva dentro y pide solo la ROM.
- Los menús van en el idioma del juego (`AppConfig.menuTag`), salvo que se fije otro en Ajustes.
- Quién manda en el mapa: `$7E:1FE9` vale `$014A` cuando es el jugador (vuelta del bucle, en la pila) y otra cosa en las
  escenas, igual en los tres idiomas. De ahí sale cuándo se ve el botón ≡.
- Cada idioma guarda partidas y estados aparte.

RetroAchievements: juego 367, 80 logros y 500 puntos según el buscador (página no
leída). MD5 de nuestra ROM española: `b4af6c70b31b64723ac5971253ded204`. Falta saber si está admitido.

### Portada y música
- Los temas se piden por el buzón `$7E0792` (cantidad, orden, tema, volumen u16) desde la pantalla de
  nombres, que se usa como sala: `$9B` silencia y `$44, tema, $FF18` lo hace sonar.
- Tema activo: `$7E0084`. Temas `$01` a `$40`, sin `$1D` ni `$2E`. No se sabe qué título de la banda
  sonora corresponde a cada número.
- La portada es el fotograma 8200 de la introducción (ya está completa en el 8100). Prepararla sin dibujar lo que no se ve
  (`dsnes_blind`) cuesta 13 s en un PC en vez de 30, con la misma imagen; luego se guarda en `cache/rudra-titles`, para todas
  las versiones de la app. La sala, que es un estado del núcleo, se rehace en cada versión.
- La ilustración (`tools/dibujo_portada.py`) se ve al menos 3 s al abrir, sin música.
- *Continuar* solo sale si el `.srm` es igual al que había al guardar `.exit` (`.exit.sram`): cargarlo desharía un guardado posterior.
- Al salir de la sala se recupera la partida: 120 fotogramas después la imagen es idéntica.

El logo en español (`cpp/title_logo.h`) deja «Rudras» y compone «El Tesoro de los» con las letras rojas de «Treasure
of the»; la E, la d y la l salen de trozos de la T, la o y la h. Solo actúa si reconoce esas letras en la imagen. El
archivo `.logo` es para la primera página de la app.

### Luz y contornos

Filtro propio en `assets/shaders/rudra/`. El núcleo marca de qué capa sale cada punto (byte libre del píxel, cambio
hecho por CMake en una copia de `ppu-fast/line.cpp`): 4 y 5 son personajes y las líneas en alta resolución son ventanas
de texto, comprobado en combate, diálogo y menús. `tagLayers` lo pasa al alfa. Pasos: contornos ×2 dos veces (regla
Scale2x), brillos, difuminado, escena (color del cielo, luz media y parte negra, con cambio lento) y luz final. Al aire libre la luz es
pareja y los bordes quedan como en el juego (55,3 → 56,4 de media en el castillo); solo las habitaciones rodeadas de
negro llevan luz de lámpara. Dibujado con librashader en un PC con OpenGL ES 3.2; en el Android virtual (ES 3.0) sale en
negro, como Pixel AA, y la app muestra la imagen sin filtro.

### Mapas en 16:9
El juego no se modifica. Tras cada fotograma, `cpp/wide_map.cpp` dibuja dos franjas de 44 píxeles leyendo el
mapa completo que el juego deja en RAM. Solo lo hace si las casillas en pantalla coinciden con ese
mapa. Si no coinciden (combates, menús), los lados llevan la luna y la torre de la introducción, que la
app captura de la ROM al preparar la portada (`rudra_stage.h`, archivo `.side`). La luna sale en el fotograma 1440 en
español y 1219 en japonés; se detecta por su color. Sin captura se dibuja solo su cielo nocturno (`nightSide`). Siguen los
fundidos del juego y quedan negros en la portada y antes de haber grupo.

Estructura de cada fondo n (0 a 2) en `$7E0F00 + $100 * n`:

| Desplazamiento | Dato |
|---|---|
| `+$13`, `+$14` u8 | Ancho y alto en bloques de 16x16 |
| `+$15` u16 | Dirección del tilemap en VRAM (`$2C00`, `$3000`, `$3800`; 32x32) |
| `+$17` u16 | Rejilla en `$7F0000`: un byte por bloque |
| `+$19` u16 | Tabla de casillas desde `$7F6C00`: 256 palabras por esquina (arriba izq., arriba der., abajo izq., abajo der.) |
| `+$23`, `+$24` u8 | Columna y fila de la esquina superior izquierda |
| `+$93`, `+$95` u16 | Cámara, en 1/16 de píxel |

Las columnas nuevas las carga `$C11868`-`$C11930`, con el búfer en `$7FA600`.

- Comprobado en un PC, en el castillo y sus interiores: las franjas, prolongadas hacia dentro, son
  idénticas a la imagen del juego en 40 columnas de cada lado, con la ROM española y la japonesa. Con un
  diálogo abierto coincide todo menos las líneas de la caja.
- En el mundo exterior el mar es el fondo 3, con un dibujo que se repite: las franjas lo prolongan fila a fila si
  se repite, para no copiar cajas de texto.
- Coste en ese PC: 3 a 4 ms por fotograma. Sin medir en una consola.
- El juego quita a los personajes al salir del 4:3. `wide_people.h` cambia seis bytes en memoria: `$C1:4B47` (personaje,
  ahora de -64 a 320) y `$C1:324F` (cada trozo, de -64 a 304). El bit 7 de `+$06` de su ficha es "fuera de pantalla".
  Como mucho se han visto 34 sprites a la vez en los 512 mapas; caben 128.
  `$C1:4AF2` manda al otro extremo del mapa a quien esté a más de 48 píxeles a la izquierda: ahora son 72. Comprobado andando por los 512 mapas.
- `$7E0A30` bit `$10`: la cámara se para en el borde del mapa. Si está a 0, el mapa da la vuelta y se dibuja más allá.
  Al cruzar una puerta ya trae el valor del mapa siguiente mientras se ve el anterior: `cameraStops` guarda el leído hasta que la pantalla se apaga.
- La tercera capa del mundo (nubes) mide 512 de ancho: `roundRows` la prolonga aparte.

### Nombres de lugares
- Tabla en `$C3:6000` de la ROM española, 24 letras por nombre (mayúsculas ASCII + 165, minúsculas ASCII + 107):
  1 Heg, 13 Avdol, 16 Babel, 19 Castillo Cryunne, 84 Shumisen... Más de 90 lugares.
- Falta saber qué número de lugar corresponde a cada escenario (`$7E0A27`). La pantalla de guardar no lo muestra.

### Mapa del panel
- El juego no trae mapa: ni botón en el mundo exterior ni opción en el menú (probado al principio de la partida).
- `$7E0A27` (10 bits): número de escenario. Del 0 al 9 están los del mundo (96x96 bloques): 0 arriba, 1, 2, 4, 5 y 6
  abajo, 9 bajo el mar. Cambiarlo justo al cruzar una puerta lleva a cualquiera: así se han visto.
- `$7E0E3E`, `$7E0E3F`: columna y fila del personaje. Comprobado al andar.
- Se dibujan a 8x8 píxeles los bloques vistos, y la zona completa (16x16) con una cuarta parte vista. El mar va en
  un color liso porque el juego lo hace con otro fondo.
- Se guarda por idioma en `files/emu/maps/`. No depende de la partida: al empezar otra sigue explorado.
- Los mapas se reconocen por tamaño y contenido (hasta un 2 % distinto): las variantes de un mundo comparten lo visto.
- Al cargar un estado dentro de un sitio, la posición no se sabe hasta salir al mundo.

### Objetos y equipo del panel
- `$7E0800`: cantidad de cada uno de los 256 objetos; 240 si no hay. Los de usar empiezan en el 232.
- Equipo en la ficha del personaje: `+$16` arma, `+$17` escudo, `+$18` armadura, `+$19` yelmo, `+$1A` otro.
  Comprobado cambiándolos y abriendo el menú Equipo.
- Nombres en español: `$C3:4000`, 13 letras (`.` es espacio y `-` es punto). Descripciones: tabla de 16 bits en
  `$C0:398B` hacia el banco `$F0`. En japonés, nombres en `$C3:0000`, 8 letras; las descripciones llevan kanji y no se leen.

### Combate del panel
- Enemigos en `$7E0E00`, 128 bytes cada uno, con la misma ficha que los personajes (`$7E0C00`): `+$05` nivel,
  `+$08` PV, `+$0A` PV máximos, `+$40` elemento (1 fuego, 2 agua, 4 rayo, 8 viento, 16 luz, 32 oscuridad).
- Daño (`$C2:D241`): x1,5 con el elemento opuesto, x2 si es con arma, mitad con el mismo.
- Resta de vida: `$C2:D38A`, con el daño en `$A5` y quién lo recibe en `$5F` (menos de `$200`, un personaje).
- Victoria: `$C2:EB3F`, con la experiencia en `$B0`. Hueco libre para código en `$C2:A033`, 461 bytes. Todo igual en las
  dos versiones. De ahí salen los trucos de doble experiencia (163 → 326 en el mensaje) y mitad de daño (32 → 16).
- Combates aleatorios: `$C1:3846` descuenta un paso de `$7E0923` y al llegar a 0 empieza el combate. Se sortea en
  `$C2:F0F0`, que usa los bits 5 y 6. El truco de la mitad de combates usa el bit 7 para descontar un paso de cada dos.
- Tabla en la ROM: `$E3:0000`, 50 bytes por enemigo, 255 enemigos (0 a 254; hasta la 1.8.6 se
  leían 215 y los demás no salían en el panel); nombres en `$C3:0808`, 8 letras. Igual en japonés y español. Las traducciones
  muestran otros de 12 letras, en `$C3:700C`.
- Mantras escritos: `$7E:E200`, 32 bytes; el nombre en `+$00`, o en `+$1A` en japonés. Nombres enteros otra vez en `$7E:E600` (12 bytes; 6 en japonés). `+$06` elemento (solo los de daño), `+$10` potencia, `+$16` coste, `+$18` efecto.
- Frase del efecto: `$DC:BE97` + efecto da un número, y la tabla `$C0:72F4` su sitio en el banco `$F0`.
- Comprobado en dos combates (uno y dos enemigos). Agua se deduce por descarte; los demás los nombra el juego.
- Menú (`battle_hands.h`): `$7E0BD4` fase (1 órdenes, 2 mantras, 3 objetos, 5 a quién), `$0BB9` de quién es el turno,
  `$0BBD` fila, `$0BBE` página de cuatro (en la fase 5, 1 enemigos y 0 grupo). El panel lee el cursor y manda pulsaciones.
- Orden de los turnos (`$C2:AC3B`; 85 rondas predichas de 85): se decide al empezar la ronda, de mayor a
  menor velocidad (`+$22` más el modificador con signo `+$76`, y 5; de 1 a 255). En el grupo, nadie va antes que quien
  tiene delante en la formación (`$7E091A`, 2 bits por puesto): si es más rápido, se le baja a uno menos. Los empates entre
  bandos son al azar (`$E0:AD57`); en el mismo bando, por puesto. Con los
  parches inglés y español, `$C2:C3B3` y `$C2:C446` guardan en `+$76` de un enemigo el número del ataque elegido (en
  japonés, en `+$70`, que nadie más usa; se lee en `$C2:DE3B`): en la ronda siguiente cuenta como velocidad (74 lo hace
  muy rápido, 192 es -64), y borra los efectos sobre su velocidad. Lo movieron porque el nombre del mantra, más largo, llega
  ahora a `+$75`. La corrección, siempre puesta, lo lleva a `+$7D`, que no usa nadie (`kFairTurns`): tres bytes.
- **Mantras largos** (español 1.02 e inglés 2.00): las letras 11 y 12 caen en `+$74/$75` (fuerza y agilidad) y se quedan todo el
  combate; un mantra corto pone ahí ceros y borra las mejoras. Medido: 83 de daño, 55 tras un mantra de 12 letras, 82 corregido.
  El inglés 2.10 guarda el nombre en `$7E:FF00+$10*n` (ganchos en `$C2:2B27`, `$C2:C366`, `$FF:D9D0` y `$FF:DA00`); `kMantraNames`
  lleva ese código a los otros. Pero `$7E:FF00` es parte de la partida guardada (mantras 29 a 32 de la tercera ruta y primeros de la cuarta):
  desde la 1.9.5 va a `$7E:EE00`, libre, también en la 2.10 (`kMantraPlace`). La 2.10 también cambia una máscara en `$C0:41DF` y `$C0:4278` (`$0703` → `$0707`): sin estudiar.
- Combate automático: elige Atacar para todos. Se para si alguien baja del 25 % de sus PV o si se pulsa un botón.

### Diálogos y lugar (`rudra_text.h`, `journal.h`)
- `$7E:C000` tiene la caja hasta un `00`: `04` línea, `05` caja nueva, `06` espera a A. Los menús usan el mismo sitio sin `06`.
  Una conversación entera se carga de una vez: la de Foxy ocupa 1224 bytes. Tras el `00` hay otros datos que cambian siempre.
- `$7E0B98`: último nombre de sitio enseñado; tabla en `$C3:6000` (24 bytes) o `$C3:1008` en japonés (12 bytes). Desde el
  96 son partes de un sitio («Planta 2»).
- En japonés los diálogos llevan kanji y no se leen.
- Una frase que ya está entre las tres últimas se mueve al final, no se repite. Si se habla otra vez con la misma persona la
  memoria no cambia, pero ya era la última.
- Mantras nombrados (`mantra_words.h`): el juego los escribe entre comillas (`$39` y `$3A`), a veces con una letra borrada (`?`, `$1B`). Se
  sacan de la ROM los que van así y los de su lista (`$FF:000C`, 12 letras cada uno), y solo cuentan esos. Los gritos y rótulos también van
  en mayúsculas, pero ninguno coincide, ni en español ni en inglés. La `?` es una sola letra: `BRA?AM`
  encaja con una sola palabra del diccionario (`$FF:4200`), así que BRA y AM no van sueltos.
- De cada uno se guardan los tres primeros textos que lo nombran (`h`, palabra, textos separados por `$1E`).
- Prefijos y sufijos (`isAffix`, `rudraAffixes`): los que enseñan los personajes. Entre comillas cuentan como los mantras; sin ellas, solo si van
  varios seguidos. Medido con el juego: con IG, fuerza 10 a uno; LUS 20, TOME 35, REX 55, TIO 80; a todos, NA 10, MEL 20, RANDE 35, NATES 55.
  Con LEF (cura) suben igual hasta TOME y RANDE; REX, TIO y NATES ya no. De GON y MIM se pone lo que dice el juego.
- Más de 32 mantras (`mantra_reserve.h`): el registro (32 bytes) y el nombre entero pasan a la reserva de los apuntes de la partida, quinta
  sección del archivo (si falta, es de 1.8.1 o antes). Con la opción, al llenarse la lista cede su sitio el último, salvo que acabe de escribirse.
  Solo andando: en un combate o en el menú el juego puede estar usándolos. Los que están en la lista se quitan de la reserva.

### Apuntes de cada partida (`notes.h`)
Mapas, zonas, cuaderno y bestiario van juntos en un archivo por partida guardada, con una marca (FNV-1a) del guardado al que pertenecen:
si no coincide, es como si no hubiera. Junto a cada estado, `<estado>.notes`; los de los dos huecos del cartucho, `maps/<juego>.map.notes-<marca>`
(quedan los 24 últimos).
- Cartucho: byte 0 y dos huecos de 4095 bytes en `$0001` y `$1001`. El que se juega está en `$7E:9001`: todo `$FF` si nunca se ha guardado,
  o todo ceros si se empezó con «Nueva partida». Al arrancar la consola también son ceros, pero entonces no hay fichas en `$7E:0C00`.
  Hasta la 1.8.8 no se miraban las fichas, y en una partida nueva los apuntes se vaciaban sin parar hasta guardar en el menú del juego.
  Al cargar está ahí antes que el grupo, y así se sabe cuál es.
- Los de un estado se escriben antes que él, en `<estado>.notes-next`: si la aplicación se cierra a medias, cada estado sigue con los suyos.
- Hasta la 1.8.0 eran comunes (`.map`, `.diary`, `.rooms`). `shareOldNotes` da una copia a cada guardado que haya y los borra. Pasa otra vez al
  restaurar una copia antigua, que los trae.
- La reserva de objetos (`reserve.h`) ya iba por partida: su número viaja dentro del guardado.

### ¿Por dónde iba? (`recap.h`, `journal.h`, `Recap.kt`)
Sin IA ni internet: frases literales del juego, elegidas por reglas entre las 40 últimas. Suman puntos las que dicen qué hacer (lista de
expresiones en español e inglés), nombran un lugar o a alguien; restan las preguntas, las condicionales y las viejas. En japonés no hay frases.

Una partida del juego lleva dentro las historias de los cuatro, así que cada frase y cada lugar lleva la suya (`dsnes_rudra_story`: 0 Sion,
1 Dune, 2 Surlent, 3 Riza, 4 varios juntos) y su día; solo cuentan los de la historia que se juega y no posteriores a su día. Líneas del cuaderno:
`p` historia y día de las `t` que siguen, `r` lugar, `l` niveles antes y ahora, `n` hora y enemigos antes y ahora.
«La última vez» se cierra al pasar algo nuevo tras seis horas sin jugar. El aviso sale tras 24 h, solo al cargar desde la portada.

### Retratos (`faces.h`)
- Tocar una cara abre la página de ese personaje. En el combate, para elegir a quién, sale la figura del juego (`fighter_art.h`).
- Los pintados van en WebP sin pérdida: en PNG, el Android virtual daba «Could not decompress image» aunque en el ordenador se vieran. Sin aclarar si pasa en otros.
- Los pintados son 15 imágenes por clase en `app/assets/faces`, todas a 64x80 puntos (guardadas a 256x320) y 44 colores, para que
  el punto sea del mismo tamaño en todas. Una nueva tiene que seguir esa medida.
- Figuras: clases 0-4 en `$C0:9C30` + `$300` por clase, 5 (24x32) en `$C0:AB30`, 6 en adelante en `$C0:B130`; colores en `$C0:CC30`.
- Quién puede ir en el grupo: fichas iniciales en `$C3:85FA`, 22 bytes cada una (`+$01` clase, `+$05` nivel). Son 13:
  Sion, Foxy, Ture, Ramyleth, Surlent, Legin, Sork, Lolo, Riza, Garlyle, Pipin, Marina y Dune. Además, Surlent en los
  cuerpos de Rostam y Huey (clases 13 y 14; con el bit `$20` el nombre sigue siendo Surlent). Las 15 figuras coinciden
  con las que pinta el menú del juego. Las clases 15 y 16
  son Rostam y Huey de verdad, al empezar la historia de Sion: llevan la cara de la 13 y la 14 (`faceOf`; el juego usa la
  misma figura, tabla en `$C1:21B5`). El menú del juego no la tiene preparada y ahí pinta otra. Salen de las fichas de Foxy
  y Ture, y su nombre (`+$39`) se queda en la memoria hasta cargar partida: el panel usa el de la clase (`nameOf`).
- Las figuras de los combates se montan en el dispositivo; no hay ninguna imagen del juego en el repositorio.

### Equipo y menú sin enseñarlo (`gear.h`, `menu_hands.h`)
- Armas, id 1-104: `$DC:6B97` + id*18. `-1` bit `$40`, a dos manos (sin escudo); `+0,+1` clases que la llevan; `+2..+4` tipos de
  enemigo que busca; `+10` sube y `+11` baja un atributo; `+12` ataque; `+14` cómo suma la fuerza (`$47` doble, `$42` una vez, `$33` espíritu).
- Lo demás, id 144-231: `$DC:5EF9` + id*14. `-1` sitio (`$40` escudo, `$20` armadura, `$10` casco, `$08` otro); `+7` sube, `+8` baja,
  `+10` defensa, `+11` defensa mágica. Los que suben o bajan: 4 bits de atributos y 2 altos con cuánto (1, 2, 4, 8).
- Ataque = arma + su parte; defensa = suma + (fuerza + velocidad)/4; mágica = suma + espíritu/2. Igual que el juego en las 188 piezas.
- Menú: `$0BC8` pantalla (1 mantras, 3 equipo), `$0BB9` de quién. «Quitar» está solo en la página `$FF`, antes de la primera.
  Un arma no se quita, solo se cambia. La mano que elige para quién es un mantra empieza en quien lo dice.
- Un mantra sirve fuera del combate si `$7E:E200` + n*32 + `$17` (y `$3F`) es `13`, `1B`, `1E`, `1F` o de `22` a `26`; `+$19` bit 0, para todos.

### Bestiario (`bestiary.h`)
- Se apunta al tenerlos delante; el dibujo, cuando el combate pide órdenes. Los dibujos van en `<juego>.beasts`, comunes a todas las partidas; a quién se ha visto va en los apuntes de cada una.
- `$E3:0000` + n*50: `+0..+2` tipos. `000002` planta, `000008` volador, `000010` bestia, `000020` máquina o piedra, `000040` no muerto,
  `000100` humano, `000800` reptil, `001000` acuático, `400000` gigante, `800000` espíritu. Los nombres son nuestros: salen de las
  descripciones de las armas que los buscan y de ver los dibujos. Sin aclarar: `000001`, `000004` y `000080`, que no se enseñan.
- El juego no describe a ningún enemigo. Hay 255 clases (0 a 254): las que comparten nombre van en la misma ficha.
- Formaciones: `$DC:B392` + n*8, con las dos clases en `+5` y `+6`.

### Mapa del panel
- El mundo enseña los nombres de los sitios vistos (`world_signs.h`), relleno el que se ha pisado y hueco el que no. Tocar manda a
  quien juega hasta allí.

### Partidas guardadas
- *Opciones → Partidas guardadas* es el único sitio para importar y exportar. Al importar, `.rudras` o guardado del cartucho
  se distingue por el contenido, no por el nombre (`DsnesBackup.isBackup`, `SaveFile.of`: admite relleno, copias repetidas y cabecera).
- 8 KB del cartucho en `files/emu/saves/<rom>.srm`. bsnes solo lo escribe al cerrar; la app también al pausar y al
  guardar sola. Al importar queda el anterior como `.srm.before`.

### Personajes de la Enciclopedia (`cast.h`)

- Figuras de los mapas: `$CA:0000 + figura*3` apunta a sus dibujos, sin comprimir, 32 bytes por trozo de 8x8. Los primeros son la persona de
  frente: en la gente (16x24), por filas, 0 1 / 4 5 / 2 3. Las grandes tienen otro orden (`Shape`), sacado de lo que pinta el propio juego.
- Colores: `$D4:E200 + paleta*30`, quince de 15 bits. Las siete paletas de cada escena, en `$CC:E000 + (escena-1)*7`.
- Personajes de cada escena: `$CC:E700 + (escena-1)*2` lleva a fichas de 9 bytes en `$C3:B800`: byte 0, paleta en los bits 5 a 7; byte 2, figura;
  bytes 4 y 5, su guion en el banco `$C4`; bytes 7 y 8, columna y fila (el bit 7 de la fila marca la última).
- Clase del grupo → figura en `$C1:21B5` y paleta en `$C1:21D5`. Todo está en el mismo sitio en japonés, español e inglés.
- Quién es cada uno: `rudra_who_N` en `lib/i18n`, con N su número en `cast.h`. Sin contar la historia. En el guion, los del grupo salen como
  `$12 N`, con N su lugar en la lista de nombres (`$C3:1608`), y no el de su clase ni el de su figura.
- Se apunta a quien habla («Nombre: …») o entra en el grupo (`Journal::meet`), en las notas de cada partida. En japonés no se leen los
  diálogos: solo sale el grupo. De quien no se sabe el dibujo no se enseña ninguno.
- El número de cada uno en `cast()` va en las partidas guardadas: los nuevos, al final.

### Comodidades
- Texto rápido: `$C0:2DFA` de `D0` a `80`, como con A mantenida. Medido: 88 → 22 y 102 → 26 fotogramas.
- Más de nueve (`reserve.h`): el límite está dentro del juego. Se deja en 8 y lo demás va a un archivo con un número que
  viaja en las cantidades 238-240, que el juego no usa pero sí guarda, para que cada partida tenga su reserva.
- Usar un objeto (`use_item.h`): se recorre el menú del juego sin enseñarlo, se vuelve al estado de antes y se copian
  solo el grupo y la bolsa. Tarda en torno a un segundo.
- Guardado automático: tres archivos por turnos, al cambiar de mapa si pasó un minuto o cada cuatro.

### Jugar con el dedo (`touch_play.h`)
- Convierte toques en botones, sin tocar la RAM salvo en el teclado. Las normas de paso están en `$7F8400` + bloque × 2,
  16 bits, para las dos capas. En interiores, `$0200` se entra hacia la derecha, `$0100` hacia la izquierda, `$0400` hacia
  arriba, `$0800` hacia abajo, `$4000` puerta o marca, `$0040` puerta cerrada que se abre al entrar. Los cuatro bits bajos son la altura, y el juego recuerda la
  última en `$0E41` (`$C1:34FA`, tabla en `$C1:3484`): 0 y 8 pasan siempre; 1, 2, 9 y 10 si la recordada es 0 o comparte bit; 6 y 14
  desde la 2; 15 (puente) desde cualquiera menos la 1, y no cambia la recordada; el resto no.
  Muchas marcas `$4000` no llevan a ninguna parte: avisan a la historia de que se ha pasado. La ruta las cruza solo si no hay otra.
  En el mundo (escenas 0-9) se pisa si hay algo en `$0019`, y una entrada lleva `$8000` y `$0400` a la vez.
- La capa sobre la que se anda la dice `$7E:0E21` (`$0F00` la primera, `$1000` la segunda, en unos treinta escenarios): de su ficha salen
  la rejilla (`+$17`) y el tamaño. Leer siempre la primera era lo que rompía el toque en esos sitios.
- Un viaje sigue hasta llegar: aguanta los combates por el camino, cambia de ruta si algo cierra el paso y se rinde tras doce
  casillas que no ceden. Al empezar un combate el personaje se queda quieto antes del fundido: no es una pared (`over_`).
- Quien juega está en `$7E1200` y los demás desde `$7E1300`, 48 bytes cada uno: `+$00` el siguiente (0, el último), `+$06` bit 2
  si ya se ha ido (la ficha se queda donde estaba), `+$0B` bit 6
  si se choca con él (gente, cofres, estanterías), bit 0 si es un cofre, `+$0C` columna y `+$0E` fila en 1/256 de bloque.
- Lo que el juego mira antes de cada paso es `$7FA900` (un byte por casilla, fila × ancho + columna: cuántos hay en ella), en
  `$C1:3323`. La lista de `$7E1300` puede conservar a los de la sala anterior: para saber si algo cierra el paso, vale la cuenta.
- En las salas pegadas al borde de su mapa, la posición de la cámara da la vuelta (984 en vez de -40): de las
  posiciones posibles, vale la que deja a quien juega más cerca del centro de la imagen. Norma para todos los mapas.
- 16:9: la casilla de cada fondo se busca comparando la pantalla con el mapa. Un fondo casi vacío (sombras) coincide igual una
  casilla más allá, y sus laterales saltaban al andar (unos 20 mapas: 244-255, 256, 296, 390-396, 428-432). Los fondos con
  el mismo tamaño y la misma cámara usan la casilla del que no tiene dudas (`readLayers`), salvo que esté a más de dos.
- La casilla de la cámara (`+$23`) da la vuelta con quien juega, no con la cámara: a la izquierda de una sala de 32 dice 31 aunque la
  imagen empiece en 0. Hay que reducirla al ancho del mapa antes de decidir si se ha pasado el borde (era el lateral repetido).
- Un paso dura 16 fotogramas, 8 corriendo (B). El juego lee el mando justo al acabar cada paso, así que la ruta se calcula
  desde el bloque en el que se está entrando.
- Los cursores se reconocen por sus sprites: la mano son los caracteres 176 y 192 (al revés cuando señala a un enemigo), el
  marco de los teclados el 184, y las flechas de página el 186 y el 202. La mano se lleva paso a paso hacia el dedo; si un
  paso no acerca, se deshace. En combate parpadea: se recuerda 14 fotogramas. Si hay dos manos, manda la última de la lista
  de sprites: la otra es de la ventana de debajo.
- Preguntas dentro de un diálogo (códigos 9 y 10 del texto, con dos y tres respuestas): la flecha no es la mano de los menús. El juego espera en
  `$C0:2F37` y `$C0:2F5C` con `$0B26` en el código; `$0B2B` es la respuesta marcada y `$0B3A`, dónde va la primera flecha en la pantalla de
  letras (`$6C00`). Tocar fuera de las respuestas no hace nada. Hasta 1.8.2 cualquier toque era una A y aceptaba la marcada. Igual en todas las ROM.
- Teclado (nombres y mantras, igual en los dos idiomas): `$0BBD` es la tecla y `$0BBE` vale 1 en las opciones de la derecha.
  El cursor se deja junto a la tecla y se empuja una vez, para que el juego lo dibuje, y luego A. Los toques hacen cola.
- «Escribir»: `$0BC8` vale 2 en esa lista. A coge una palabra (`$0BDA` = 1) y otra A la abre; Y la coge para copiarla
  (`$0BDA` = 2). La mano de lo cogido va justo detrás de la que se mueve, 4 píxeles fuera de la cuadrícula. `$0BCD` es el
  sitio del cursor en la palabra; L, desde el principio, lo lleva al final. En los nombres solo se escribe al final.
- `touch_text.h` cambia en la ROM en memoria la frase «Copia con el Botón Y.»: la carga `$C0:706A` (LDX) del banco `$F0`, y la
  nueva va en `$F0:7000`, libre en las dos traducciones. En japonés se queda la original.
- Y la frase de Solon con los espíritus (`$3BA492`, `tellSaying`), solo en español: en japonés es un dicho de adivinos (アタルモハッケ、アタラヌモハッケ).
  Las dos líneas nuevas ocupan lo mismo que las viejas, así que no se mueve nada.
- Botones propios en los menús del juego (`watchMenu`, `GamePicture.Extra`): «Salir» en el principal, y «Controles» y «Más opciones»
  en «Opciones». Se reconocen por la rejilla de ventanas de `$7E2000` (`$3C0` bytes; el menú principal japonés tiene la suya) y se dibujan
  encima, en huecos que el juego deja libres. Start, que ahí no hace nada en el juego, también los pulsa, y Select, «Más opciones».
- Mando en el mapa (`pad_play.h`): se invierte B mientras hay una dirección pulsada, y Select se convierte en X, o en B dentro
  del menú principal, durante 6 fotogramas por pulsación.
- Kotlin: `GamePicture` (imagen, toques y botón flotante), `EdgeSwipe` (deslizar por el lateral) y `CardDeal` (la baraja).
  Con dos pantallas, `BottomScreenController.raise` lleva el panel a la ventana del juego y pone el juego en la de abajo.

### Aspecto
Los menús imitan las ventanas del juego con código propio (`GameStyle.kt`, `GameWindow` en `app_theme.dart`).

### Colores de las ventanas
Diálogos, menús y combates dibujan sus ventanas en líneas de modo 5 con los mismos 16 primeros colores en las tres versiones:
4, 7 y 8 son el azul de dentro y 1 las letras. `dsnes_tint_line()` (`wide_map.cpp`) los cambia justo antes de dibujar cada línea,
solo si son los del juego, en la copia de la paleta de esa línea: la del juego no se toca. La llamada se mete en `line.cpp` con
CMake. El degradado de los menús es una resta de gris, así que sale igual en cualquier color. Colores en `WindowColors.kt`.

### Velocidad de los diálogos
El juego escribe una letra cada 4 fotogramas (`$7E:0B34`). «Rápida» es el truco de `$C0:2DFA`: una por fotograma, que es el máximo
del juego porque solo copia una letra a la pantalla en cada uno. Por encima, `rushText()` añade fotogramas que no se ven mientras
`TextRush` nota que el puntero del texto (`$7E:0B26`) avanza en cada uno: hasta 3 en «Muy rápida» y los que quepan mientras quede sonido preparado en
«Instantánea». En ellos `dsnes_hold_sound()` pone a 0 la frecuencia del SMP, y la música queda igual que sin acelerar.

### Tamaño del panel (`panel_scale.dart`)
Se compone a una medida cómoda (unos 640 puntos de ancho, 540 en vertical) y se escala hasta llenar la pantalla, sin bandas ni deformar.
La Thor (735x640) queda a escala 1. Mirado en 4:3, 640x480, 16:9, 4:1, 9:16, 1:1, 3:4 y 1920x1200, con el tamaño a 60, 100 y 160 %.

### Colores por efecto
`toneOfMantra` y `toneOfThing` (`rudra_battle.cpp`) sacan un tono del elemento o del número de la frase que explica el efecto, iguales
en todas las versiones. Los nombres y colores están en `rudra_mantras.dart` (`_tones`). Los objetos no tienen dibujo en el juego.

### Dibujos de los combatientes (`fighter_art.h`)
`$7E:1750 + n*$40` dice cuál es de cada uno: los cuatro del grupo y luego los enemigos. Se sacan de los sprites del combate la primera vez que pide órdenes, y no se repiten: después pueden estar parpadeando por un golpe.
Un enemigo hecho con el fondo y no con sprites se queda sin dibujo.

### Escribir mantras (`write_mantra.h`)
Lo hace el propio menú del juego, sin que se vea, y luego se recupera el momento anterior con el mantra nuevo. Solo andando por un mapa.

### Actualizaciones
`Updates.kt` lee la última Release (`releases/latest`), saca la versión de la etiqueta (`1.5.6`, `v.1.5.6`) y usa su primer `.apk`.
Comprueba el tamaño y la suma SHA-256 que da GitHub; la firma y la versión las comprueba Android. No envía nada del jugador.
Mira en cada arranque y avisa una vez de cada versión (`told`).
La etiqueta tiene que llevar el número de la versión, o no se ofrece.
La línea `**En breve:**` (`**In short:**` en los demás idiomas) del texto de la Release es lo que se ve en el aviso: una o dos frases, 240 letras como mucho.

### Sonido
`sound_queue.h`: no suena hasta tener 50 ms preparados, también después de quedarse sin nada; si se repite, guarda más (hasta 133 ms).
Al pausar se cierra la salida de audio y al volver se abre otra. Los fotogramas de más de X2 y X3 no se dibujan (la memoria del juego
queda igual, comprobado en cuatro estados, 1800 fotogramas cada uno) y se saltan si queda poco sonido.

### Copias .rudras
Al restaurar se recupera también el idioma del juego (`DsnesBackup.language`), porque cada uno tiene sus partidas. La copia
automática no escribe sobre una que no haya hecho esa misma instalación: la deja como `Rudras-anterior-<fecha>.rudras`.
Copias y restauraciones van de una en una (`disk`), para no reiniciar la aplicación con una copia a medias.

### Partida en la nube
Un solo archivo `.rudras` que el jugador elige con el selector de Android (`Cloud.kt`): sin cuentas, sin claves y sin ver nada más de su nube.
Lleva partidas, estados, diálogos y mapas, no los ajustes. En `manifest.json` van `lineage` (una marca por envío, la última primero),
el dispositivo, cuándo se jugó por última vez y quién va en el grupo. `CloudCopy.next()` decide con las marcas, no con el reloj:
- la nube sigue a la de aquí y aquí no se ha jugado: se ofrece; la de aquí sigue a la nube: se envía;
- las dos han seguido, o no tienen nada en común: se pregunta. Al salir del juego no se pregunta ni se escribe: queda para la próxima vez.

Una nube puede enseñar un rato lo que tenía antes. Si alguien escribe encima sin haberlo visto, a su copia le faltan las marcas de la otra,
y el dispositivo que la había enviado pregunta al abrirse. `CloudCopyTest` lo prueba con 3000 partidas al azar.
Lo que se cambia queda en `no_backup/previous` (diez como mucho): *Partidas anteriores*.
Se envía al salir y al apagar la pantalla o cambiar de aplicación, y además como trabajo de Android (`CloudJob`), que espera a que haya red.

### Atributos del grupo
Ataque, defensa y los atributos con equipo valen 0 hasta que el juego los calcula, al abrir su menú o en el primer combate. El panel los oculta mientras tanto.

### Tutorial
`Tutorial.kt`: el juego espera mientras está abierto. Las páginas dependen del dispositivo (una o dos pantallas, con o sin mando, disquete visible, acceso directo o no).

### Acceso directo en pantalla
Botón de `GamePicture` que cambia `DeviceOptions.screenPad`. Es del dispositivo, no va en las copias. Va bajo el disquete, o a su lado si tapara la L (`PadLayout.roomOverL`). Como ≡, se esconde al usar un mando físico.

### Líneas negras de los cuadros de texto
El juego oscurece una línea entera donde empieza y acaba cada cuadro (8 y 65 arriba, 159 y 216 abajo, 191 en los combates)
para cambiar de modo gráfico sin que se vea. `dsnes_mend_lines()` (`wide_map.cpp`) busca, antes de leer cada imagen, las líneas
sueltas mucho más oscuras que sus dos vecinas y las vuelve a dibujar con los ajustes de la vecina que sea del mapa.

### Aviso de versión nueva
`Updates.kt` guarda lo encontrado en las preferencias, lo intenta cuatro veces y vuelve a mirar pasadas seis horas. Lo que se ve en la esquina de
la primera pantalla sale de ahí, aunque la respuesta de GitHub llegara cuando ya se estaba jugando.

### Mapa de la zona
- Al cruzar una puerta, `$7E0A27` trae el escenario nuevo unos 30 fotogramas antes de que se apague la imagen del anterior. `sceneShown()`
  espera a la oscuridad; antes se apuntaban casillas de una sala en otra, o se vaciaba si los tamaños no coincidían. Por eso los mapas de
  zona anteriores (`RRM1`) no se leen.
- Los escenarios sin combates al azar (`$7E0A41 & 15` = 0) se marcan enteros al entrar: todo lo que se vería andando desde el grupo
  (`TouchPlay::walkable` y `RoomStore::walk`). Incluye alguna sala de mazmorra sin enemigos.
- Una puerta toma el nombre que el juego escribe al cruzarla (Tienda, Hotel, Bar…). Si no escribe ninguno, desde un pueblo y a un sitio de
  menos de 300 casillas, es una «Casa».

### Mantras
- Borrar uno es dejar a cero su ficha (`$7E:E200`, 32 bytes) y su nombre entero (`mantra_names.h`), lo mismo que hace el juego al borrar la palabra en su menú.
- Estrellas (`strengthOf`, en `rudra_battle.cpp`): el poder (+$10) según la cuenta que usa el juego (+$14 & 15: 6 daño, 5 cura, 3 cambia
  atributos). El daño tiene seis escalones, 10, 20, 35, 55, 80 y 110; lo demás llega a unos 60. Medido con más de 400 palabras escritas en el juego.
  Los que solo surten efecto o no (estados, invencible…) no llevan estrellas. Hay palabras con poder 0 (BRASOA): hacen algo, por el espíritu de
  quien las dice, y llevan media. Tres con poder 0 suman 3 de daño, con 10 suman 25; con 100 de espíritu, 59 y 77.

- Nombre entero: `$7E:E600`. En las traducciones (12 letras) ahí solo caben los 16 primeros; del 17 al 32 están en `$7E:EF40`, y lo que sigue a
  `$7E:E6C0` es del juego. Hasta la 1.8.9 el Port no lo sabía: `mendNames` pone las seis letras de la ficha a los que quedaron sin nombre.
- Mantras y rutas (`story_mantras.h`): la partida guardada, que el juego tiene en `$7E:F000`, lleva cuatro rutas desde `$7E:F282`, de `$274` bytes. La que se
  juega está en `$0A25` (0 a 3). `+$118` vale `$FF` hasta que se empieza (la cuarta, todo ceros) y los nombres están en `+$1B4`; en las traducciones, los 16
  últimos en `$7E:FCF0 + $C0*ruta`. Cada ruta empieza solo con los suyos (`$C0:18F2`), y al cargarla `$C0:1A9F` rehace la lista a partir de los nombres. La
  cuarta no se elige: empieza dentro de otra y hereda su lista.
- El Port pregunta en el panel al empezar una ruta si las otras saben mantras que esta no (`RudraKeepDialog`; con una pantalla, el panel sale solo). Para traerlos
  copia los nombres, deja que el juego los calcule con su rutina (`$C0:1B20`, `dsnes_call`) sin que se vea y vuelve atrás con el resultado. En la lista quedan cuatro
  huecos; el resto va a la reserva. La respuesta va en los apuntes de la partida, sexta parte (`StoryAnswers`).
- Constructor (`rudra_maker.dart`): las partes salen de `RudraParts`, a partir de lo nombrado en los diálogos y de los mantras de la lista y la reserva.
  Con `?` cuenta lo que hay a cada lado. Un mantra propio sin lexema conocido sale entero como lexema. Con kanas se escribe la palabra entera.
- Las partes que guarda el jugador (`RudraOwnParts`) son de la aplicación, no de una partida: van en `rudra_parts.gs` (dentro del archivo de exportar, no en la copia de la nube) y, en Linux, en `settings.json`.
- Orden del diccionario (`rudraByTone(worth: true)`): fuerza entre PM. En el combate sigue siendo por fuerza.
- Qué es una parte (`rudraRoots`, `rudraRealPrefixes`, `rudraRealSuffixes`): un lexema con su elemento, o un prefijo o sufijo que hace lo mismo con todos (o casi: `rudraUneven`)
  los lexemas. Lo que sobra de una palabra inventada no es una parte. Las de los cofres (`KO?TOW`) cuentan si cumplen eso. RAT, LEB y MEN son mantras
  enteros de tierra. GRAN va siempre con NA y LAR con MEL. El diccionario del juego (`$FF:4200`) tiene 16 bytes por palabra: 12 letras pegadas a la derecha y
  dos de puntero; que una parte no esté en él no quiere decir que no sirva.
- Lo que hace cada parte (`rudraPrefixes`, `rudraSuffixes`): medido escribiendo cada una con IG, AQU, SERE y LEF. Suman una fuerza fija al lexema,
  otra con LEF. Las que no se comportan igual con todos están en `rudraFickle`. Las que inventa el jugador se sacan de sus mantras.
- Solo se comparan los que hacen lo mismo (`sameAs`: tono, efecto y descripción). El juego puede cambiar el tipo al añadir algo
  (ANIMUS cura, ANIMUSIS es daño de fuego): entonces se avisa.
- Lista llena, cuál sobra (`RudraMantra.beats`): mismo tono, efecto y objetivo, con al menos la misma fuerza y sin gastar más. En lo que no es daño ni cura, además
  la misma descripción.

### Preferencias del dispositivo
`DeviceOptions` (`device.xml`): lo que no debe pasar de un dispositivo a otro. Fuera de los `.rudras`, de la nube y de la copia de Android.

### SteamOS (Linux)
- Nativa, sin Proton: Flutter para Linux con `lib/main_linux.dart`. El panel es el mismo de Android; lo que allí hace Kotlin está en
  `lib/desktop/` y contesta a los mismos canales desde Dart (`channels.dart`).
- `linux/native/` compila `dsnes_emu.cpp` sin cambios como `librudras.so`. `compat/` pone un JNI mínimo; `window.cpp` recoge la imagen (los filtros
  se dibujan con EGL sin ventana y se leen de vuelta), `sound.cpp` y `pad.cpp` usan SDL2, que va dentro. Dart la llama por FFI (`native.dart`) y
  `linux/runner/screen.cc` pasa la imagen a Flutter como textura.
- `pad.dart`: botones físicos → acciones. Una combinación, al completarse, retiene sus botones hasta soltarlos: lo que hicieran antes de completarse sí llega al juego.
- `steer.dart`: mueve el foco de Flutter por el panel; sin nada más en esa dirección, desplaza la lista. `RudraPad` es lo que el panel ofrece al mando
  (pestañas, atrás, puntero del mapa y zoom); en Android es nulo.
- Textos solo de Linux: claves `pc_`. Las `pc_rudra_X` sustituyen a `rudra_X` donde el texto de Android habla de tocar.
- Nada de GetStorage: escribe en Documentos. Los ajustes están en `~/.local/share/rudras/settings.json`, junto a `rom`, `saves`, `states` y `maps`.
- Los `.rudras` de Linux no llevan ajustes y dicen el idioma en `manifest.json`; Android, si no traen ajustes, conserva los suyos (desde la 1.8.6).
- El AppImage usa la GTK del sistema y, solo si falta, la que lleva dentro (`AppRun`). Pide glibc 2.38 (SteamOS 3.6 o posterior).
- `RUDRAS_WINDOW=1` la abre en ventana; F11 cambia. Teclado para probar: flechas, X/Z/S/A, Q/W, Intro, Mayús, Tab (panel), Esc (pausa).
- Pendiente: logros, nube y copia automática; probarla en una Steam Deck, sobre todo mando, sonido y teclado de Steam.

## Sin decidir

- Pasar al mapa del mundo los sitios del mapa que enseña el juego en el segundo pueblo, al consultarlo.
- Una sección «¿Qué hago ahora?» a partir de una guía en PDF.
