# XENOGENESIS

En oändlig demo för macOS 14+ på Apple Silicon. En enda körbar fil, 88 kB. **Esc** avslutar.

    ./XENOGENESIS

- **Den skriver sin egen kod.** Varje scen är nygenererad Metal-kod som kompileras i bakgrunden medan den förra spelas. Koden visas nere till vänster.
- **Naturligt urval.** Flera kandidater provrenderas och poängsätts på kontrast, detalj och ljus; den bästa får visas. Attraktorer väljs i stället via en sökning bland slumpade ekvationssystem.
- **Bilden är materia.** I övergångarna splittras bilden i 3,5 miljoner partiklar som stavar nästa världs namn och sedan bygger upp den.
- **Nio familjer:** fraktaltunnlar, ljudstyrd stad, exoplaneter, 4D-polytoper, flytande metall och glas, turbulens, svart hål med böjt ljus, kaotiska attraktorer (6 M partiklar) och en slemsvampskoloni (6 M agenter).
- **Livesyntad musik.** Skala, ackord, rytm och tempo komponeras om för varje scen. Ljudklockan styr bilden.
- **Adaptiv upplösning** siktar på 120 bilder/s.

Bygg: `./build.sh` (kräver Xcode och python3). `./build.sh dev` ger `build/xg-dev` för stillbilder, wav och uthållighetstest, se `src/dev.h`.
