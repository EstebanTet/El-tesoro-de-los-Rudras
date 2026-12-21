#!/usr/bin/env python3
"""Aplica el parche IPS español a la ROM japonesa y comprueba el resultado.

Uso: aplicar_parche.py ROM.sfc PARCHE.ips SALIDA.sfc
"""
import hashlib
import sys
import zlib

ROM_SHA256 = "34552e3a1ecad8a6e979432226a49bd810c2f3c7ea3280e5dbb91e4db868a728"
CRC32_ES = 0xA097D8B5


def aplicar_ips(rom, ips):
    if ips[:5] != b"PATCH":
        raise ValueError("no es un parche IPS")
    out, i = bytearray(rom), 5
    while ips[i:i + 3] != b"EOF":
        if i + 5 > len(ips):
            raise ValueError("parche IPS truncado")
        pos = int.from_bytes(ips[i:i + 3], "big")
        n = int.from_bytes(ips[i + 3:i + 5], "big")
        i += 5
        if n:
            datos, i = ips[i:i + n], i + n
        else:  # registro RLE
            datos = ips[i + 2:i + 3] * int.from_bytes(ips[i:i + 2], "big")
            i += 3
        if len(out) < pos + len(datos):
            out.extend(bytes(pos + len(datos) - len(out)))
        out[pos:pos + len(datos)] = datos
    return bytes(out)


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    rom, ips = (open(p, "rb").read() for p in sys.argv[1:3])
    if len(rom) % 1024 == 512:
        rom = rom[512:]  # cabecera de copiador
    if hashlib.sha256(rom).hexdigest() != ROM_SHA256:
        sys.exit("La ROM no es la japonesa esperada")
    out = aplicar_ips(rom, ips)
    if zlib.crc32(out) != CRC32_ES:
        sys.exit("El resultado no coincide con la traducción 1.02")
    with open(sys.argv[3], "wb") as f:
        f.write(out)
    print("Correcto:", sys.argv[3])


if __name__ == "__main__":
    main()
