// What has been said lately and where: the notebook of the bottom screen, kept in a file.
//
// The game writes the name of a place on entering it, as one of a list of 128. The rooms inside
// say nothing: they keep the name they were reached with, and the entrance in the world too.
#pragma once

#include <cstdio>
#include <deque>
#include <map>
#include <set>
#include <string>
#include <utility>

namespace rudra {

class Journal {
 public:
  struct Place {
    int name = -1;   // -1: not known
    int part = -1;   // a floor, a shop... inside it
    bool operator==(const Place& o) const { return name == o.name && part == o.part; }
  };
  struct Said {
    Place place;
    std::string text;
  };
  using Entrances = std::map<std::pair<int, int>, int>;

  static constexpr size_t kMost = 200;
  static constexpr int kWorld = 10;  // the first scenes are the world

  // A name that says little by itself: shop, inn, floor 2...
  static bool isPart(int name) { return name >= 96 || name == 39; }

  void open(const std::string& path) {
    *this = Journal();
    path_ = path;
    FILE* f = path.empty() ? nullptr : std::fopen(path.c_str(), "rb");
    if (!f) return;
    std::string line;
    for (int c; (c = std::fgetc(f)) != EOF;) {
      if (c != '\n') { line += (char)c; continue; }
      int a, b, d, n = 0;
      if (std::sscanf(line.c_str(), "s\t%d\t%d\t%d", &a, &b, &d) == 3) scenes_[a] = {b, d};
      else if (std::sscanf(line.c_str(), "e\t%d\t%d\t%d", &a, &b, &d) == 3) entrances_[{a, b}] = d;
      else if (std::sscanf(line.c_str(), "t\t%d\t%d\t%n", &a, &b, &n) == 2 && n) {
        said_.push_back({{a, b}, unfold(line.substr(n))});
      } else if (line.rfind("h\t", 0) == 0) {
        heard_.insert(line.substr(2));
      } else if (line.rfind("m\t", 0) == 0) {
        wrote_.insert({line.substr(2, line.find('\t', 2) - 2), line.substr(2)});
      }
      line.clear();
    }
    std::fclose(f);
  }

  // The scene the game is in, a few times a second. (x, y): the last place in the world, or -1.
  // `shown`: the name written on screen last, or -1.
  void at(int scene, int x, int y, int shown) {
    if (scene != scene_) {
      const bool outside = scene_ < kWorld;
      scene_ = scene;
      stale_ = shown_;
      const auto known = scenes_.find(scene);
      if (scene < kWorld) move({});
      else if (known != scenes_.end()) move(known->second);
      else move(outside ? Place{} : Place{place_.name, -1});
    }
    shown_ = shown;
    if (shown < 0) stale_ = -1;
    if (scene < kWorld || shown < 0 || shown == stale_) return;
    stale_ = shown;
    if (isPart(shown) && place_.name >= 0 && !isPart(place_.name)) move({place_.name, shown});
    else move({shown, -1});
    note(scenes_[scene], place_);
    if (x >= 0) note(entrances_[{x, y}], place_.name);
  }

  // Rooms with no name of their own, once the player has stood in them.
  void settle() {
    if (scene_ >= kWorld && place_.name >= 0) note(scenes_[scene_], place_);
  }

  void say(const std::string& text) {
    if (text.empty()) return;
    if (!said_.empty() && said_.back().text == text) return;
    // Said again a moment later: it is the last one now, instead of being there twice.
    size_t i = said_.size();
    for (int back = 0; i && back < 3; ++back) {
      if (said_[--i].text != text) continue;
      said_.erase(said_.begin() + i);
      break;
    }
    said_.push_back({place_, text});
    if (said_.size() > kMost) said_.pop_front();
    listen(text);
    changed();
  }

  // A mantra of someone in the party: fields split by tabs, the name first. Each story keeps its
  // own in the game; here they are all together.
  void wrote(const std::string& line) {
    const std::string name = line.substr(0, line.find('\t'));
    if (!name.empty()) note(wrote_[name], line);
  }
  const std::map<std::string, std::string>& mantras() const { return wrote_; }
  // Words in capitals of what has been said: how the game writes mantras.
  const std::set<std::string>& heard() const { return heard_; }

  const Place& place() const { return place_; }
  Place placeOf(int scene) const {
    const auto it = scenes_.find(scene);
    return it == scenes_.end() ? Place{} : it->second;
  }
  const Entrances& entrances() const { return entrances_; }
  const std::deque<Said>& said() const { return said_; }
  int version() const { return version_; }

  void save() {
    if (!dirty_ || path_.empty()) return;
    const std::string tmp = path_ + ".tmp";
    FILE* f = std::fopen(tmp.c_str(), "wb");
    if (!f) return;
    for (const auto& [scene, p] : scenes_) std::fprintf(f, "s\t%d\t%d\t%d\n", scene, p.name, p.part);
    for (const auto& [at, name] : entrances_) std::fprintf(f, "e\t%d\t%d\t%d\n", at.first, at.second, name);
    for (const auto& s : said_) std::fprintf(f, "t\t%d\t%d\t%s\n", s.place.name, s.place.part, fold(s.text).c_str());
    for (const auto& [name, line] : wrote_) std::fprintf(f, "m\t%s\n", line.c_str());
    for (const auto& word : heard_) std::fprintf(f, "h\t%s\n", word.c_str());
    const bool ok = !std::ferror(f);
    if (std::fclose(f) == 0 && ok && std::rename(tmp.c_str(), path_.c_str()) == 0) dirty_ = false;
    else std::remove(tmp.c_str());
  }

  // Lines inside a line of the file (and of what the panel gets).
  static std::string fold(std::string s) {
    for (char& c : s) if (c == '\n') c = '\x1f';
    return s;
  }

 private:
  static std::string unfold(std::string s) {
    for (char& c : s) if (c == '\x1f') c = '\n';
    return s;
  }

  void listen(const std::string& text) {
    auto in = [&text](size_t i, char a, char z) { return i < text.size() && text[i] >= a && text[i] <= z; };
    for (size_t i = 0, end; i < text.size(); i = end) {
      for (end = i; in(end, 'A', 'Z'); ++end) {}
      const size_t size = end - i;
      // Whole words, neither accented nor followed by small letters, of the length mantras have.
      const bool whole = (!i || !((text[i - 1] & 0x80) || in(i - 1, 'a', 'z') || in(i - 1, '0', '9'))) &&
                         (end >= text.size() || !((text[end] & 0x80) || in(end, 'a', 'z') || in(end, '0', '9')));
      const std::string word = text.substr(i, size);
      if (size >= 2 && size <= 6 && whole && word != "PV" && word != "PM" && word != "OK") heard_.insert(word);
      if (!size) ++end;
    }
  }

  void changed() { dirty_ = true; ++version_; }
  void move(const Place& p) {
    if (p == place_) return;
    place_ = p;
    ++version_;
  }
  template <typename T>
  void note(T& where, const T& what) {
    if (where == what) return;
    where = what;
    changed();
  }

  std::string path_;
  std::map<int, Place> scenes_;
  Entrances entrances_;
  std::deque<Said> said_;
  std::map<std::string, std::string> wrote_;
  std::set<std::string> heard_;
  Place place_;
  int scene_ = 0, shown_ = -1, stale_ = -1;
  int version_ = 1;
  bool dirty_ = false;
};

}  // namespace rudra
