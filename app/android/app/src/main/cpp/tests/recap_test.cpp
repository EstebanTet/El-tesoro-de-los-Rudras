// g++ -std=c++17 -I.. recap_test.cpp -o t && ./t
#include <cassert>
#include <cstdio>

#include "../journal.h"
#include "../recap.h"

using namespace rudra;

template <typename Store>
static void save(const Store& store, const char* path) {
  FILE* f = std::fopen(path, "wb");
  store.write(f);
  std::fclose(f);
}

static void cut() {
  const auto s = sentences("Se oye algo.\nHuey: ¿Qué...?\nMira: ahí.\nEl... jade es mío.\nSion: ¡Vamos a la Torre!");
  assert(s.size() == 5);
  assert((s[0] == Sentence{"", "Se oye algo."}) && (s[1] == Sentence{"Huey", "¿Qué...?"}));
  assert((s[3] == Sentence{"Mira", "El... jade es mío."}) && (s[4] == Sentence{"Sion", "¡Vamos a la Torre!"}));
  assert(sentences("").empty() && sentences(":\n:").size() <= 2);
  assert(hasWord("la Torre.", "Torre") && !hasWord("Torreón", "Torre") && !hasWord("añade", "ade"));
}

static void choose() {
  std::set<std::string> places;
  placeWords("Torre Gigantes", places);
  placeWords("Ruinas de Rulne", places);
  assert(places.size() == 4 && !places.count("de"));
  const std::vector<std::string> said = {
      "Hoy hace un día precioso para pasear.", "Foxy: Esa herida tiene mal aspecto, ¿no te parece?",
      "Sion: ¡Venga, volvamos a la Torre!", "Foxy: Si necesitas algo de la Torre, dímelo.", "Foxy se une."};
  auto best = worthRemembering(said, places, {}, 1);
  assert(best.size() == 1 && (best[0] == Sentence{"Sion", "¡Venga, volvamos a la Torre!"}));
  best = worthRemembering({"Hola.", "Guardia: Todo tranquilo.\nQue descanses."}, places, {});
  assert(best.size() == 1 && best[0].words == "Que descanses.");  // nothing stands out
  assert(worthRemembering({}, places, {}).empty());
}

static void stories() {
  const char* path = "recap_test.tmp";
  std::remove(path);
  const long long day = 86400, t = 1000 * day;
  {
    Journal j;
    j.open(path);
    j.live(0, 1, {{0, 5}, {4, 6}}, 3, t);
    assert(j.rest() == -1 && j.newBeasts() == 0 && j.level(0).now == j.level(0).before);
    j.at(123, 5, 6, 33);
    j.say("De Sion, el primer dia.");
    j.live(0, 2, {{0, 6}, {4, 6}}, 5, t + 100);
    j.at(124, 5, 6, 40);
    j.say("De Sion, el segundo.");
    j.live(2, 1, {{2, 9}}, 5, t + 200);  // another state, of Surlent
    j.say("De Surlent.");
    assert(j.saidHere() == std::vector<std::string>{"De Surlent."});
    j.live(0, 1, {{0, 6}, {4, 6}}, 5, t + 300);
    assert(j.saidHere() == std::vector<std::string>{"De Sion, el primer dia."});  // nothing of later days
    j.live(0, 2, {{0, 6}, {4, 6}}, 5, t + 400);
    save(j, path);
  }
  Journal k;
  k.open(path);
  k.live(0, 2, {{0, 6}, {4, 6}}, 5, t + 400 + 2 * day);
  assert(k.rest() == 2 * day && k.newBeasts() == 2 && k.level(0).before == 5 && k.level(0).now == 6);
  assert(k.saidHere().size() == 2 && k.cameFrom(3) == (std::vector<int>{33, 40}));
  k.live(0, 2, {{0, 6}, {4, 7}}, 5, t + 500 + 2 * day);  // something new: last time is over
  assert(k.newBeasts() == 0 && k.level(0).before == 6 && k.level(4).before == 6 && k.level(4).now == 7);
  k.resume();
  k.live(0, 2, {{0, 3}, {4, 9}}, 5, t + 600 + 2 * day);  // an older state: nothing has been earned
  assert(k.level(0).before == 3 && k.level(4).before == 9);
  save(k, path);
  std::remove(path);
}

static void old() {  // a notebook of before the stories were told apart
  const char* path = "recap_test.tmp";
  FILE* f = std::fopen(path, "wb");
  std::fputs("t\t8\t-1\tUno.\nt\t29\t104\tDos.\nt\t29\t-1\tTres.\n", f);
  std::fclose(f);
  Journal j;
  j.open(path);
  j.live(0, 0, {{0, 1}}, 0, 1000000);
  assert(j.saidHere().size() == 3 && j.cameFrom(3) == (std::vector<int>{8, 29}) && j.rest() == -1);
  j.say("Cuatro.");
  assert(j.saidHere() == std::vector<std::string>{"Cuatro."});
  std::remove(path);
}

int main() {
  cut();
  choose();
  stories();
  old();
  std::puts("recap ok");
}
