"""Redibuja el 2 y el 5 de Pixelify Sans, que a tamaño pequeño se confunden con la S y el 8."""
import sys
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

FORMAS = {
    "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
    "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
}

for ruta in sys.argv[1:]:
    f = TTFont(ruta)
    mapa, glifos = f.getBestCmap(), f["glyf"]
    ocho = glifos[mapa[ord("8")]]
    ancho, alto = (ocho.xMax - ocho.xMin) / 5, (ocho.yMax - ocho.yMin) / 7
    solape = 24 if "Bold" in ruta else 5
    for letra, filas in FORMAS.items():
        pluma = TTGlyphPen(None)
        for i, fila in enumerate(filas):
            x = 0
            while x < 5:
                if fila[x] != "#":
                    x += 1
                    continue
                fin = x
                while fin < 5 and fila[fin] == "#":
                    fin += 1
                a = max(ocho.xMin, round(ocho.xMin + x * ancho - solape))
                b = min(ocho.xMax, round(ocho.xMin + fin * ancho + solape))
                c = min(ocho.yMax, round(ocho.yMax - i * alto + solape))
                d = max(ocho.yMin, round(ocho.yMax - (i + 1) * alto - solape))
                pluma.moveTo((a, d)); pluma.lineTo((a, c)); pluma.lineTo((b, c)); pluma.lineTo((b, d)); pluma.closePath()
                x = fin
        nombre = mapa[ord(letra)]
        glifos[nombre] = pluma.glyph()
        glifos[nombre].recalcBounds(glifos)
        f["hmtx"][nombre] = (f["hmtx"][mapa[ord("8")]][0], glifos[nombre].xMin)
    f.save(ruta)
