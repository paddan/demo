# HAPAX

*Hapax legomenon*: något som förekommer en enda gång. Inbyggd macOS-demo i C, Objective-C och Metal, en enda körbar fil under 100 kB.

    ./hapax      # helskärm, ljud på, Esc avslutar

Kräver Apple Silicon och macOS 14 eller senare.

## Idéerna

- **Demon skriver sig själv.** Det finns inga lagrade scener. En grammatik (`src/worlds.txt`) skriver ett nytt shaderprogram för varje värld, och det kompileras medan den förra visas.
- **Kritikern.** Kandidater provspelas osynligt i miniatyr. Tråkiga världar, och sådana som liknar någon av de 4096 senast visade, väljs bort.
- **Inga klipp.** Nästa värld växer fram som en kristall inne i den nuvarande och lever redan när kameran faller in i den.
- **Toner är ljus.** Varje ton blir ett ljusskal som sveper genom geometrin, med tonhöjden som färg och panoreringen som plats.
- **Väggarna svarar.** 32 strålar från kameran mäter avståndet till väggarna, och avstånden är ekonas fördröjning.
- **Svärmen.** Upp till två miljoner partiklar följer med genom alla världar, lyser upp dem och skriver deras namn.

Varje värld får ett nummer genom en bijektion på 64 bitar, så samma program återkommer inte under en körning.

## Filer

| | |
|---|---|
| `src/worlds.txt` | grammatiken: 20 arter av världar, himlar, material och strömmar |
| `src/prelude.metal` | ljus, material, resan mellan världar, svärmen |
| `src/fixed.metal` | bloom, exponering, färg, partikelritning |
| `src/synth.c` | musik och ljudsyntes i realtid |
| `src/main.m`, `src/show.h` | grammatikmotor, kritiker, kamera, regi, fönster |
| `build.sh` | bygger `hapax` och stoppar om filen blir över 100 000 byte |
| `dev.sh` | bygger testverktyget `build/dev` (stillbilder, film, bildtakt) |
