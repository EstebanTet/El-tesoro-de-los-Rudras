# Notas técnicas

## ROM y parche
- ROM japonesa: 4 MiB, sin cabecera, CRC32 `5D8CB7AC`, HiROM rápida, 8 KiB de SRAM.
- Traducción española 1.02 (IPS), aplicada sin cabecera: CRC32 `A097D8B5`.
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
[DSnes](https://github.com/zhelon/DSnes) (GPLv3) ya tiene emulador integrado,
panel inferior para la AYN Thor, shaders y un prototipo de 16:9 con bsnes-hd
limitado a escenas de Modo 7. Cada juego es un JSON de direcciones de RAM en
`assets/profiles/` más un widget en `lib/profiles/`. Rudra no está soportado.

## bsnes-hd
- Con el PPU rápido, `bsnes_mode7_scale=disable` deja en negro los mapas (también con
  la ROM japonesa). Usar `1x` o más. DSnes pone `disable` cuando no hay 16:9: cambiarlo.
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

`$7E09B4`: nombres de los protagonistas, 6 bytes cada uno (leído, no probado).
Pendiente: resto del grupo, mantras, equipo, enemigos, día y posición.

## Funciones pedidas
| Función | En DSnes | Trabajo |
|---|---|---|
| Estados de guardado | Sí | Ninguno o ajustes |
| Velocidad rápida | x2 manteniendo R2 | Añadir x3 y modo fijo |
| Rebobinado | No | Nuevo |
| Trucos seleccionables | No | Nuevo |
| RetroAchievements | Sí, modo softcore | Comprobar hash |

RetroAchievements: juego 367, 80 logros y 500 puntos según el buscador (página no
leída). MD5 de nuestra ROM española: `b4af6c70b31b64723ac5971253ded204`. Falta saber si está admitido.
