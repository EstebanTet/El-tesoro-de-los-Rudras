# Reddit post: DSnes 0.4.0

Draft for r/SBCGaming, r/EmulationOnAndroid and r/AYN. Attach a dual-screen photo of a game with its panel (top and bottom screens in one image).

## Title

DSnes 0.4.0: a live second screen for SNES games on dual-screen Android handhelds (AYN Thor, AYANEO Pocket DS)

## Body

I've been building **DSnes**, a free and open-source (GPLv3) app for dual-screen Android handhelds. The game runs on the top screen; the bottom screen shows a live panel drawn from the game's RAM: maps, stats, inventory, radar and more. Think of the DS second screen, but for SNES games.

Version 0.4.0 is out. Here's everything it does so far.

**Supported games**

- **SMRPG (USA):**
  - party with level, HP, EXP, stats and gear, plus coins, Frog Coins and flowers;
  - inventory in a colour-coded grid; with the built-in emulator, tap a recovery item to use it (outside battle only);
  - unequipped equipment, showing who can wear each piece;
  - hold any item or piece of gear to see what it does;
  - battles: party and enemy HP with sprites, status effects, fallen allies, enemy stats, drops, coins and flowers left.
- **SMK (USA):**
  - a live radar of the course with every kart and its place, your item, lap, coins and race time;
  - standings;
  - an advanced view in the built-in emulator that moves the HUD off the race view onto the bottom screen.
- **Super Metroid:**
  - the explored map with Samus' position;
  - energy, reserve and ammo;
  - item percentage and every item and beam;
  - bosses beaten.
- **Donkey Kong Country 1, 2 and 3:** progress per world and level (bonus rooms, DK Coins, KONG letters, Kremkoins, Bear Coins, animal tokens, lives).
- **International Superstar Soccer Deluxe:** scoreboard, clock, and a radar with all 22 players and the ball.

**The app**

- Two ways to play: a **built-in emulator** (bsnes, with save states, fast-forward on R2 and a pause menu on L2) or **RetroArch**.
- **Game library** with box art, search, a "compatible only" filter and a core per game.
- **RetroAchievements** tab on the bottom screen (read-only, with your web API key).
- **Controller setup** to test and remap buttons.
- **Choose which screen gets the panel**, for devices whose main screen is the lower one, like the AYANEO Pocket DS.
- The panel closes by itself when you stop playing.
- English, Español, Français, Português. Dark and light themes.

Sprites and graphics are read from your own ROM; no game files or graphics ship with the app, and no ROMs are included.

**Download:** https://github.com/zhelon/DSnes/releases/tag/v0.4.0

It's still a beta, tested mostly on the AYN Thor. Bug reports and game requests are welcome on GitHub Issues: https://github.com/zhelon/DSnes/issues

If you'd like to support development: https://ko-fi.com/sebappz

## Before posting

- Check each subreddit's rules on self-promotion and flair.
- Add a short video or GIF if a subreddit allows it; the radar and the battle panel show best in motion.
