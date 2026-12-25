// g++ -std=c++17 -I.. mantra_words_test.cpp -o t && ./t [rom.sfc]
#include "../mantra_words.h"

#include <cassert>
#include <cstdio>
#include <vector>

using namespace rudra;

int main(int argc, char** argv) {
  std::vector<uint8_t> rom(0x400000);
  size_t at = 0x300100;
  auto put = [&](const std::string& s) {
    for (const char c : s) rom[at++] = c == '<' ? 0x39 : c == '>' ? 0x3a : c == '?' ? 0x1b : c == '.' ? 0x19 : c == ' ' ? 0x50 : c == '_' ? 0 : 0xe6 + c - 'A';
  };
  put("<AQU> NADA <BRA?AM> <ONDA DE> <A> <NOMBRE.> <ESTAESMUYLARGA>");
  at = 0x3f000c;
  put("__LEFNA_____MANTRA______ZZZZZZZZZZZZIGNA________A_B_________");
  const auto words = mantraWords(rom.data(), rom.size());
  assert((words == std::set<std::string>{"AQU", "BRA?AM", "NOMBRE", "LEFNA", "IGNA"}));
  assert(mantraWords(rom.data(), 100).empty());

  std::set<std::string> out;
  mantrasIn("¡NADA DE ESTO! \"BRA?AM\"... ¿LEFNA? Aquí, IGNAs y AQUí no, I AM", words, out);
  assert((out == std::set<std::string>{"BRA?AM", "LEFNA"}));
  mantrasIn("AQU", words, out);
  assert(out.count("AQU"));

  out.clear();
  affixesIn("¡LUS... TOME...\nNATES! NA, no. MEL GRAN TIO. REXA NA", out);
  assert((out == std::set<std::string>{"LUS", "TOME", "NATES"}));

  if (argc > 1) {
    FILE* f = std::fopen(argv[1], "rb");
    const size_t size = std::fread(rom.data(), 1, rom.size(), f);
    std::fclose(f);
    const auto all = mantraWords(rom.data(), size);
    std::printf("%zu:", all.size());
    for (const char* w : {"AL", "AM", "AQU", "ARCA", "ATREVE", "BRA", "CABEZA", "DE", "DESEES", "ESTO", "FIN", "GRAN", "HERIDA", "HOMBRE",
                          "HUMANO", "JADE", "LEFNA", "MALO", "MANO", "MI", "NADA", "ONDA", "PUEDO", "RAZA", "RRRGHH", "SE", "SER", "SURT",
                          "TEMO", "TEMPLO", "TURE", "BRA?AM", "MEHAHAME", "DC", "MEN", "RAT"}) if (all.count(w)) std::printf(" %s", w);
    std::puts("");
  }
  std::puts("ok");
}
