# 2.50 – Utökad vuxenfrågebank

Mathias prioriterade utökning före nästa breda granskningsetapp.
Här tillförs 192 egenformulerade frågevarianter, fyra i varje nivå i de sex
minsta ämnesbankerna. Alla 1 196 aktiva poster från revision 2.49 bevaras
ordagrant, med samma ID, facit, alternativ, förklaringar och svårighetsgrad.
Barnbanken och övriga vuxenämnen ändras inte.

| Ämne | Tidigare | Nya | Totalt |
|---|---:|---:|---:|
| Geografi | 104 | 32 | 136 |
| Historia | 104 | 32 | 136 |
| Fysik | 104 | 32 | 136 |
| Kemi | 104 | 32 | 136 |
| Biologi | 104 | 32 | 136 |
| Samhällskunskap | 104 | 32 | 136 |

Totalt 1 388 aktiva vuxenfrågor, 100 nivåer och 24 checkpoints.
Barnbanken har fortsatt 4 146 poster, vilket ger 5 534 aktiva frågeposter
i hela appen. Antal poster är inte nödvändigtvis antal unika begrepp.

## Innehåll

Nya geografiska platser, karttolkning och klimatprocesser; historiska personer,
samhällsprocesser och källkritik; fysikens begrepp och tillämpade räkneproblem;
kemins reaktioner, joner och analys; cellbiologi, genetik, ekologi och biologisk
metod; politiska institutioner, ekonomiska och statistiska resonemang.
35 kvantitativa facit har kontrollerats oberoende med numeriska tester och
explicita kontrollvärden. Frågetexter har kontrollerats för exakta dubletter
och närliggande formuleringar. Innehållet har genomgått en riktad kontroll,
inte en fullständig professionell faktagranskning eller lärargranskning.
Vissa frågor tränar avsiktligt samma begrepp med en annan tillämpning.

Källstöd för delar av innehållet (egenformulerade frågor och förklaringar):
- NOAA: https://ecowatch.noaa.gov/regions/great-lakes/lake-michigan
- Great Lakes Commission: https://www.glc.org/lakes/lake-michigan
- Save the Water: https://www.savethewater.org/water-facts-list/the-congo-river-crosses-the-equator-twice
- NASA: https://science.nasa.gov/solar-system/orbits-and-keplers-laws/
- Kungahuset: https://www.kungahuset.se/kungl.-huset/atten-bernadotte/karl-xiv-johan
- SCB: https://www.scb.se/hitta-statistik/statistik-efter-amne/befolkning-och-levnadsforhallanden/befolkningens-sammansattning-och-utveckling/demografisk-analys/produktrelaterat/rapporter/utvandring/
- OpenStax University Physics: https://openstax.org/books/university-physics-volume-1/pages/16-6-standing-waves-and-resonance och https://openstax.org/books/university-physics-volume-2/pages/10-2-resistors-in-series-and-parallel
- OpenStax Chemistry: https://openstax.org/books/chemistry-2e/pages/14-7-acid-base-titrations och https://openstax.org/books/chemistry-2e/pages/chapter-17
- OpenStax Biology: https://openstax.org/books/biology-2e/pages/4-3-eukaryotic-cells och https://openstax.org/books/biology-2e/pages/16-5-eukaryotic-post-transcriptional-gene-regulation
- SKR: https://skr.se/demokratiutveckling/kommunalrevision.7956.html
- EU: https://european-union.europa.eu/institutions-law-budget/institutions-and-bodies/search-all-eu-institutions-and-bodies/court-justice-european-union-cjeu_en
- EUR-Lex: https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=legissum%3Asubsidiarity
- FN: https://www.un.org/en/ga/about/background.shtml

## Kompatibilitet

Varje utökad nivå har nu sex alternativa övningsfrågor (en per ursprunglig
övningsplats). Nya ID:n slutar på -a50 och variantOf pekar på ursprunglig
frågeplats. Väljaren använder befintlig mekanism: mindre nyligen visade
frågor prioriteras, gamla frågesnapshots behålls, repetition får nya källor
när de övats. De sex obligatoriska övningarna och fem diagnosfrågorna är
oförändrade i antal. Ingen förändring av nivåordning eller poängregler.

Katalogen på servern innehåller efter migreringen 1 746 poster: 1 388 aktiva
och 358 arkiverade. Före revisionen var antalet 1 554. Äldre ID:n och gamla
veckoomgångar bevaras. För nya, inte frysta veckoomgångar kan de nya frågorna
väljas genom befintlig frågepool. Ingen ändring av RPC, behörigheter,
databasstruktur eller lokala lagringsnycklar; inga nya betaltjänster.

Generator: tools/build-adult-bank.py (byteidentisk rekonstruktion av 2.49
innan tools/adult-expansion-250.txt appliceras). Räknekontroll:
tools/audit-adult-250.py. Full klientregression inklusive 100 ligakvitton.
SQL-test: supabase/tests/adult-expansion-250.sql, isolerade syntetiska
medlemmar i rollback (96 kvitton, 12 nekade ogiltiga försök, 52 veckor).
Appversion 2.50 och service worker-cache aventyrsakademin-v77.
