# Kvalitetsgranskning – Äventyrsakademin
Datum: 2026-12-20
Granskad fil: `apps/aventyrsakademin/index.html`

## Status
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
