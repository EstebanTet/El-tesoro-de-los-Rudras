"""Antes de publicar: busca en un APK trozos de las ROM y textos que no deben salir.

    python3 revisa_apk.py app.apk carpeta_con_las_rom [texto privado ...]

Los parches y las imágenes hechas con el juego también se miran: cada aviso hay que explicarlo.
"""
import glob
import os
import sys
import zipfile

apk, folder, words = sys.argv[1], sys.argv[2], [w.encode() for w in sys.argv[3:]]
roms = [open(p, 'rb').read() for ext in ('sfc', 'smc') for p in glob.glob(os.path.join(folder, '*.' + ext))]
if not roms:
    sys.exit('no hay ROM en ' + folder)
probes = {r[a:a + 32] for r in roms for a in range(0x8000, len(r) - 32, 0x6000) if len(set(r[a:a + 32])) > 12}
found = 0
z = zipfile.ZipFile(apk)
for name in z.namelist():
    data = z.read(name)
    hits = sum(p in data for p in probes)
    if hits:
        found += 1
        print('ROM   ', name, hits)
    for w in words:
        if w in data:
            found += 1
            print('TEXTO ', name, w.decode())
print(len(z.namelist()), 'archivos,', len(probes), 'muestras de', len(roms), 'ROM,', found, 'avisos')
sys.exit(1 if found else 0)
