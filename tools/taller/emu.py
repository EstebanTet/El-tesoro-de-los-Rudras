"""Un juego de SNES en el ordenador, sin pantalla, para averiguar cómo guarda sus datos.

    TALLER=<carpeta> python3
    >>> from emu import *
    >>> e = Emu('juego.sfc'); e.run(600); e.shot('portada')      # deja $TALLER/portada.png
    >>> e.tap('start'); e.save('inicio')                         # y e.load('inicio')
    >>> a = e.wram(); e.run(60, 'right'); cambios(a, e.wram())   # direcciones que han cambiado
    >>> b = busca(e.wram(), 37); busca(e.wram(), 35, entre=b)    # como en un buscador de trucos
    >>> e.poke(0x0C08, 5, 2)                                     # para comprobar: escribir y mirar el menú

Uno por proceso: el núcleo es global. Antes hay que compilarlo con nucleo.sh.
"""
import ctypes as C
import os

from PIL import Image

T = os.environ['TALLER']
KEYS = dict(b=0, y=1, select=2, start=3, up=4, down=5, left=6, right=7, a=8, x=9, l=10, r=11)


class _Info(C.Structure):
    _fields_ = [('path', C.c_char_p), ('data', C.c_void_p), ('size', C.c_size_t), ('meta', C.c_char_p)]


class _Var(C.Structure):
    _fields_ = [('key', C.c_char_p), ('value', C.c_char_p)]


class _Av(C.Structure):
    _fields_ = [(n, C.c_uint) for n in ('w', 'h', 'mw', 'mh')] + [('aspect', C.c_float), ('fps', C.c_double), ('rate', C.c_double)]


class Emu:
    def __init__(self, rom, options=None):
        """options: las de bsnes-hd, p. ej. {'bsnes_mode7_widescreen': '16:9'}."""
        core = self.core = C.CDLL(os.path.join(T, 'core.so'))
        opts = {k.encode(): v.encode() for k, v in (options or {'bsnes_mode7_scale': 'disable', 'bsnes_mode7_igwin': 'none'}).items()}
        folder = T.encode()
        self.keys, self.frame, self.fmt, self.look = set(), None, 0, False

        def env(cmd, p):
            cmd &= 0xffff
            if cmd == 10:
                self.fmt = C.cast(p, C.POINTER(C.c_int))[0]
            elif cmd == 15:
                var = C.cast(p, C.POINTER(_Var))
                if var[0].key not in opts:
                    return False
                var[0].value = opts[var[0].key]
            elif cmd == 17:
                C.cast(p, C.POINTER(C.c_bool))[0] = False
            elif cmd in (9, 31):
                C.cast(p, C.POINTER(C.c_char_p))[0] = folder
            else:
                return False
            return True

        def video(p, w, h, pitch):
            if p and self.look:
                self.frame = C.string_at(p, pitch * h), w, h, pitch

        self._calls = [  # sin guardarlas, Python las borraría
            C.CFUNCTYPE(C.c_bool, C.c_uint, C.c_void_p)(env),
            C.CFUNCTYPE(None, C.c_void_p, C.c_uint, C.c_uint, C.c_size_t)(video),
            C.CFUNCTYPE(None, C.c_int16, C.c_int16)(lambda l, r: None),
            C.CFUNCTYPE(C.c_size_t, C.c_void_p, C.c_size_t)(lambda p, n: n),
            C.CFUNCTYPE(None)(lambda: None),
            C.CFUNCTYPE(C.c_int16, C.c_uint, C.c_uint, C.c_uint, C.c_uint)(
                lambda port, dev, i, k: int(port == 0 and dev == 1 and k in self.keys)),
        ]
        for name, call in zip(('environment', 'video_refresh', 'audio_sample', 'audio_sample_batch', 'input_poll', 'input_state'), self._calls):
            getattr(core, 'retro_set_' + name)(call)
        core.retro_init()
        data = open(rom, 'rb').read()
        self._rom = C.create_string_buffer(data, len(data))
        core.retro_load_game.restype = C.c_bool
        if not core.retro_load_game(C.byref(_Info(rom.encode(), C.cast(self._rom, C.c_void_p), len(data), None))):
            raise ValueError('el núcleo no abre ' + rom)
        core.dsnes_wram_mut.restype = C.c_void_p
        self.ram = (C.c_uint8 * 0x20000).from_address(core.dsnes_wram_mut())  # $7E0000-$7FFFFF, se puede escribir
        core.retro_serialize_size.restype = C.c_size_t
        core.retro_serialize.argtypes = core.retro_unserialize.argtypes = [C.c_void_p, C.c_size_t]
        core.retro_serialize.restype = core.retro_unserialize.restype = C.c_bool

    def fps(self):
        """Unos 50 en una ROM europea y 60 en las demás."""
        av = _Av()
        self.core.retro_get_system_av_info(C.byref(av))
        return av.fps

    def run(self, frames=1, keys=''):
        self.keys = {KEYS[k] for k in keys.split()}
        for i in range(frames):
            self.look = i == frames - 1
            self.core.retro_run()
        self.keys = set()

    def tap(self, keys, wait=20):
        self.run(6, keys)
        self.run(wait)

    def wram(self):
        return bytes(self.ram)

    def poke(self, at, value, size=1):
        for i, b in enumerate(value.to_bytes(size, 'little')):
            self.ram[at + i] = b

    def shot(self, name=None):
        data, w, h, pitch = self.frame
        im = Image.frombuffer('RGB', (w, h), data, 'raw', 'BGRX' if self.fmt == 1 else 'BGR;16', pitch, 1).copy()
        if name:
            im.save(os.path.join(T, name + '.png'))
        return im

    def save(self, name):
        n = self.core.retro_serialize_size()
        b = C.create_string_buffer(n)
        assert self.core.retro_serialize(b, n)
        open(os.path.join(T, name + '.st'), 'wb').write(b.raw)

    def load(self, name):
        b = open(os.path.join(T, name + '.st'), 'rb').read()
        assert self.core.retro_unserialize(C.create_string_buffer(b, len(b)), len(b))


def busca(ram, value, size=2, entre=None):
    """Direcciones donde está value; entre: solo las de una búsqueda anterior."""
    want = value.to_bytes(size, 'little')
    if entre is not None:
        return [a for a in entre if ram[a:a + size] == want]
    found, at = [], ram.find(want)
    while at >= 0:
        found.append(at)
        at = ram.find(want, at + 1)
    return found


def cambios(before, after, most=60):
    diff = [a for a in range(len(before)) if before[a] != after[a]]
    for a in diff[:most]:
        print('$%06X  %02X -> %02X' % (0x7E0000 + a, before[a], after[a]))
    print(len(diff), 'cambios')
    return diff


def hoja(images, name, cols=4):
    """Varias imágenes en una, para mirarlas de una vez."""
    w, h = max(i.width for i in images), max(i.height for i in images)
    out = Image.new('RGB', (cols * w, -(-len(images) // cols) * h))
    for i, im in enumerate(images):
        out.paste(im, (i % cols * w, i // cols * h))
    out.save(os.path.join(T, name + '.png'))
