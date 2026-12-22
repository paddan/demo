# HYPERDRIFT

En oändlig audiovisuell resa som aldrig upprepar sig. Allt ryms i en enda körbar fil på **70 KB**, skriven i C med Metal-shaders och en egen synt.

```
make            # bygger ./hyperdrift
./hyperdrift    # helskärm, ESC avslutar
```

Flaggor: `-w` fönster, `-m` utan ljud, `-t sekunder` hoppa framåt, `-s frö` spela upp en viss resa igen.

## Idén

En dirigent gör om ett sektionsnummer *k* till allt som spelas och visas. Det sker deterministiskt och utan slut.

- **Musiken:**
  - Var åttonde sektion (en "movement") byts tonart, modus, tempo (94–121 BPM), padklang (supersaw, formantkör eller FM-glas) och leadklang.
  - Ackordföljden tas fram med en Markovkedja över skalstegen.
  - Varje sektion får en nykomponerad melodi: ett tvåtaktsmotiv som sekvenseras längs ackorden.
  - Sektionerna är ambient, build, drop eller break och följer en mall som slumpas per movement. Builds har riser och virvel, breaks har downlifter, och drops slår in med impact och vitblixt.
- **Bilden:**
  - Varje sektion är en ny värld. Familjen dras ur blandade påsar, så samma familj kommer aldrig två gånger i rad. Lugna sektioner drar ur en lugn påse och intensiva ur en intensiv.
  - Världen får 16 slumpade kontinuerliga parametrar och en genererad färgpalett (analog, komplementär, triadisk eller split).
  - Ibland läggs kameramodifierare på: kalejdoskop, fisheye eller roll. Ibland används CRT-stil.
  - Övergången väljs bland sex typer: ljusupplösning, portal, glitchskivor, brinnande brus, zoom genom blixt och diagonala jalusier.
  - Världen får ett genererat namn ("SECTOR 0042 / VAELORNYX EVENT HORIZON") som skrivs ut som en HUD-text, och outrun-världen får en egen genererad dikt som sinusscroller.
- **13 familjer:** nebula (kaliset-volym), neontunnel (polygonal, 3–9 sidor), apollonisk katedral, KIFS-gitter, kvicksilverträdgård, outrun, gasjätte med ringar och måne, svart hål med gravitationslinsning och dopplerskiftad ackretionsskiva, gyroidrev, mandelbox-citadell, kubhav (DDA-kolumner som andas med basen), retro-twister med copperbars samt norrsken över en spegelsjö.
- **Synk:** Bilden räknar ut trummornas envelopper ur samma mönsterfunktioner som synten använder, vid den sampleposition som AudioQueue faktiskt spelar. Därför slår visualiseringen exakt i takt även efter flera timmar.
- **Varje körning är unik:** fröet tas från klockan. Tiden per scen är lokal och den globala tiden wrappas, så precisionen håller i timmar. Den är kontrollerad vid 10 timmar.

## Teknik

- C mot Cocoa, Metal och AudioToolbox via Objective-C-runtimen, utan några ramverk utöver systemets.
- Shaderkällan, 53 KB Metal, minifieras och LZMA-packas vid bygget av `tools/pack.c` och kompileras vid start.
- HDR-scener renderas till RGBA16F. Post-passet sköter två-scens-övergångar, bicubic mip-bloom, kromatisk aberration, glitch, CRT, CoreText-text med chrome, HUD och scroller, ACES och grain.
- Upplösningen styrs dynamiskt mot GPU-tiden. På M5 Max i 7680×3240 går det i cirka 120 fps.
- Synten har polyBLEP-oscillatorer, TPT-SVF-filter, FM, ping-pong-delay, Freeverb-hall, sidechain och peak-limiter.

## Utveckling

`make dev` bygger `build/hyperdrift-dev` med extra verktyg:

- `--plan N` listar sektionerna.
- `--shot t fil.png [w h]` renderar en bildruta.
- `--sheet fil.png kol rad w h t0 dt` renderar ett kontaktark.
- `--bench w h` mäter GPU-tiden per familj.
- `--wav sek fil.wav` skriver ut ljudet.

Miljövariablerna `FAM=n` tvingar en viss familj, `SEED=n` sätter fröet och `MUTE=bitmask` stänger av stämmor.
