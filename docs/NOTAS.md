# Notas técnicas

## ROM y parche
- ROM japonesa: 4 MiB, sin cabecera, CRC32 `5D8CB7AC`, HiROM rápida, 8 KiB de SRAM.
- Traducción española 1.02 (IPS), aplicada sin cabecera: CRC32 `A097D8B5`.
  Título interno `RUDRA AGTP V2.0` (parte de la traducción inglesa de Aeon Genesis)
  y checksum interno correcto (`CC05`).
- Aún no se ha ejecutado en un emulador.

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

Pendiente: localizar en RAM PV, PM, mantras, equipo, enemigos y posición.
