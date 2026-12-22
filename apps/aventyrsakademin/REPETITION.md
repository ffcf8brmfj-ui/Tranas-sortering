# Dagens repetition – version 2.42

Tillgänglig för de tre barnprofilerna, Mästaren 20+ (solo) och Mästarligan.
Den separata testmiljön för spargrisen är oförändrad. Ingen databasändring,
nya betaltjänster eller ny lagringsnyckel. Barnens och solospelarens befintliga
lagringsnycklar bevaras; ligan sparar repetition i den befintliga
versionskontrollerade spelarögonblicksbilden.

## Schemat

- Varje faktiskt besvarad källfråga i övning, diagnos eller repetition får
  en egen plan. Första repetitionen efter 24 timmar; rätt vid planerad
  repetition ger 3, 7 och därefter 14 dagar. Efter 14 dagar ligger intervallet
  kvar på 14. Ett felsvar återställer till 1 dag. Tidiga rätta svar i ordinarie
  träning skjuter inte upp nästa repetition; tidiga felsvar kan tidigarelägga den.
- Tidigare historik saknar besvarandedatum: säkert matchade frågor i befintlig
  historik blir redo vid första öppningen. Felsvar prioriteras när väntetid är
  densamma. Inga påhittade historiska tider. Vid rätt svar från denna första
  historiska kö får frågan ett nytt 1-dagarsintervall.
- Validering mot aktuell frågebank för respektive ämne och årskurs. ID plus
  innehållssignatur; äldre ID utan säker text-/facitmatch hoppas över. När ett
  frågeinnehåll byts ut visas inte den gamla frågan. Åk 3/5 delar mattens
  kandidatpool men inte repetitionsdata.
- Högst 8 frågor per omgång, fördelade över övade ämnesområden när det finns
  alternativ. Äldre förfallna frågor prioriteras; samma begreppsnyckel visas
  inte två gånger i samma omgång. Fler omgångar kan startas om det finns frågor
  kvar. Ingen daglig prestationsbestraffning. Frågor som inte är redo hoppas över.
- Repetition körs som separat flervalsövning med förklaring, manuellt nästa
  steg och räknekladd för matte. Den kan pausas och återupptas; rätt/fel och
  nästa repetition sparas omedelbart. Kan pausa en diagnos utan att ändra
  redan sparade diagnossvar. Ingen vanlig inlärningsstjärna, XP, spargrisstjärna,
  ligastjärna eller checkpoint tilldelas av repetition.
- Kompakt separat `progress[subject].reviewHistory` (max 80) bidrar tillsammans
  med ordinarie svar till kunskapskartan och svårighetsanpassningen. Ordinarie
  frågehistorik, valda frågesnapshots, nivåindex och diagnostikkvitton ändras
  inte. Ordinarie övnings-/diagnosurval använder fortsatt ordinarie historik
  för att undvika att repetitionshistorik blockerar diagnosens urval.
- Dagens repetition uppdateras vid återgång till appen, nya svar och varje
  minut när appen ligger öppen. Schemat baseras på enhetens klocka, inte
  kalenderdagsskifte; inga pushpåminnelser. Offline i barn- och sololäge
  med den cachelagrade appen; ligan återanvänder befintliga synkregler och
  behöver nät vid första anslutning/återöppning av ligaläget.

Frågebanker oförändrade: barn rev 2.36, vuxna rev 2.40; cache v67.
Inga ändringar av ekonomisk bokföring, API, autentisering eller policy.

## Testning

`tests/repetition.cjs`: schema, historikmigrering, tidiga och sena svar,
års-/profilisolering, blandade ämnesområden, max åtta, dubbla knapptryck,
återupptagning, gamla/ändrade källfrågor och frågor som inte längre förfallit.
`tests/adult.cjs`: 100 vuxennivåer och lika många ligakvitton, paus mitt i
verklig simulerad diagnos och ny session, ligapoäng oförändrade. Kontroll av
molnögonblicksbildens storlek (under befintligt 1,4 MB-tak).
`tests/regression.cjs`: befintliga skolregressioner plus repetition och
isolering hos samtliga tre barn, inklusive delad mattebank.

Denna modell är en första praktisk tidsbaserad repetitionsstrategi, inte en
vetenskapligt kalibrerad modell eller ett mått på elevens skolbetyg. Fysiska
mobiltester och pedagogisk utvärdering med familjen återstår.
