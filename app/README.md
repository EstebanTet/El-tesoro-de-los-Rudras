> This folder is a modified copy of DSnes for [Hihou](../README.md). What follows is the original README of DSnes.

<p align="center">
  <img src="docs/images/icon.png" width="96" alt="DSnes icon">
</p>

<h1 align="center">DSnes</h1>

<p align="center">
  <b>A second screen for your SNES games on dual-screen Android handhelds.</b><br>
  Free and open source · GPLv3 · made by <a href="https://sebappz.com/">Sebappz</a>
</p>

<p align="center">
  <a href="https://ko-fi.com/sebappz"><img src="https://img.shields.io/badge/Support%20on-Ko--fi-FF5E5B?logo=ko-fi&logoColor=white" alt="Support on Ko-fi"></a>
  <a href="https://sebappz.com/"><img src="https://img.shields.io/badge/web-sebappz.com-6C5FD3" alt="sebappz.com"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-3DBA6A" alt="GPLv3"></a>
</p>

<p align="center">
  <a href="https://github.com/zhelon/DSnes/releases/latest"><img src="https://img.shields.io/github/v/release/zhelon/DSnes?label=Download%20APK&logo=github" alt="Download the APK from GitHub"></a>
  <a href="https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/zhelon/DSnes"><img src="https://img.shields.io/badge/Get%20it%20on-Obtainium-7B4BB7" alt="Get it on Obtainium"></a>
</p>

<p align="center">
  <img src="docs/images/dual-screen-issd.jpg" width="270" alt="ISS Deluxe without its HUD on the top screen; the scoreboard with flags and clock, and the radar on the bottom screen">
  <img src="docs/images/dual-screen-super-metroid.jpg" width="270" alt="Super Metroid without its HUD on the top screen; energy, the game's ammo icons with the selected item, and the explored map on the bottom screen">
  <img src="docs/images/dual-screen-smk.jpg" width="270" alt="SMK race view on the top screen, course radar, place, item, lap, coins and time on the bottom screen">
  <img src="docs/images/dual-screen-aladdin.jpg" width="270" alt="Aladdin without its HUD on the top screen; lives, hearts, apples, gems and the red gems of the stage on the bottom screen">
</p>

The game runs on the top screen. DSnes reads the game's memory live and fills the bottom screen with things the game never had room for: a full-pitch radar for football, a live course radar with your place and item for SMK, party, inventory and battle HP for SMRPG, the explored map, items and bosses for Super Metroid, KONG letters, DK Coins and bonus rooms for Donkey Kong Country, your RetroAchievements, and more.

Built for the **AYN Thor**, which has a 1920×1080 AMOLED on top and a 1080×1240 AMOLED below. Other Android devices with a second display should work too.

## Features

- **Live bottom-screen panels** for supported games, drawn from the game's RAM. They are clean and readable, and no sprites cover them.
- **Two ways to play:**
  - the built-in emulator (bsnes);
  - RetroArch, which DSnes talks to over its network commands.
- **Fast-forward:** hold R2 in the built-in emulator to play at double speed.
- **Advanced view** in the built-in emulator (SMK and Super Metroid): the top screen shows only the game, without its HUD, and the bottom screen shows the rest. A button on the panel switches between the normal and the advanced view.
- **Shaders** in the built-in emulator (Settings → Graphics and mods): CRT, LCD and smoothing looks over the game and, if you want, over the bottom screen. Twelve are included, and RetroArch Slang presets (`.slangp`) can be imported from a folder.
- **Phones with one screen:** a one-time notice asks how to play, and the choice can be changed in Settings → Bottom screen. Upright, the game goes on top, with its panel and an on-screen controller below it. Sideways, the game fills the screen, with the controller on its sides. The on-screen controller (D-pad, A B X Y, L / R, Select / Start, pause and fast-forward) shows when no gamepad is connected. Its D-pad has arrows between the directions and easy diagonals for fighting game motions (Settings → Controls), and upright you can move the game and the controller with Settings → Controls → Adjust position. To leave a game, do the back gesture twice.
- **Panel screen choice**: put the panel on any display, for devices whose main display is the lower one, such as the AYANEO Pocket DS.
- **Game library** with box art, search, a "compatible only" filter, renaming, and a core choice per game. It also marks soft patches and MSU-1 packs.
- **RetroAchievements** tab on the bottom screen, showing your progress in the running game. The built-in emulator unlocks achievements itself.
- **Controller setup:** test every button and remap it for DSnes and its built-in emulator.
- **Dark and light themes** in English, Español, Français and Português.
- **Backups** (Settings → General): export your game saves, save states and settings to a `.dsnes` file, optionally protected with a password, and import it after reinstalling. An automatic backup can copy them to a folder you choose every time you leave a game or save a state.
- **Update notice** when a new release is published here.
- **Developer tools** for finding RAM addresses: a hex viewer, a RAM search and pinned values.

## Supported games

| Game | Bottom screen |
|---|---|
| SMRPG | Three pages: the party (coins, Frog Coins, flowers, and each member's level, HP, EXP, stats and gear); the inventory in a grid colour-coded by effect, plus key items; and unequipped equipment with who can wear each piece. Hold an item or a piece of gear to see what it does. In battle: party and enemy HP with sprites, status effects, fallen allies, enemy stats, drops, coins and flowers left. With the built-in emulator, tap a recovery item to use it outside battle. Sprites are read from your own ROM |
| SMK | A live radar of the course with every kart, your place with the item you hold, lap, coins and race time, and the standings. In the built-in emulator, the advanced view moves the game's HUD from the top screen to this panel |
| Super Metroid | Three pages: the explored map of the current area with Samus' position (tap it to open the whole area map, pan and zoom) and a compact HUD (energy tanks, reserve, ammo and the selected item, area, time); item % and every item and beam, found, switched off or missing; bosses and mini-bosses. In the built-in emulator, the ammo uses the game's own HUD icons and the advanced view takes the game's HUD off the top screen |
| Super Castlevania IV | The game's HUD: score, block, time, lives, the PLAYER and ENEMY bars, hearts, and the sub-weapon with its multiplier and the whip. In the built-in emulator, the advanced view takes the HUD off the top screen |
| Battletoads & Double Dragon | Level and continues, and for each player the fighter, health as the game's six boxes, lives and score. In the built-in emulator, the advanced view takes the HUD off the top screen |
| Aladdin | The game's HUD: lives, hearts, apples, gems and the level, plus the red gems of each stage and which ones you have taken. In the built-in emulator, it is drawn with the game's own HUD graphics and the advanced view takes the HUD off the top screen |
| Mighty Morphin Power Rangers: The Movie | Stage, difficulty, continues and score, the boss and its health during a boss fight, and for each player the ranger, health, POWER bar and lives, or PRESS START on player 2's side. In the built-in emulator, the advanced view takes the HUD and the boss bar off the top screen |
| International Superstar Soccer Deluxe | Scoreboard with the game's own flags, clock, and a radar with all 22 players and the ball. In the built-in emulator, the advanced view takes the HUD off the top screen |
| Donkey Kong Country 2 | Progress per world and level: bonus barrels, DK Coins, KONG letters, Kremkoins, Banana Coins and lives |
| Donkey Kong Country 3 | Progress per world and level: bonus rooms, DK Coins, KONG letters, Bear Coins, Banana Birds and lives |
| Donkey Kong Country | Progress per world and level: bonus rooms, KONG letters, animal tokens and lives |

Want another game? Use **Settings → Request a game** in the app, or [open an issue](https://github.com/zhelon/DSnes/issues/new?template=game_request.yml).

## Screenshots

| Library | Supported games |
|---|---|
| <img src="docs/images/library.jpg" alt="Game library"> | <img src="docs/images/supported-games.jpg" alt="Supported games"> |
| **Settings** | **Controls** |
| <img src="docs/images/settings.jpg" alt="Settings: language and theme"> | <img src="docs/images/controls.jpg" alt="Controller setup"> |

## Getting started

1. Download the latest APK from [Releases](https://github.com/zhelon/DSnes/releases) and install it. Or add this repository to [Obtainium](https://github.com/ImranR98/Obtainium) to get updates automatically.
2. Open DSnes and allow **Display over other apps**. The bottom screen needs this.
3. Choose your ROM folder (`.sfc`, `.smc` or `.zip`) and tap a game. A green star marks games that have a bottom-screen panel.

DSnes does not include games and never will. Use dumps of cartridges you own.

### Playing in RetroArch instead

Turn on **Settings → Network → Network Commands** in RetroArch (port 55355). Then choose RetroArch as the emulator in **DSnes → Settings → Emulator**. The `snes9x` and `bsnes` cores both work.

### RetroAchievements

In **DSnes → Settings → RetroAchievements**, enter your username and your **web API key** (retroachievements.org → Settings → Keys) to see your progress. The username and the key stay on the device, encrypted with the Android Keystore.

To earn achievements in the built-in emulator, also enter your **password** there, or sign in on the bottom screen's achievements tab while a game runs. DSnes uses the password once to sign in and keeps only a token, encrypted with the Android Keystore; the password is never stored. In RetroArch, sign in inside RetroArch, which awards its own achievements.

## Building from source

```sh
git clone --recursive https://github.com/zhelon/DSnes.git
cd DSnes
flutter pub get
flutter analyze && flutter test
tool/build_librashader.sh   # the shader library (Rust, cargo-ndk and the Android NDK); needed by the release builds
flutter build apk --release
```

Release APKs are built with `tool/build_github_apk.sh` (all ABIs) and `tool/build_store_apk.sh` (arm64). Both build the shader library first and check that the APK contains it. Pushing a version tag also tests, builds and signs a release on GitHub and leaves it as a draft (see [docs/RELEASING.md](docs/RELEASING.md)).

To test without a second screen, add a simulated display on an emulator or phone:

```sh
adb shell settings put global overlay_display_devices 1080x1240/320
```

To learn how it works, read [docs/PLAN.md](docs/PLAN.md). In short:

- The bottom screen runs a second Flutter engine on the secondary display.
- Memory is read from the built-in bsnes core, or from RetroArch over UDP.
- Each game is a JSON profile of RAM addresses plus a Flutter widget.
- Every address must come with a source or be confirmed with the developer tools. None are guessed.

## Support

DSnes is free, and it will stay free. If it adds something to your games, you can buy me a coffee:

<a href="https://ko-fi.com/sebappz"><img src="https://img.shields.io/badge/Buy%20me%20a%20coffee-Ko--fi-FF5E5B?logo=ko-fi&logoColor=white&style=for-the-badge" alt="Ko-fi"></a>

More of my apps are on **[sebappz.com](https://sebappz.com/)**.

## License

DSnes is made by **zhelon - TuGordoBello** ([Sebappz](https://sebappz.com/)) ([github.com/zhelon](https://github.com/zhelon)) and released under the **GNU GPL v3** (see [LICENSE](LICENSE)).

The built-in emulator uses [bsnes](https://github.com/libretro/bsnes) (GPLv3, by byuu and contributors), included as a git submodule with its own license, and [rcheevos](https://github.com/RetroAchievements/rcheevos) (MIT, by RetroAchievements) for the achievements, also a git submodule.

DSnes is an independent project. It is not affiliated with any console maker or game publisher. Game names appear only to say which games a panel supports. Box art comes from [libretro-thumbnails](https://github.com/libretro-thumbnails).

---

## En español

**DSnes** le da a tus juegos de SNES una segunda pantalla en consolas Android de doble pantalla, como la AYN Thor. El juego corre arriba. Abajo, DSnes muestra en vivo lo que lee de la memoria del juego: un radar con los 22 jugadores en ISS Deluxe; el circuito con todos los karts, tu posición y tu ítem en SMK; el equipo, el inventario y la vida en batalla en SMRPG; el mapa explorado en Super Metroid; letras KONG, DK Coins y salas bonus en Donkey Kong Country; tus logros de RetroAchievements; y más.

1. Descarga el APK desde [Releases](https://github.com/zhelon/DSnes/releases) e instálalo.
2. Abre DSnes y da el permiso **Mostrar sobre otras apps**.
3. Elige tu carpeta de ROMs y toca un juego. La estrella verde marca los juegos con pantalla de abajo.

Puedes jugar con el emulador integrado o con RetroArch. Para RetroArch, activa sus **Comandos de red**. La app es gratis, de código abierto, y no incluye juegos.

Si te gusta, puedes apoyarla en **[Ko-fi](https://ko-fi.com/sebappz)**. Encuentra más apps en **[sebappz.com](https://sebappz.com/)**.
