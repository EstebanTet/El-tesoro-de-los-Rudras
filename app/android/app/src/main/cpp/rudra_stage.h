// Title screen and music player for Rudra no Hihou, both made by the player's own ROM.
//
// Songs play in "the room": the game's naming screen, started without battery saves, where
// the game waits for ever and still takes music requests. The game in progress is put away
// on entering it and comes back exactly as it was. The title picture is the last frame of
// the game's introduction, taken once and kept in a file on the device.
#pragma once

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <string>
#include <vector>

#include "side_frame.h"
#include "title_logo.h"

namespace rudra {

using Bytes = std::vector<uint8_t>;

// What the stage needs from the emulator. Everything runs on the emulation thread.
struct Host {
  std::function<bool(Bytes&)> save;
  std::function<bool(const Bytes&)> load;
  std::function<void()> reset;
  std::function<void(uint32_t buttons)> run;  // one frame, no sound, no picture on screen
  std::function<uint8_t*()> wram;
  std::function<bool()> spanish;  // whether it is the Spanish translation
  std::function<Bytes()> readSram;
  std::function<void(const Bytes&)> writeSram;
  std::function<bool(std::vector<uint32_t>&, unsigned&, unsigned&)> picture;  // of the last run
  std::function<bool()> keepGoing;
};

struct Picture {
  std::vector<uint32_t> rgba;
  unsigned width = 0, height = 0;
};

class Stage {
 public:
  static constexpr int kTitleSong = 0x24;
  static constexpr int kSongs = 0x5D;
  // Frames from power-on. The introduction ends in the still title, complete from frame 8100
  // and there for about 45 seconds before the demo starts.
  static constexpr int kTitleFrame = 8200;
  // The moon comes up between these frames, later in the translation; from there, when it has
  // the tower's shadow and when the great stone tower is alone.
  static constexpr int kMoonFrom = 600, kMoonUntil = 2000, kMoonShadow = 660, kTowerAlone = 1800;
  static constexpr int kStartFrame = 300;
  static constexpr int kRoomFrame = 1100;

  explicit Stage(Host host) : host_(std::move(host)) {}

  // Files kept between runs: <prefix>.room, <prefix>.part, <pictures>.title, <pictures>.side
  // and <pictures>.logo, for the app's first page. Empty = nothing is kept.
  void setCache(std::string prefix, std::string pictures) {
    prefix_ = std::move(prefix);
    pictures_ = std::move(pictures);
    readSide();  // at once: "Play" may be pressed before the title is asked for
  }

  bool active() const { return song_ >= 0; }
  bool atTitle() const { return title_; }
  int song() const { return song_; }
  const Picture& titlePicture() const { return picture_; }
  // For the sides of battles and menus (side_frame.h); empty if there is none yet.
  const std::vector<uint32_t>& side() const { return side_; }
  // Work RAM of the game put away (empty at the title: no game has started).
  const Bytes& gameWram() const { return wram_; }

  // Follows what the screens ask for. [progress] gets 0..100 while files are prepared.
  // Returns true when a game was started from the title or left as it was.
  bool follow(bool wantTitle, int wantSong, const std::function<void(int)>& progress) {
    const int target = wantSong >= 0 && wantSong < kSongs ? wantSong : wantTitle ? kTitleSong : -1;
    if (target < 0) return active() ? leave() : false;
    if (!active() && !enter(wantTitle, progress)) return false;
    if (title_ && !wantTitle) {
      // "Play" with a song still on: the title is over, so is the song.
      return leave();
    }
    if (target != song_) play(target);
    return false;
  }

  // Back to the game: as it was, or from power-on when there was only the title.
  bool leave() {
    if (!active()) return false;
    song_ = -1;
    if (title_) {
      host_.reset();
    } else {
      host_.load(game_);
    }
    host_.writeSram(sram_);
    title_ = false;
    game_.clear();
    wram_.clear();
    return true;
  }

 private:
  bool enter(bool title, const std::function<void(int)>& progress) {
    sram_ = host_.readSram();
    title_ = title;
    if (!title) {
      if (!host_.save(game_)) return false;
      wram_.assign(host_.wram(), host_.wram() + 0x20000);
    }
    before_ = 0;
    all_ = kRoomFrame + (title && !known(pictures_ + ".title") ? kTitleFrame : 0);
    const bool ready = (!title || (preparePicture(progress) && translate())) && prepareRoom(progress);
    if (ready && host_.load(room_)) {
      song_ = -2;
      play(kTitleSong);
      return true;
    }
    song_ = 0;  // so that leave() undoes the preparation
    leave();
    return false;
  }

  void play(int song) {
    host_.load(room_);
    host_.run(0);
    request(0x9B, 0, 0);  // silence, and forget the loaded songs
    for (int i = 0; i < 20; ++i) host_.run(0);
    request(0x44, song, 0xFF18);  // what the game writes for its own songs
    song_ = song;
  }

  // The game's own mailbox at $7E0792: count, command, song, volume and fade.
  void request(int command, int song, int volume) {
    uint8_t* m = host_.wram() + 0x792;
    m[1] = (uint8_t)command;
    m[2] = (uint8_t)song;
    m[3] = (uint8_t)volume;
    m[4] = (uint8_t)(volume >> 8);
    m[0] = 1;
  }

  // From power-on, without battery saves: with them Start would open the list of saves.
  void powerOn() {
    host_.writeSram(Bytes(sram_.size(), 0xFF));  // as a new cartridge
    host_.reset();
  }

  bool prepareRoom(const std::function<void(int)>& progress) {
    if (!room_.empty()) return true;
    if (read(prefix_ + ".room", room_) && host_.load(room_)) return true;
    room_.clear();
    powerOn();
    for (int f = 0; f < kRoomFrame; ++f) {
      if (!host_.keepGoing()) return false;
      if (f % 20 == 0) progress(done(f));
      host_.run(f > kStartFrame && f <= kStartFrame + 5 ? 1u << 3 : 0);
    }
    progress(100);
    if (!host_.save(room_)) return false;
    write(prefix_ + ".room", room_);
    return true;
  }

  bool preparePicture(const std::function<void(int)>& progress) {
    if (!picture_.rgba.empty()) return true;
    Bytes file;
    if (read(pictures_ + ".title", file) && file.size() > 4) {
      const unsigned w = file[0] | file[1] << 8, h = file[2] | file[3] << 8;
      if (w && h && file.size() == 4 + (size_t)w * h * 4) {
        picture_.width = w;
        picture_.height = h;
        picture_.rgba.resize((size_t)w * h);
        std::copy(file.begin() + 4, file.end(), reinterpret_cast<uint8_t*>(picture_.rgba.data()));
      }
    }
    if (!picture_.rgba.empty()) {
      // Title made by an earlier version: only the sides are missing.
      if (side_.empty() && !introduction(kMoonUntil + kTowerAlone + 1, progress)) {
        picture_ = {};
        return false;
      }
      return true;
    }
    if (!introduction(kTitleFrame, progress)) return false;
    if (!host_.picture(picture_.rgba, picture_.width, picture_.height)) return false;
    file.assign({(uint8_t)picture_.width, (uint8_t)(picture_.width >> 8),
                 (uint8_t)picture_.height, (uint8_t)(picture_.height >> 8)});
    const auto* p = reinterpret_cast<const uint8_t*>(picture_.rgba.data());
    file.insert(file.end(), p, p + picture_.rgba.size() * 4);
    write(pictures_ + ".title", file);
    return true;
  }

  // The title in Spanish, when it is that translation's, and the logo of each language alone for
  // the first page: what there is above "(c) 1996".
  bool translate() {
    if (host_.spanish()) spanishTitle(picture_.rgba, picture_.width, picture_.height);
    const unsigned end = std::min(picture_.height, 184 + logoTop(picture_.height));
    unsigned from = end, until = 0;
    for (unsigned y = 0; y < end; ++y) for (unsigned x = 0; x < picture_.width; ++x) {
      const uint32_t c = picture_.rgba[(size_t)y * picture_.width + x];
      if (std::max({c & 0xff, c >> 8 & 0xff, c >> 16 & 0xff}) < 40) continue;
      from = std::min(from, y);
      until = y + 1;
    }
    if (from >= until) return true;
    from = from > 2 ? from - 2 : 0;
    until = std::min(until + 2, picture_.height);
    const unsigned rows = until - from;
    Bytes file{(uint8_t)picture_.width, (uint8_t)(picture_.width >> 8), (uint8_t)rows, (uint8_t)(rows >> 8)};
    const auto* p = reinterpret_cast<const uint8_t*>(picture_.rgba.data());
    file.insert(file.end(), p + (size_t)from * picture_.width * 4, p + (size_t)until * picture_.width * 4);
    write(pictures_ + ".logo", file);
    return true;
  }

  // Runs the first `frames` from power-on and takes the sides on the way.
  bool introduction(int frames, const std::function<void(int)>& progress) {
    Picture moon, tower, shot;
    int up = -1;
    int first = 0;
    if (!resume(first, up, moon) || first >= frames) {
      first = 0;
      up = -1;
      moon = {};
      powerOn();
    }
    for (int f = first; f < frames; ++f) {
      if (!host_.keepGoing()) {
        pause(f, up, moon);
        return false;
      }
      if (f % 20 == 0) progress(done(f));
      if (!side_.empty()) {
        host_.run(0);
      } else if (up < 0 && f >= kMoonFrom && f < kMoonUntil && f % 10 == 0) {
        if (host_.picture(shot.rgba, shot.width, shot.height) && moonUp(shot)) up = f;
      } else if (up >= 0 && f == up + kMoonShadow) {
        host_.picture(moon.rgba, moon.width, moon.height);
      } else if (up >= 0 && f == up + kTowerAlone) {
        host_.picture(tower.rgba, tower.width, tower.height);
        if (moon.width == tower.width && moon.height == tower.height) {
          side_ = composeSide(moon.rgba, tower.rgba, moon.width, moon.height);
        }
        if (!side_.empty()) {
          const auto* p = reinterpret_cast<const uint8_t*>(side_.data());
          write(pictures_ + ".side", Bytes(p, p + side_.size() * 4));
        }
      } else {
        host_.run(0);
      }
    }
    before_ += frames;
    if (!prefix_.empty()) std::remove((prefix_ + ".part").c_str());
    return true;
  }

  // <prefix>.part: an introduction left half way ("Play" was pressed), to go on from there the
  // next time: frame, frame of the moon, size of its picture, the picture and the console.
  void pause(int frame, int up, const Picture& moon) {
    Bytes state;
    if (frame <= 0 || !host_.save(state)) return;
    const uint32_t head[4] = {(uint32_t)frame, (uint32_t)up, moon.width, moon.height};
    const auto* h = reinterpret_cast<const uint8_t*>(head);
    const auto* p = reinterpret_cast<const uint8_t*>(moon.rgba.data());
    Bytes file(h, h + sizeof head);
    file.insert(file.end(), p, p + (size_t)moon.width * moon.height * 4);
    file.insert(file.end(), state.begin(), state.end());
    write(prefix_ + ".part", file);
  }

  bool resume(int& frame, int& up, Picture& moon) {
    Bytes file;
    uint32_t head[4];
    if (!read(prefix_ + ".part", file) || file.size() < sizeof head) return false;
    std::copy_n(file.begin(), sizeof head, reinterpret_cast<uint8_t*>(head));
    if (head[2] > 4096 || head[3] > 4096) return false;
    const size_t size = (size_t)head[2] * head[3] * 4, at = sizeof head + size;
    if (file.size() <= at || !host_.load(Bytes(file.begin() + (std::ptrdiff_t)at, file.end()))) return false;
    frame = (int)head[0];
    up = (int)head[1];
    moon.width = head[2];
    moon.height = head[3];
    moon.rgba.resize(size / 4);
    std::copy_n(file.begin() + sizeof head, size, reinterpret_cast<uint8_t*>(moon.rgba.data()));
    return true;
  }

  int done(int frame) const { return std::min(99, (before_ + frame) * 100 / all_); }

  bool known(const std::string& path) const {
    FILE* f = pictures_.empty() ? nullptr : std::fopen(path.c_str(), "rb");
    if (f) std::fclose(f);
    return f != nullptr;
  }

  // Whether the middle of the moon is yellow already.
  static bool moonUp(const Picture& p) {
    const size_t at = (size_t)40 * p.width + 136 * (p.width / 256);
    if (at >= p.rgba.size()) return false;
    const uint32_t c = p.rgba[at], red = c & 0xff, blue = c >> 16 & 0xff;
    return red > 150 && red * 10 > blue * 18;
  }

  void readSide() {
    Bytes file;
    if (!side_.empty() || !read(pictures_ + ".side", file) || file.size() != (size_t)kSideW * kSideH * 4) return;
    side_.resize((size_t)kSideW * kSideH);
    std::copy(file.begin(), file.end(), reinterpret_cast<uint8_t*>(side_.data()));
  }

  bool read(const std::string& path, Bytes& out) const {
    if (prefix_.empty()) return false;
    FILE* f = std::fopen(path.c_str(), "rb");
    if (!f) return false;
    out.clear();
    uint8_t chunk[64 * 1024];
    size_t n;
    while ((n = std::fread(chunk, 1, sizeof chunk, f)) > 0) out.insert(out.end(), chunk, chunk + n);
    std::fclose(f);
    return !out.empty();
  }

  void write(const std::string& path, const Bytes& data) const {
    if (prefix_.empty()) return;
    const std::string tmp = path + ".tmp";
    FILE* f = std::fopen(tmp.c_str(), "wb");
    if (!f) return;
    bool ok = std::fwrite(data.data(), 1, data.size(), f) == data.size();
    ok = std::fclose(f) == 0 && ok;
    if (!ok || std::rename(tmp.c_str(), path.c_str()) != 0) std::remove(tmp.c_str());
  }

  Host host_;
  std::string prefix_, pictures_;
  int before_ = 0, all_ = 1;  // frames of the preparation, for its progress
  Bytes room_, game_, wram_, sram_;
  Picture picture_;
  std::vector<uint32_t> side_;
  bool title_ = false;
  int song_ = -1;
};

}  // namespace rudra
