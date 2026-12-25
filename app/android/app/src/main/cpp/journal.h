// What has been said lately and where: the notebook of the bottom screen, kept in a file.
//
// The game writes the name of a place on entering it, as one of a list of 128. The rooms inside
// say nothing: they keep the name they were reached with, and the entrance in the world too.
#pragma once

#include <algorithm>
#include <cstdio>
#include <deque>
#include <map>
#include <set>
#include <string>
#include <utility>
#include <vector>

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
    int story = -1, day = 0;  // whose, and when: the four stories share the notebook
  };
  // A place gone to.
  struct Step {
    int name, story, day;
  };
  struct Level {
    int before, now;
  };
  using Entrances = std::map<std::pair<int, int>, int>;

  static constexpr size_t kMost = 200, kSteps = 40;
  static constexpr long long kRest = 6 * 3600;  // seconds without playing after which it is another day
  static constexpr int kWorld = 10;  // the first scenes are the world

  // A name that says little by itself: shop, inn, floor 2...
  static bool isPart(int name) { return name >= 96 || name == 39; }

  void open(const std::string& path) {
    *this = Journal();
    path_ = path;
    FILE* f = path.empty() ? nullptr : std::fopen(path.c_str(), "rb");
    if (!f) return;
    std::string line;
    int story = -1, day = 0;
    for (int c; (c = std::fgetc(f)) != EOF;) {
      if (c != '\n') { line += (char)c; continue; }
      int a, b, d, n = 0;
      if (std::sscanf(line.c_str(), "s\t%d\t%d\t%d", &a, &b, &d) == 3) scenes_[a] = {b, d};
      else if (std::sscanf(line.c_str(), "e\t%d\t%d\t%d", &a, &b, &d) == 3) entrances_[{a, b}] = d;
      else if (std::sscanf(line.c_str(), "t\t%d\t%d\t%n", &a, &b, &n) == 2 && n) {
        said_.push_back({{a, b}, unfold(line.substr(n)), story, day});
      } else if (std::sscanf(line.c_str(), "p\t%d\t%d", &a, &b) == 2) {  // of the ones after it
        story = a, day = b;
      } else if (std::sscanf(line.c_str(), "r\t%d\t%d\t%d", &a, &b, &d) == 3) {
        steps_.push_back({a, b, d});
      } else if (std::sscanf(line.c_str(), "l\t%d\t%d\t%d", &a, &b, &d) == 3) {
        levels_[a] = {b, d};
      } else if (long long when; std::sscanf(line.c_str(), "n\t%lld\t%d\t%d", &when, &a, &b) == 3) {
        last_ = when, beasts_ = {a, b};
      } else if (line.rfind("h\t", 0) == 0) {
        heard_.insert(line.substr(2));
      } else if (line.rfind("m\t", 0) == 0) {
        wrote_.insert({line.substr(2, line.find('\t', 2) - 2), line.substr(2)});
      }
      line.clear();
    }
    std::fclose(f);
    // Those of before the places were kept: where things were said.
    if (steps_.empty()) for (const auto& s : said_) step(s.place.name, s.story, s.day);
  }

  // Another moment has been loaded: what is different in it has not been earned now.
  void resume() { loaded_ = true; }

  // A few times a second: whose story it is, its day, the levels of the party by who they are, how
  // many kinds of enemy have been met and the time, in seconds.
  void live(int story, int day, const std::vector<std::pair<int, int>>& party, int beasts, long long now) {
    if (loaded_) {
      if (rest_ < 0 && last_ > 0) rest_ = std::max(0LL, now - last_);
      fresh_ = fresh_ || rest_ >= kRest;
      for (const auto& [who, level] : party) {
        const auto known = levels_.find(who);
        if (known == levels_.end() || known->second.now != level) levels_[who] = {level, level};
      }
      if (last_ <= 0) beasts_ = {beasts, beasts};
      loaded_ = false;
      changed();
    }
    if (story != story_ || day != day_) story_ = story, day_ = day, ++version_;
    bool news = beasts != beasts_.now;
    for (const auto& [who, level] : party) news = news || !levels_.count(who) || levels_[who].now != level;
    if (news) {
      // What was done last time is told until there is something new to tell.
      if (fresh_) {
        beasts_.before = beasts_.now;
        for (auto& [_, l] : levels_) l.before = l.now;
        fresh_ = false;
      }
      beasts_.now = beasts;
      for (const auto& [who, level] : party) {
        const auto known = levels_.find(who);
        if (known == levels_.end() || level < known->second.before) levels_[who] = {level, level};
        else known->second.now = level;
      }
      changed();
    }
    if (now >= last_ + 60 || now < last_) last_ = now, dirty_ = true;
  }

  int story() const { return story_; }
  int day() const { return day_; }
  // Seconds between the last time it was played and this one, or -1.
  long long rest() const { return rest_; }
  int newBeasts() const { return std::max(0, beasts_.now - beasts_.before); }
  Level level(int who) const {
    const auto it = levels_.find(who);
    return it == levels_.end() ? Level{0, 0} : it->second;
  }

  // Of this story and not later than now: another state may be further on.
  std::vector<std::string> saidHere() const {
    std::vector<std::string> out;
    for (const auto& s : ofStory(said_)) out.push_back(s.text);
    return out;
  }
  // The last places before this one, from old to new.
  std::vector<int> cameFrom(size_t most) const {
    std::vector<int> out;
    const auto steps = ofStory(steps_);
    for (size_t i = steps.size(); i-- && out.size() < most;) {
      const int name = steps[i].name;
      if (name != place_.name && std::find(out.begin(), out.end(), name) == out.end()) out.push_back(name);
    }
    std::reverse(out.begin(), out.end());
    return out;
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
    ++named_;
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
    said_.push_back({place_, text, story_, day_});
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
  void forget(const std::string& name) { if (wrote_.erase(name)) changed(); }
  const std::map<std::string, std::string>& mantras() const { return wrote_; }
  // Words in capitals of what has been said: how the game writes mantras.
  const std::set<std::string>& heard() const { return heard_; }

  const Place& place() const { return place_; }
  // Goes up each time the game writes a name.
  int named() const { return named_; }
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
    int story = -1, day = 0;
    for (const auto& s : said_) {
      if (s.story != story || s.day != day) std::fprintf(f, "p\t%d\t%d\n", story = s.story, day = s.day);
      std::fprintf(f, "t\t%d\t%d\t%s\n", s.place.name, s.place.part, fold(s.text).c_str());
    }
    for (const auto& s : steps_) std::fprintf(f, "r\t%d\t%d\t%d\n", s.name, s.story, s.day);
    for (const auto& [who, l] : levels_) std::fprintf(f, "l\t%d\t%d\t%d\n", who, l.before, l.now);
    if (last_ > 0) std::fprintf(f, "n\t%lld\t%d\t%d\n", last_, beasts_.before, beasts_.now);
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
    if (step(p.name, story_, day_)) dirty_ = true;
  }
  bool step(int name, int story, int day) {
    if (name < 0 || isPart(name) || (!steps_.empty() && steps_.back().name == name && steps_.back().story == story)) return false;
    steps_.push_back({name, story, day});
    if (steps_.size() > kSteps) steps_.pop_front();
    return true;
  }
  // Those kept before the stories were told apart only count while there is nothing better.
  template <typename T>
  std::vector<T> ofStory(const std::deque<T>& all) const {
    std::vector<T> out;
    for (const T& t : all) if (t.story == story_ && t.day <= day_) out.push_back(t);
    if (out.empty()) for (const T& t : all) if (t.story < 0) out.push_back(t);
    return out;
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
  std::deque<Step> steps_;
  std::map<int, Level> levels_;
  Level beasts_{0, 0};
  long long last_ = 0, rest_ = -1;
  int story_ = -1, day_ = 0;
  bool loaded_ = true, fresh_ = false;
  std::map<std::string, std::string> wrote_;
  std::set<std::string> heard_;
  Place place_;
  int named_ = 0;
  int scene_ = 0, shown_ = -1, stale_ = -1;
  int version_ = 1;
  bool dirty_ = false;
};

}  // namespace rudra
