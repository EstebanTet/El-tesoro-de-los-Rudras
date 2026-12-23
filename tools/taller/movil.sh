#!/bin/bash
# Maneja un Android (virtual o por cable) por adb. Sirve para probar los gestos y mirar el resultado.
#   movil.sh t X Y | k BUTTON_A | sw X1 Y1 X2 Y2 MS | w SEGUNDOS | s NOMBRE ...   seguidos, en una línea
#   movil.sh graba NOMBRE SEGUNDOS "input swipe ..."   vídeo, y una hoja con un fotograma cada 0,25 s
# Las capturas quedan en $TALLER. Segunda pantalla simulada:
#   adb shell settings put global overlay_display_devices 1240x1080/320   (densidad de 120 o más; «delete» para quitarla)
set -eu
: "${TALLER:?pon en TALLER una carpeta de fuera del repositorio}"
if [ "${1:-}" = graba ]; then
  adb shell "screenrecord --size 480x270 --time-limit $3 /data/local/tmp/$2.mp4 & sleep 4; $4; wait"
  adb pull "/data/local/tmp/$2.mp4" "$TALLER/$2.mp4"
  ffmpeg -v error -y -i "$TALLER/$2.mp4" -vf "fps=4,drawtext=text='%{pts\:flt}':fontcolor=yellow:fontsize=26:box=1:boxcolor=black,scale=200:-1,tile=10x$(($3 * 4 / 10 + 1))" -frames:v 1 "$TALLER/$2.png"
  exit
fi
while [ $# -gt 0 ]; do
  case $1 in
    t) adb shell input tap "$2" "$3"; shift 3 ;;
    k) adb shell input keyevent "$2"; shift 2 ;;
    sw) adb shell input swipe "$2" "$3" "$4" "$5" "$6"; shift 6 ;;
    w) sleep "$2"; shift 2 ;;
    s) adb exec-out screencap -p > "$TALLER/$2.png"; shift 2 ;;
    *) echo "no entiendo: $1" >&2; exit 1 ;;
  esac
done
