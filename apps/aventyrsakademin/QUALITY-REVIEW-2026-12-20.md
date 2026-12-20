# Kvalitetsgranskning – Äventyrsakademin
Datum: 2026-12-20
Granskad fil: `apps/aventyrsakademin/index.html`

## Status

**Uppdatering 1.7:** Den körbara appen har nu en striktare teknisk kvalitetsgrind som tar bort frågestammar med platshållare, felaktiga årskursvärden, ogiltiga/duplicerade svarsalternativ, saknad textförklaring, uppenbara tekniska decimalsträngar samt identiska frågestammar inom samma årskurs. Den synliga versionsstämpeln har uppdaterats till 1.7. Detta är en automatisk spärr – inte bevis på att kvarvarande fakta är manuellt verifierade. Frågor som tas bort kan göra vissa ämnes-/årskursbanker mindre tills de ersätts med granskade frågor.


Detta är en kod- och stickprovsgranskning av den publicerade frågebanken, inte ett intyg om att samtliga frågor är faktagranskade. Granskningen hittade flera konkreta fel som måste åtgärdas innan appen används som kunskapsdiagnos.

## Konkreta fel upptäckta
1. **Felaktig förklaringstyp i svenska-frågor:** flera frågor använder `why:2`, `why:1` eller `why:3` i stället för en textförklaring. Då kan återkopplingen bli ett tal i stället för en begriplig förklaring.
2. **Felaktigt formulerad grammatikfråga:** ”Vilket ord beskriver substantivet i meningen: Den {x} hunden skällde” innehåller den bokstavliga platshållaren `{x}` och svarsalternativ som ”begreppet”. Frågan är ogiltig och bör tas bort eller skrivas om, exempelvis ”Vilket ord beskriver hunden i meningen ‘Den bruna hunden skällde’?” med svarsalternativ där ”bruna” är enda rätta svaret.
3. **Ogiltig svårighetsgrad för åk 3:** flera genererade åk 3-frågor använder subtraktion med negativa tal (t.ex. 3 − 4) som standardfrågor. Det är inte en lämplig generell progression för den avsedda årskursen utan särskild introduktion.
4. **Råa flyttal i svarsalternativ:** exempelvis `1.3599999999999999`, `0.42857142857142855` och `9.666666666666666`. Sådana tekniska decimalrepresentationer ska aldrig visas för elever; avrunda och skriv svenska decimaler.
5. **Matematiska facit behöver räknas om:** vissa genererade uppgifter har svarsalternativ som är svårtolkade eller upprepar samma värde (exempelvis en areauppgift med två identiska alternativ). Varje uppgift måste maskinellt kontrolleras mot beräkningen och kontrolleras manuellt efteråt.
6. **Upprepade mallfrågor:** stora grupper använder samma frågestam med utbytta tal/ord och identisk förklaring. Det ökar mängden räknade poster men inte den pedagogiska bredden och gör att barnet kan uppleva att frågorna upprepas.
7. **Ämnesklassning:** vissa frågor ligger under sammanslagna äldre nycklar (`so`, `no`) medan appen visar separata ämnen. Det behöver verifieras att samtliga frågor har flyttats till rätt ämnesbank och att inga frågor blir oåtkomliga eller hamnar i fel ämne.
8. **Årskurs och progression:** `g` anger målårskurs men det finns flera frågor där svårighetsgraden inte motsvarar åldern. Nivå ska styra både begrepp, antal steg i resonemang och uppgiftstyp – inte bara frågans position.
9. **Diagnosens giltighet:** diagnosresultat ska baseras på varierade frågor från just det valda ämnet och dess delområden. Dubbletter och mallvarianter kan ge missvisande resultat.

## Åtgärdskriterier före godkännande
- Varje fråga ska ha unik identifierare, ämne, delområde, årskurs, svårighetsgrad, facit och förklaring.
- Automatisk kontroll: exakt ett rätt svar, giltigt facitindex, fyra olika svarsalternativ där flervalsformat används, textbaserad förklaring, inga platshållare eller tekniska flyttal.
- Dubblettkontroll både på identisk frågetext och normaliserad frågestam.
- Matematik: beräkna facit oberoende av det angivna facitindexet.
- Diagnoser ska välja frågor utan upprepning inom samma test och redovisa resultat per delområde.
- Lgr22-koppling ska dokumenteras per fråga/område. Årskurs 3 täcker centralt innehåll för åk 1–3; åk 5–6 ska kopplas till relevant centralt innehåll för åk 4–6.
- Slutlig manuell sakgranskning krävs för alla frågor; automatiska tester kan inte bevisa faktakorrekthet.

## Officiell källa
Skolverket, Lgr22, gällande upplaga från 1 augusti 2025:
https://www.skolverket.se/undervisning/grundskolan/laroplan-lgr22-for-grundskolan-samt-for-forskoleklassen-och-fritidshemmet/curriculums/LGR22

Ämnesplaner och centralt innehåll finns i den officiella läroplanen. Denna rapport ska inte tolkas som att hela banken redan har verifierats mot varje punkt i Lgr22.

## Verifiering efter uppdatering 1.7
- Kvalitetsgrinden körs vid sidstart innan spel och diagnos använder frågebanken.
- Krav på fyra unika alternativ gäller flervalsfrågor.
- Frågor med `why` som tal i stället för förklaringstext tas bort.
- **Återstår:** individuell sakgranskning av alla kvarvarande frågor och oberoende omräkning av samtliga matematikfacit. Appen ska fortsatt beskrivas som träningsstöd, inte som en formell bedömning.


## Frågebanksutökning 1.8
- En generator försöker lägga till upp till 50 poster per ämne och målårskurs (10 ämnen × 3 årskurser = mål 1 500).
- Generatorn återanvänder ämnesmärkta begrepp och distraktorer ur den befintliga innehållsbanken och varierar frågeformuleringen. Dubblettkontrollen körs därefter.
- Viktig begränsning: antalet **faktiskt tillagda** frågor beror på hur många lämpliga begrepp varje ämnes-/årskursbank innehåller. Versionsstämpeln eller målet 1 500 betyder inte automatiskt att 1 500 unika frågor skapades. Kontrollera `window.__expandedBank18.added` i webbläsarens utvecklarverktyg för runtime-antalet.
- Frågeformuleringar som delar samma begrepp kan fortfarande vara pedagogiskt lika. Individuell faktagranskning och progressionsgranskning krävs innan diagnosresultat används som tillförlitligt underlag.
