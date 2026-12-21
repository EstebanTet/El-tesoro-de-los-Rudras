# DSnes roadmap

## Phase 1: Secondary screen + RetroArch spike *(in progress)*

Goal: prove that the bottom screen can show live RAM from a game running in RetroArch on the top screen, without taking input away from RetroArch.

- [x] Flutter app (Android only), GetX, en/es/fr/pt translations.
- [x] RetroArch UDP client (`VERSION`, `GET_STATUS`, `READ_CORE_MEMORY`, falling back to `READ_CORE_RAM`), with replies checked against `command.c`.
- [x] Native `Presentation` hosting a second FlutterEngine (`bottomScreenMain`).
- [x] Two window hosts: an activity Presentation and a foreground service with an overlay window.
- [x] Bottom-screen DEV mode: connection, detected game, and a live hex viewer.
- [ ] **Verify on the AYN Thor** (see "Open questions").

### Network command format (verified in source, not yet on a device)

Checked against RetroArch `command.c` at **v1.22.2** (the latest stable release) and at **master** (late 2026). The two differ:

| Command | v1.22.2 | master |
|---|---|---|
| `GET_STATUS` | `GET_STATUS PLAYING super_nes,<file name>,crc32=<hex>`. The crc is `%lx`, so it is not zero padded. | Same, but **without** `,crc32=` |
| `READ_CORE_MEMORY a n` | One range. The reply may be silently shorter than asked. A malformed request gets **no reply**. | Several `a n` pairs, one line each, plus an optional `TRUNCATED n` line. A malformed request gets `READ_CORE_MEMORY ERROR …` |
| Error | `READ_CORE_MEMORY <a> -1 no memory map defined` (also `no descriptor for address`, `no data for descriptor`) | Same `-1` form |
| `READ_CORE_RAM a n` | Uses RetroAchievements addresses (SNES WRAM = `0x000000–0x01FFFF`). Returns `-1` when no achievement memory is available. | Same |

DSnes sends only the subset both versions accept: one range per request, at most 1024 bytes. Because master dropped the crc32, game detection falls back to the file name.

### Focus and input

The Presentation window sets `FLAG_NOT_FOCUSABLE | FLAG_NOT_TOUCH_MODAL | FLAG_KEEP_SCREEN_ON`.

* `NOT_FOCUSABLE`: Android 10+ keeps a single global focused window unless the device turns on per-display focus. A focusable window on the bottom screen would take focus, and with it the gamepad, as soon as it was touched. A non-focusable window still gets touches.
* `NOT_TOUCH_MODAL`: touches outside the window go to whatever is behind it.
* Emulator (Android 17 image, simulated 1080×1240 overlay display, 2026-12-10): touching the bottom screen (service mode) left `mCurrentFocus` on the top app. With the bottom screen showing in either mode, `dumpsys window` shows `mCurrentFocus` on the top-display app (the launcher), never on the DSnes window. There was no gamepad or RetroArch in this test.
* Results on the Thor: **TODO**. Record here whether RetroArch keeps the gamepad (1) while the bottom screen is shown, (2) after touching the bottom screen, and (3) in both window modes.

### Window modes

* **Service (default)**: a foreground service adds a `TYPE_APPLICATION_OVERLAY` window to the bottom display through `createWindowContext`. It needs "Display over other apps".
  * This is not a `Presentation`. A Presentation from a service fails on Android 11+ with `IllegalArgumentException: Window type mismatch. Window Context's window type is 2037, while LayoutParams' type is set to 2038` (seen on the emulator), because the Presentation's window context is fixed to `TYPE_PRESENTATION`.
  * Emulator: it stays visible and keeps polling after HOME sends DSnes to the background. **TODO: verify on the Thor (Android 13).**
* **Activity**: a real `android.app.Presentation` owned by `MainActivity`.
  * Emulator (Android 17): it also stayed visible after HOME (`ty=PRESENTATION isVisible=true`, while the activity window was `isVisible=false`).
  * Older Android versions hide activity-owned windows when the activity stops, so **verify on the Thor (Android 13)**. If it stays visible there too, it is the simpler choice because it needs no overlay permission.

## Phase 2: Profile engine + RAM viewer

- [x] Skeleton: `GameProfile` (detection by crc32 or name, watched addresses, decoders), JSON assets, a per-game widget registry, block planner (nearby addresses become one read), ~10 Hz polling.
- [x] RAM search tools on the DEV screen (Search and Pinned tabs):
  - Snapshot 8 KB / 64 KB / 128 KB of WRAM. Search 8-bit or 16-bit (LE) values.
  - Filters: changed, unchanged, increased, decreased, = value, ≠ value.
  - Candidates are listed when there are ≤500, with live values when there are ≤64. You can pin or discard each one.
  - Pinned addresses are saved in their own get_storage file (`dsnes_dev`) and show live values. "Copy as JSON" gives a profile `watch` entry with `id`/`todo` left for you to fill in. It is copied through a native `copyText` call, because Flutter's `Clipboard` needs an activity's PlatformPlugin.
  - The bottom window is not focusable, so there is no keyboard: values are set with ±1/±16 buttons.
  - Emulator, fake server, two changing bytes: a 128 KB snapshot plus one "changed" step went from 131072 candidates to 2 in under 3 s. Touches on the bottom screen did not move focus away from the top-display app.
  - TODO: measure snapshot time against real RetroArch on the Thor.
- [ ] Tune the poll rate and measure latency on the Thor (round-trip ms is shown on the DEV screen).
- [ ] Change detection, so values that did not change do not rebuild widgets.

## Phase 3: Profiles DKC2 → DKC1 → DKC3

For each game:
1. Collect candidate addresses from verifiable sources: RetroAchievements code notes, Data Crystal RAM maps, and TCRF.
2. Confirm each one with the DEV viewer while playing. Record the source in the JSON `source` field.
3. Add the crc32 values for the common dumps (USA, EUR, JPN, revisions).
4. Design the panel for the 1080×1240 screen, with true black backgrounds for AMOLED.

* **DKC2**: KONG letters, DK Coin, Bonus done/total, Kremkoins, checkpoint, level progress. Profile scaffold exists; every address is still TODO.
* **DKC1**: KONG letters, animal tokens (Rambi, Expresso, Winky, Enguarde), bonus rooms, checkpoint, level progress. *No DK Coin.* Profile scaffold and panel exist; every address is still TODO. Detection uses file names (USA revisions, EUR, JPN "Super Donkey Kong"), and DKC2/DKC3 names are excluded.
* **DKC3**: KONG letters, DK Coin, Bonus done/total, Bonus Coins, Bear Coins, checkpoint, level progress. Profile scaffold and panel exist; every address is still TODO.

## Phase 4: International Superstar Soccer Deluxe

Profile scaffold and panel exist (`assets/profiles/issd.json`, `lib/profiles/issd/`): scoreboard, pitch minimap, shots/corners/fouls. Every address and constant is still TODO. Detection uses file names (USA/EUR "International Superstar Soccer Deluxe", JPN "Jikkyou World Soccer 2"); plain "International Superstar Soccer" does not match.

- [ ] Find the X/Y positions of the 22 players and the ball in RAM, plus team, formation and score. Profiles support arrays (`count` + `stride`, read as `<id>.<i>`), so the 22 positions are two watches.
- [ ] Measure the pitch bounds in game units (`constants` in the JSON); the minimap draws players only once they are known.
- [ ] Pitch minimap (scaled pitch, players coloured by team, ball, active player).
- [ ] Formation view and match stats.
- [ ] Likely needs a higher poll rate (15–30 Hz) and multi-range reads.

## Phase 5 (optional): In-app emulator

Replace RetroArch with our own libretro core, loaded through the NDK and called through Dart FFI, behind the same `MemorySource` interface. Profiles stay unchanged.

* Use a **GPL-compatible** core only: **bsnes** (GPLv3) or **Mesen2** (GPLv3).
* **Do NOT link Snes9x.** Its non-commercial license is incompatible with the GPL.
* Benefits: direct memory pointers (no UDP), both screens under our control, and no network-commands setup.

Steps:

- [x] **5.0 Proof of concept** (code done, waiting for a test on the Thor):
  - bsnes is a git submodule at `third_party/bsnes`, pinned to libretro/bsnes `63ee22f7`. Clone with `git submodule update --init`.
  - `android/app/src/main/cpp/CMakeLists.txt` builds it as a static library with the source list from bsnes' own `jni/Android.mk`, for arm64-v8a, armeabi-v7a and x86_64.
  - `dsnes_emu.cpp` is a minimal libretro frontend over JNI. It is linked statically, with no dlopen and no Dart FFI yet, and runs on one thread because libco cothreads belong to the thread that created them.
  - `EmulatorActivity` draws the frames on a 4:3 `SurfaceView` on the top display and shows fps and the time `retro_run` takes per frame.
  - There is no sound yet: samples are dropped.
  - Buttons use the default positional layout. Hat and left-stick motion also count as the D-pad.
  - The library's long-press sheet has a "Play in DSnes" button. It copies the ROM to the cache, because bsnes opens content by path; for a zip it extracts the ROM inside.
  - Battery saves go to `files/emu/saves`.
  - **To measure on the Thor:** whether fps holds at about 60.1 (NTSC) and how many ms a frame takes (must stay well under 16.6).
- [~] 5.1 Sound: done with AAudio directly (no Oboe dependency). The stream is 48 kHz stereo int16; there is no resampler, so audio is off if the device won't give 48 kHz. The emulation is paced by the audio ring buffer (about 50 ms), with clock pacing as fallback. The overlay shows "♪ <underruns>". Still to do: the DSnes button mapping and 120 Hz handling.
- [ ] 5.2 Save states, pause menu.
- [x] 5.3 `MemorySource` reading WRAM directly: `InAppEmuSource` over `com.sebappz.dsnes/emu` (`EmuNative.kt`, `wram.cpp`). `AutoMemorySource` uses it while the in-app emulator plays and RetroArch otherwise. `EmulatorActivity` shows the bottom screen itself (a Presentation it owns) unless the overlay service already shows it. bsnes' libretro build returns null from `retro_get_memory_data` and sets no memory map, but `SuperFamicom::cpu.wram` (128 KiB) is public, and the frontend is linked with the core, so it can read it without patching bsnes.
- [ ] 5.4 Library: play in DSnes by default; soft patches, MSU-1.
- [ ] 5.5 RetroAchievements with rcheevos (MIT).

## Phase 6: Release

- [ ] Signed APKs on **GitHub Releases** (CI workflow).
- [ ] Maybe **F-Droid** (reproducible build, no proprietary dependencies).
- [ ] Store listing text in en/es/fr/pt. Do not use console trademarks in the app name.

## Open questions

1. Does the Thor report its bottom screen as `DISPLAY_CATEGORY_PRESENTATION`, or only as a non-default display?
2. Does the service/overlay mode stay visible while RetroArch is in front? Does the activity mode disappear?
3. Does RetroArch keep the gamepad with each set of window flags?
4. Do RetroArch Android builds answer network commands on 127.0.0.1? Which version does the Thor ship with?
5. What system id does `GET_STATUS` report for snes9x/bsnes? (`super_nes` is expected from core info but not yet seen on a device.)
6. Do the bottom screen's 60 Hz refresh rate and the extra engine affect RetroArch's performance on the top screen?
7. Launching from the library uses RetroArch's explicit `RetroActivityFuture` intent with `ROM`/`LIBRETRO`/`CONFIGFILE` extras (checked in v1.22.2 `pkg/android/phoenix`). Still unverified on a device:
   * the core path `<dataDir>/cores/<core>_libretro_android.so` for Play Store builds;
   * relaunching while RetroArch runs other content (RetroArch exits in `onNewIntent`, and DSnes resends the intent after 1.5 s), including Android's background-activity-start limits;
   * whether `GET_STATUS` reports the zip name or the ROM inside the zip.
8. `thumbnails.libretro.com` returned 404 for SNES box art (2026-12-10), so covers use GitHub raw first.
9. RetroAchievements: DSnes only reads progress (Web API: `API_GetUserProfile`, `API_GetConsoleIDs`, `API_GetGameList`, `API_GetGameInfoAndUserProgress`, key in `y`). An invalid key returns HTTP 401, checked on 2026-12-10. The SNES console id is looked up by name because the API docs do not list it. Games are matched by ROM hash first, then by name. The hash follows rcheevos `rc_hash_snes`: MD5 of the file, skipping a 512-byte header when `size % 0x2000 == 512`. `RomHashTest` checks it against rcheevos' own test vectors. The library hashes ROMs (the ROM inside a zip) and writes `rom_hashes.json` (name to MD5) for the bottom engine. Unverified: which name GET_STATUS reports for zips (both are indexed), and that RetroArch hashes the unzipped ROM. Still unverified with a real account: the achievement list and refresh on a device, and whether `DateEarned` appears without `a=1`.
10. Graphics: RetroArch owns rendering. Android 11+ blocks writing RetroArch's config or shader presets from another app, so DSnes offers a per-game core, mod detection (soft patches, MSU-1) and a guide. Unverified: soft-patching a zipped ROM (the patch name should match the zip name), and MSU-1 on the Android cores.
11. Controls: Settings → Controls is a gamepad tester and SNES-button mapping for DSnes (library navigation: D-pad, A play, B back, Y details, SELECT filter, START settings). It does not change RetroArch's buttons. Unverified on the Thor: whether its D-pad arrives as key events (Flutter does not receive joystick/hat motion; Android usually turns hat motion into DPAD keys when the app does not handle it), whether the built-in pad is listed as a gamepad, and whether an unhandled BUTTON_B falls back to BACK.
