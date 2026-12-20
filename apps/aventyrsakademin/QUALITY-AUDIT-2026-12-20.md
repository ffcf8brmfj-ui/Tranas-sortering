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
