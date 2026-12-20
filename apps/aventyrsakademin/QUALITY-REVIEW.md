# Äventyrsakademin – kvalitetsgranskning

**Granskat:** 2026-12-20  
**Granskad version:** 1.5  
**Källa för styrdokument:** Skolverkets Lgr22, uppdaterad upplaga som gäller från 1 augusti 2025.

## Resultat av teknisk kontroll

- JavaScript-syntaxkontroll: godkänd.
- Frågebankens nuvarande aktiva poster: 2 127 fördelade på tio ämnen.
- Dubbletter med samma frågestam inom samma årskurs: 0 efter den befintliga rensningen.
- Ogiltiga flervalsfrågor (saknade/felaktiga alternativ eller facitindex): 0 i den senaste körningen.
- Äldre samlingsbanker `so` och `no` är tomma; SO/NO ska hanteras genom de separata ämnena.
- Tre frågor per ämne finns i vissa öppna svar/förklaringsformat, så en kontroll av enbart flervalsalternativ är inte en fullständig innehållskontroll.

## Viktiga fynd – inte godkänd som fullständigt faktagranskad ännu

Automatisk kontroll kan verifiera struktur, dubbletter och att facit pekar på ett befintligt alternativ. Den kan **inte** fastställa att varje faktapåstående, distraktor eller pedagogisk nivå är korrekt. Därför ska appen inte beskrivas som individuellt faktagranskad fråga för fråga ännu.

Den automatiska ämnesdelsklassningen är ojämn. Exempel i nuvarande bank:
- Samhällskunskap: samtliga frågor hamnar i reservdelen ”Begrepp och problemlösning”.
- Fysik: 163 av 194 hamnar i ”Krafter, rörelse och energi”.
- Engelska: bara en fråga hamnar i ”Läsning och kommunikation”.
- Matematik: få frågor är klassade som algebra respektive statistik/sannolikhet.

Det här visar att ämnesblockens klassning behöver byggas ut och kontrolleras mot frågornas faktiska innehåll innan blockdiagnoser kan betraktas som tillförlitliga.

## Principer för fortsatt kvalitetssäkring

1. Varje fråga ska ha ämne, årskurs, kunskapsblock, svårighetsnivå, svar och kort förklaring.
2. Facit ska kontrolleras mot frågestammen – inte bara mot ett index. Alternativ ska vara entydiga och inga två alternativ får båda kunna vara rätt.
3. Frågor ska vara skrivna med egna formuleringar. Lgr22 används som styrdokumentskälla för innehåll och progression, inte som en källa att kopiera frågor från.
4. Blocken ska bygga på relevanta delar av centralt innehåll och ämnets syfte. Diagnosen efter nivå 5, 10, 15 osv. ska bara testa det block/ämne som eleven faktiskt tränat på och ha en separat resultatprofil.
5. Progression ska handla om ökande kognitiv utmaning: identifiera begrepp → tillämpa → jämföra/förklara → lösa nya problem/resonera. Att bara byta siffror eller formulera om samma fråga räcker inte.
6. Resultatet är ett träningsunderlag, inte ett betyg eller en formell bedömning av elevens kunskaper.

## Officiella källor

- Skolverket, Lgr22 (gällande version från 2025-08-01): https://www.skolverket.se/undervisning/grundskolan/laroplan-lgr22-for-grundskolan-samt-for-forskoleklassen-och-fritidshemmet/curriculums/LGR22
- Skolverket, Matematik: https://www.skolverket.se/undervisning/grundskolan/laroplan-lgr22-for-grundskolan-samt-for-forskoleklassen-och-fritidshemmet/curriculums/LGR22/GRGRMAT01
- Skolverket, Svenska: https://www.skolverket.se/undervisning/grundskolan/laroplan-lgr22-for-grundskolan-samt-for-forskoleklassen-och-fritidshemmet/curriculums/LGR22/GRGRSVE01
- Skolverket, Engelska: https://www.skolverket.se/undervisning/grundskolan/laroplan-lgr22-for-grundskolan-samt-for-forskoleklassen-och-fritidshemmet/curriculums/LGR22/GRGRENG01

## Status

**Tekniskt grundtest godkänt; innehållsgranskning pågår.** Nästa godkännandepunkt är manuell granskning av frågor i varje årskurs och ämnesblock, därefter test av diagnosflöden och versions-/cachebeteende på iPhone.
