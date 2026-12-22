# El Tesoro de los Rudras: la aplicación

Flutter, Kotlin y C++. Es una copia modificada de [DSnes](https://github.com/zhelon/DSnes) 0.15.1
(`db1cd16`), de zhelon - TuGordoBello (Sebappz), con Helder Reis (@btd1337), reducida a un solo juego.
Conserva su licencia, GPLv3 ([LICENSE](LICENSE)), y los nombres internos (`com.sebappz.dsnes`).

*A modified copy of DSnes 0.15.1, cut down to a single game. See the [main README](../README.md).*

- `lib/library/`: encuentra la ROM y abre el juego
- `lib/profiles/`: el panel de la pantalla de abajo y lo que lee de la memoria del juego
- `android/app/src/main/kotlin/`: ventana del juego, menús, idiomas, respaldo
- `android/app/src/main/cpp/`: emulador (bsnes-hd), mapas en 16:9, mapa del mundo, combate, filtros y logros
