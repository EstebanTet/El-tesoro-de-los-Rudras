// Title screen and music player for Rudra no Hihou, both made by the player's own ROM.
//
// Songs play in "the room": the game's naming screen, started without battery saves, where
// the game waits for ever and still takes music requests. The game in progress is put away
// on entering it and comes back exactly as it was. The title picture is the last frame of
// the game's introduction, taken once and kept in a file on the device.
#pragma once

#include <cstdint>
#include <cstdio>
#include <functional>
#include <string>
#include <vector>

namespace rudra {

using Bytes = std::vector<uint8_t>;

// What the stage needs from the emulator. Everything runs on the emulation thread.
struct Host {
  std::function<bool(Bytes&)> save;
  std::function<bool(const Bytes&)> load;
  std::function<void()> reset;
  std::function<void(uint32_t buttons)> run;  // one frame, no sound, no picture on screen
  std::function<uint8_t*()> wram;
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
  // Frames from power-on. The introduction ends in the still title, which stays for about
  // 45 seconds from frame 8300 before the demo starts.
  static constexpr int kTitleFrame = 8700;
  static constexpr int kStartFrame = 300;
  static constexpr int kRoomFrame = 1100;

  explicit Stage(Host host) : host_(std::move(host)) {}

  // Files kept between runs: <prefix>.room and <prefix>.title. Empty = nothing is kept.
  void setCache(std::string prefix) { prefix_ = std::move(prefix); }

  bool active() const { return song_ >= 0; }
  bool atTitle() const { return title_; }
  int song() const { return song_; }
  const Picture& titlePicture() const { return picture_; }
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
    const bool ready = (!title || preparePicture(progress)) && prepareRoom(progress);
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
      if (f % 50 == 0) progress(f * 100 / kRoomFrame);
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
    if (read(prefix_ + ".title", file) && file.size() > 4) {
      const unsigned w = file[0] | file[1] << 8, h = file[2] | file[3] << 8;
      if (w && h && file.size() == 4 + (size_t)w * h * 4) {
        picture_.width = w;
        picture_.height = h;
        picture_.rgba.resize((size_t)w * h);
        std::copy(file.begin() + 4, file.end(), reinterpret_cast<uint8_t*>(picture_.rgba.data()));
        return true;
      }
    }
    powerOn();
    for (int f = 0; f < kTitleFrame; ++f) {
      if (!host_.keepGoing()) return false;
      if (f % 50 == 0) progress(f * 100 / kTitleFrame);
      host_.run(0);
    }
    if (!host_.picture(picture_.rgba, picture_.width, picture_.height)) return false;
    file.assign({(uint8_t)picture_.width, (uint8_t)(picture_.width >> 8),
                 (uint8_t)picture_.height, (uint8_t)(picture_.height >> 8)});
    const auto* p = reinterpret_cast<const uint8_t*>(picture_.rgba.data());
    file.insert(file.end(), p, p + picture_.rgba.size() * 4);
    write(prefix_ + ".title", file);
    return true;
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
  std::string prefix_;
  Bytes room_, game_, wram_, sram_;
  Picture picture_;
  bool title_ = false;
  int song_ = -1;
};

}  // namespace rudra
