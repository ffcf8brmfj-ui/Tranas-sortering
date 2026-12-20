# Äventyrsakademin – kontrollrapport 2026-12-20

## Omfattning och begränsningar
Kontrollerad källa: `apps/aventyrsakademin/index.html` på standardgrenen i GitHub.
Filstorlek vid kontroll: 354098 tecken.
Innehållsbankens begreppsposter som matchar strukturen `["etikett","beskrivning","rätt svar","felalternativ"...]`: 300.
Detta är en **statisk kod- och strukturkontroll**. Ingen webbläsarkörning, fullständig exekvering av appen eller individuell sakgranskning av alla frågor har genomförts. Antalet begreppsposter får inte förväxlas med antalet fungerande, unika och faktagranskade frågor.

## Inventering av frågebanken – antal ej fastställt

Den första regex-baserade räkningen av bankposter visade sig inte vara tillförlitlig: den räknade delar av den stora NO-banken felaktigt. Därför ska inga totalsiffror från den första räkningen användas. Filen innehåller:
- en grundbank med fem äldre nycklar: `matte`, `svenska`, `engelska`, `so` och `no`;
- tilläggsfrågor som lagts in i separata `push`-anrop;
- en utökad begreppsbank med poster av formen `["etikett","beskrivning","rätt svar", ...]`.

Den här granskningen har **inte** fastställt ett exakt antal unika, giltiga frågor per ämne och årskurs. För att göra det korrekt måste appens faktiska JavaScript köras och varje resulterande bankpost valideras. Det vore missvisande att presentera en uppskattad siffra som verifierad.

## Identifierade risker
1. Äldre banknycklar `so` och `no` är grova ämnesgrupper. De måste mappas explicit till geografi, historia, religionskunskap, samhällskunskap, biologi, fysik och kemi; klassning med sökord är inte tillräcklig.
2. En generator kan öka antalet poster genom att omformulera samma beskrivning. Det ska inte räknas som självständigt pedagogiskt innehåll.
3. En giltig svarindexkontroll visar inte att facit är sant. Matematikfacit behöver räknas om separat; faktapåståenden behöver jämföras med tillförlitliga ämneskällor.
4. Frågor med fyra alternativ måste ha exakt ett rätt svar och tre rimliga men entydigt felaktiga alternativ.
5. Årskursmärkning är inte i sig bevis på progression. Svårighet ska dokumenteras per kunskapsblock och uppgiftstyp.
6. Diagnoser behöver undvika upprepningar och rapportera resultat per ämne och delområde.
7. Appen måste testas i faktisk webbläsare för att kontrollera att diagnosknappar, progression, omstart och sparade profiler fungerar efter ändring.

## Kontrollplan per fråga
Varje fråga ska ha:
- stabilt ID, ämne, delområde, årskursintervall och svårighetsgrad;
- källa eller Lgr22-koppling till centralt innehåll;
- facit oberoende kontrollerat;
- fyra unika alternativ med exakt ett rätt svar;
- begriplig förklaring;
- dubblettkontroll både på text och på kunskapsmål;
- godkänd status först efter automatisk kontroll och manuell sakgranskning.

## Officiell läroplanskälla
Skolverket, Lgr22: https://www.skolverket.se/undervisning/grundskolan/laroplan-lgr22-for-grundskolan-samt-for-forskoleklassen-och-fritidshemmet/curriculums/LGR22

## Slutsats
Den befintliga koden kan inte på egen hand styrka att 1 500 nya frågor finns eller att alla frågor och facit är korrekta. Rapporten är en kontrollinventering och åtgärdsplan, inte ett intyg om fullständig faktagranskning.


## Kompletterande maskinell strukturkontroll

Körning 20 december 2026 mot den aktuella filen gav följande verifierbara resultat:

- HTML-filen innehåller en inline-JavaScript-del på cirka 343 000 tecken och inga externa script- eller HTTP-länkade CSS-beroenden identifierades.
- Appen deklarerar 10 ämnen: matematik, svenska, engelska, geografi, historia, religion, samhällskunskap, biologi, fysik och kemi.
- Begreppsdatat innehåller 300 poster som matchar den förväntade sexsträngsformen. I dessa 300 matchade poster hittades inga tomma etiketter/beskrivningar/facit och inga identiska svarsalternativ efter normalisering.
- I samma avgränsade datamängd hittades inga identiska normaliserade beskrivningar. Det bevisar inte att två olika formuleringar inte testar samma kunskapsmål.
- Koden innehåller gräns för diagnosens 20 frågor och en omstartsknapp. Förekomst i källkoden är inte samma sak som verifierad fungerande interaktion.

## Kvarstående blockerare för ett fullständigt kvalitetsgodkännande

Det går inte att godkänna innehållet som fullständigt faktagranskat på grundval av dessa kontroller. Ingen verklig webbläsarkörning kunde genomföras i den här kontrollmiljön, och facit till samtliga frågor har inte oberoende verifierats mot ämneskällor. Inte heller har full täckning mot Lgr22 kartlagts fråga för fråga. Därför är appen **inte certifierad som felfri eller färdig för skarp undervisningsbedömning**.

Följande ska inte beskrivas som genomfört: individuell faktakontroll av alla facit, komplett kontroll av alla distraktorer, verklig iPhone/Safari-testning eller fullständig Lgr22-mappning.

## Efterföljande kodändring

Efter den strukturella kontrollen har frågegeneratorn ändrats så att genererade begreppsfrågor formuleras som en tydlig fråga: **”Vilket begrepp beskrivs?”** följt av beskrivningen. Förklaringen har också gjorts mer direkt. Dubblettnyckeln använder nu den färdiga frågetexten. Ändringen är incheckad i appens HTML, men den har ännu inte verifierats genom körning i en webbläsare.

## Lgr22-kontroll

Skolverkets aktuella Lgr22-sida anger att den gällande versionen gäller från 1 augusti 2025. Kursplanerna betonar både ämnesspecifikt centralt innehåll och förmågor, exempelvis problemlösning och resonemang i matematik samt reception och kommunikation i engelska. Appens generella etikett ”Inriktad mot Lgr22” är därför en rimlig ambitionsbeskrivning men kan inte tolkas som verifierad full täckning. Ingen fråga-för-fråga-mappning till kursplanernas centrala innehåll och progression har ännu genomförts.

Källa: Skolverkets Lgr22 och kursplaner: https://www.skolverket.se/undervisning/grundskolan/laroplan-lgr22-for-grundskolan-samt-for-forskoleklassen-och-fritidshemmet/curriculums/LGR22
