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

## 2.41 – Mästarligan

`?mode=adult&league=1` använder samma vuxenfrågebank, separat molnlagrad
spelare och privat liga. Soloprofilen från 2.40 och barnens lokala data bevaras.
En vuxen skapar liga, väljer namn/avatar och delar en 128-bitars inbjudningskod.
Varje deltagare får egen 128-bitars slumpmässig personlig spelkod, som fungerar
på nya enheter. Koderna hash-lagras på servern; den personliga koden motsvarar
ett lösenord och måste sparas privat. Separat anonym Supabase-session, inga
barn-/föräldra- eller testkonton återanvänds. Ligans skapare kan rotera inbjudan.

Total-, vecko- (Stockholms tid) och ämneslistor är serverberäknade. En nivå ger
antal rätt på de 6 övningsfrågorna och, vid checkpoint, 5 diagnosfrågor först när
nivån klarats. En bokföring per spelare/nivå; servern kontrollerar källfråge-ID,
svarsalternativ, nivåordning och 4/5 för diagnos. Lärandestjärnor får fortfarande
samlas via repetition, men dessa är inte ligastjärnor. Tidigare soloframsteg
importeras inte. Eftersom frågebankens facit är offentligt är detta ett
familjespel, inte en manipulationssäker tävling. Veckoutmaning återstår.

Ny privat schema `aa_league` och `aa_league` RPC, migration
`20261222135007_aventyrsakademin_master_league`. Inga direkta tabellrättigheter.
Synk sparar ett versionskontrollerat komplett spelögonblick och poängkvitton.
Vid nätfel sparas en väntande kopia lokalt per spelare, som synkas igen online.
Vid konflikt pausas spelet, och ett uttryckligt val att hämta molnversionen
arkiverar den osynkade kopian på enheten. Första anslutning/återöppning av
ligaläget kräver internet; sololäget fungerar offline. Koden måste sparas för
att kunna återansluta om alla sessioner förloras. Ingen sammanslagning av
konflikter, ingen återställning av ligapoäng i UI. Cache v66. Oförändrade
frågebanksrevisioner 2.36 och 2.40. Inga betaltjänster.

Verifiering: 100 simulerade ligakvitton och full vuxenregression, synktest för
kontoseparation, återupptagning, förlorat svar och versionskonflikt. SQL-test
utfört i rollback, separat autentiserad RPC verifierad. Testbranch 51075353597
och main 51075539466 godkända. Första Pages-körningen 51075539379 misslyckades
med att hitta uppladdad artefakt direkt efter uppladdning; ny publicering
utlöses utan ändring av app eller databas.

## 2.44 – Veckans utmaning
Se `WEEKLY-CHALLENGE.md`. Gemensamma tio frågor per vecka och separat
utmaningstopplista, serverrättade svar, paus/återupptagning. Vanlig
ligapoäng och progression ändras inte. Frågebanken är fortfarande 2.40.

## 2.47 – Vuxenbanken, första utökningsetappen

1 196 aktiva frågeposter (tidigare 1 100), fortfarande 100 nivåer och
24 diagnospunkter. Geografi, historia, fysik, kemi, biologi och samhällskunskap
har vardera 104 poster (tidigare 88): två nya, uttryckligen placerade
övningsvarianter per nivå. 96 nya variationsfrågor och nio ersättningsfrågor.
1 091 tidigare poster är byteinnehållsmässigt oförändrade i den nya banken.
Fler räkneexempel, scenarier och tillämpningar, inte bara rena definitioner.
Rätt svar för de nya frågorna balanseras per ämne.

Inget nivå-ID, ordning, antal övnings-/diagnosfrågor eller checkpointvillkor
ändras. En ny fråga har suffix -a47 (variant) eller -r47 (ersättning) och
`variantOf` pekar på den ursprungliga källfrågan. Vid nyskapad övningsuppsättning
väljs den minst nyligen övade av tillgängliga frågor för samma plats, med
prioritet för den nya frågan vid lika historik. Äldre ämnesrepetition kan
fortfarande ersätta två övningsplatser; samma bas-ID används aldrig två
gånger i en ny uppsättning. Pågående questionSet och diagnoser ändras inte.
Repetition behåller befintliga poster och signaturer; ersatta gamla frågor
erbjuds inte på nytt, men sparad historik nollställs inte.

Generatorn kör den ursprungliga, byteidentiska 2.40-genereringen och lägger
därefter på filen `tools/adult-review-247.txt`. Git-blob-SHA för originalet
kontrolleras innan överlägget. Frågor, facit, förklaringar och distraktorer
för 2.47 finns där; genererad JSON ska vara reproducerbar.

Liga: serverkatalogen behåller alla 1 100 äldre ID:n, facit och svarsalternativ
för tidigare snapshots och osynkade kvitton. Nya rader har explicit bas-ID
och typ. Kvitton kontrolleras mot respektive frågas eget facit och bas-ID
för den tillåtna platsen i sparad nivåregel. Samma bas-ID kan inte ge dubbel
poäng i ett kvitto. Gamla kvitton, poäng, molnversioner, märken och progress
påverkas inte. 100 nivåer och 24 checkpoints gör att gamla ämnesmärken
behåller sin innebörd. Ingen ny lagringsnyckel eller betaltjänst.

Veckoutmaning: separat serverpool innehåller både ursprungliga och nya rader
(1 205 totalt); den aktiva framtida poolen har 1 196. Pågående och redan
skapade veckor och deras resultat förblir frysta. Se WEEKLY-CHALLENGE.md.

Migration: `20261222192336_aventyrsakademin_adult_review_247.sql`.
SQL-test: `supabase/tests/adult-review.sql`, gamla master-league,
weekly-challenge och achievements. Samtliga fyra körda tillsammans i rollback
före och även var för sig efter migrationen. Cache v72.

Det här är en avgränsad, kompatibel första etapp – inte en fullständig
professionell granskning av alla 1 100 gamla frågor eller det slutliga
målet 2 200. Nästa etapp bör bredda och granska återstående innehåll ämnesvis
(inklusive systematisk semantisk dubblettkontroll och distraktorer).


## 2.47.1 – Ligainloggning

Auth-hooken tillät tidigare bara anonyma barnregistreringar med reserverad engångskod. Nu har Mästarligan en uttrycklig separat registreringsväg. Skapa liga använder markören `aa_league_signup`; gå med och återanslut kontrollerar även SHA-256-digest av inbjudnings- respektive personlig spelkod. Råa koder sparas inte i Auth-metadata. Markören ger ingen rättighet till spargris eller ligamedlemmar; serverns befintliga RPC-kontroller av session, medlemskap och faktisk kod gäller fortfarande. Barnens kopplingsregler och föräldrars inloggning är oförändrade. Nya klient- och SQL-regressioner testar skapande, anslutning och återanslutning samt avvisade anonyma registreringar. Inga lagringsnycklar eller frågebanksrevisioner ändras.


## 2.47.2 – Distraktorgranskning

244 äldre frågor reviderade: historia 68, geografi 60, allmänbildning 51, fysik 25, biologi 16, kemi 14, samhällskunskap 10. Matematik, logik och engelska genomgicks översiktligt men får inga ändringar i denna etapp. Ett exempel var frågan om Stockholms stadshus: nu enbart fyra arkitekter. Distraktorer får samma kategori där möjligt och har valts manuellt; sex frågestammar förtydligades för entydighet. Balans av rätt svar i varje ändrat ämne kontrolleras. Detta är inte en fullständig ämnesexpertgranskning eller garanti för varje återstående distraktor. Faktakontroll för Östberg: [Stockholms stad](https://stadshuset.stockholm/utforska-stadshuset/ragnar-ostberg/).

Generatorn låser den tidigare 2.47-katalogens Git-SHA innan överlägget `tools/adult-distractors-2472.txt`, som innehåller alla 244 explicita ändringar. Nya ID:n `-r472`, ursprungligt bas-ID och facit bevaras. Samma 1 196 aktiva frågor och 100 nivåer, 1 449 serverrader inklusive äldre versioner. Gamla kvitton och snapshots är oförändrade. Nya uppsättningar och framtida veckor använder aktiva versioner. En redan skapad omgång behåller gamla alternativen för rättvis spelning. Ingen förändring av medlemskap, progression, Auth, nivåregler eller andra lagringsnycklar. Cache v74. SQL-migration `20261223064439_aventyrsakademin_adult_distractors_2472.sql`, SQL-test `supabase/tests/adult-distractors.sql`.

Före publiceringen förtydligades ytterligare tre av de nya frågeformuleringarna i den separata veckopoolen genom `20261223064741_aventyrsakademin_adult_distractor_clarification_2472.sql`. Kontrollerat att ingen av dessa nya frågor ingår i någon fryst omgång; inga tidigare publicerade frågerader ändrades.
