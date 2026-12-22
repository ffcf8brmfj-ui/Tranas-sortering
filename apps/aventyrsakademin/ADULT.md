# Mästaren 20+ – version 2.40

Öppnas från barnens profilval eller direkt med `?mode=adult`. Samma spelmotor,
separat fråga- och progressdata. Vuxenläget använder enbart `aventyrsakademin-adult-v1`,
anropar aldrig spargrisens initiering och har ingen kontakt med Supabase. Det är en
lokal spelprofil, inte ett nytt molnkonto. Testaren 20+ förblir separat och oförändrad.

Frågebank revision 2.40: 1 100 nyskrivna, normaliserat textunika frågeposter,
100 nivåer och tio ämnen. Matte och logik 14 nivåer vardera, engelska och
allmänbildning 12 vardera; geografi, historia, fysik, kemi, biologi och
samhällskunskap 8 vardera. Sex övningar per nivå, fem diagnosfrågor vid
var femte och sista nivån. Minst 4/5. Diagnoser väljer distinkta frågor
från de föregående fem nivåerna (eller kortare avslutande etapp).
Övningsurvalet kan repetera svaga tidigare områden, men väljer aldrig ett
olåst framtida område. Vissa poster är reserv- och repetitionsfrågor,
så en spelgenomgång innebär inte att alla 1 100 visas.

Banken är originalmaterial, inte professionellt eller fullständigt faktagranskat.
Matematik och logik inkluderar proceduralt varierade räkne- och logikproblem,
övriga discipliner innehåller författade faktaprompter, förklaringar och
ämnesrelaterade svarsalternativ. Vissa tidiga faktadistraktorer är enklare än
andra; fördjupad innehållsgranskning och fler tillämpningsfrågor är nästa steg.

Återskapa bank: `python apps/aventyrsakademin/tools/build-adult-bank.py`.
Kör `node apps/aventyrsakademin/tests/adult.cjs`. Hela vuxenspelet simuleras,
inklusive 100 nivåer, 24 godkända och en underkänd diagnos, 731 inlämnade
svar, sparning, återupptagning samt isolerad nollställning. Testen nekar varje
försök att läsa eller skriva andra lagringsnycklar i vuxenläget.
Barnens frågebank ligger kvar på revision 2.36. Service worker-cache v65.
Ingen ny kostnad/databasändring.
