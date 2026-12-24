# Kunskapsmiljonären 2.52

Originalspel i separat `millionaire.html`. Blandade ämnen eller ett enskilt
ämne. Fyra profiler (åk 3/5/6 och vuxen), samt separat Mästarliga med
befintlig inloggning. 15 frågor, svårighetssteg 1–3 / 4–5 / 6–9 / 10–12 /
13–15. Vuxna kan välja 60 sekunder per fråga. Barn har ingen tidspress och
får en extra chans vid ett felsvar, utan att facit visas före omförsöket.
Förklaringar direkt för barn efter avgjord fråga; vuxna får genomgång vid slut.
Poäng är fiktiva spelpoäng, inga insatser eller pengar.

Stege: 100, 250, 600, 1 200, 2 500, 5 000, 9 000, 15 000, 25 000,
45 000, 80 000, 140 000, 250 000, 500 000, 1 000 000. Fråga 5 och 10
är säkerhetssteg, vid fel eller tidsgräns. Frivilligt avslut säkrar senaste
klarade nivå. Halvera (behåll rätt alternativ och ett felaktigt), ledtråd
(ämnesstrategi/konkret ledtråd), byt fråga (samma svårighetssteg, endast innan
andra ledtrådar eller fel på frågan). En användning per livlina och omgång.
Vid lika poäng: färre livlinor; därefter delad placering. Ingen tidsbonus.

Mathias beslut 24 dec: separata miljonärstjärnor, även blandläget räknas
som eget område, halvera/kunskapsledtråd/byt fråga. 1 + 2 + 3 stjärnor
vid första klarade fråga 5, 10 och 15 per område/profil. Inga ändringar av
spargris, XP, lärandestjärnor, ligapoäng, tidigare frågor eller veckouppdrag.
Separat lagringsnyckel `aventyrsakademin-millionaire-v1:<profil>` eller
`aventyrsakademin-millionaire-v1:league:<medlems-id>`. Pågående omgång med
frågesnapshots, resultat och historik sparas lokalt. Lokala rekord är per
enhet; barnen använder olika svårighetspooler. Ligans resultat skickas
uttryckligen efter en avslutad omgång. Omladdning/paus fortsätter klockan för
frivillig vuxentidspress. Ingen tidspress som skiljeregel.

## Frågor
Separat reproducerbar katalog `millionaire-catalog-v1.json` innehåller
referenser till byteverifierade revisioner 2.51 (vuxen) och 2.46 (barn).
1 433 / 1 424 / 1 273 barnposter och 1 468 vuxenposter, totalt 5 598
profilposter (många av dem är redan publicerade lärandefrågor; detta är
inte 5 598 nya frågor). Exakt 80 nyskrivna vuxenfrågor, fyra per ämne vid
vardera av de två sista svårighetsstegen, underlag
`tools/millionaire-hard-252.txt`. Svårighet inom barnämnen är relativt
kalibrerad med befintliga svårighetsvärden och blockordning; vuxnas
första nio positioner bygger på källbankens svårighet, de sista sex har
nyförfattat innehåll. Slutstegen i ämnesläge har ännu begränsad variation.
Professionell pedagogisk/faktagranskning och praktisk svårighetskalibrering
återstår. Nya frågor har egna ID:n, de befintliga källfrågorna ändras inte.
Urval prioriterar osedda frågor, sedan tidigare fel över ett dygn gamla,
sedan äldre visade frågor; undviker normaliserat liknande text när möjligt.
Alternativ slumpas med Fisher–Yates och sparas i snapshot.
Spara nya frågor i underlaget, bygg med `python tools/build-millionaire.py`.

## Privat ligatopplista
Befintligt Supabase-projekt. Endast två nya privata tabeller
`aa_league.millionaire_catalog` och `aa_league.millionaire_best` samt
`aa_league.millionaire_action` och en publik invoker-RPC `aa_millionaire`.
Ingen direkt tabellåtkomst, RLS är aktiverat och inga policyer tillåter
direkt klientåtkomst. Servern härleder medlemskap från auth.uid() och
befintliga device/member-relationer. Resultat verifieras utifrån
15 distinkta fråge-ID:n, svårighetssteg, område, svarsalternativ och facit.
Server beräknar slutpoäng och bästa resultat; sämre resultat skriver aldrig
över rekord. Milstolpar härleds från högsta antal korrekta svar.
Klientens facit är publika och användning av livlinor rapporteras av
klienten: detta är en familjetävling, inte fuskresistent tävlingsinfrastruktur.
Inga ekonomiska värden eller koppling till övrig ligapoäng. Molnlagring
av bästa resultat och intjänade milstolpar, inte pågående omgångar.
Migration `20261224163041_aventyrsakademin_millionaire_252.sql`, skapad via
befintliga projektets migrationsverktyg. Byggunderlag
`tools/millionaire-schema-252.sql` och `tools/build-millionaire-sql.py`.
SQL-test i rollback före och efter migration, 7 avvisade felaktiga försök,
separata syntetiska ligor, inga riktiga användardata.

## Test
`node tests/millionaire.cjs` – 920 kombinationer av profiler, ämnesval,
frågeordning, snapshot, livlinor, extrachans, tidsgräns, stjärnor,
poängsäkring, delad placering, lokal isolering. 
`node tests/millionaire-browser.cjs` – Chromium, olika mobilbredder,
livlinor, reload, paus, offline. Körs i GitHub Actions. Lokala tester av
ordinarie vuxen- och barnregression godkända. Fysisk iPhone/Android/Safari
och professionell innehållsgranskning återstår.

## 2.53 – Breddad vuxenbank
120 nyskrivna vuxenfrågor, exakt fyra per ämne på vart och ett av steg
3, 4 och 5 (fråga 6–15). 200 nyförfattade frågor totalt och 1 588
tillgängliga vuxenposter. Barnens 4 130 profilposter är oförändrade.
Åtta nyförfattade alternativ per ämne på respektive steg 4 och 5,
jämfört med fyra tidigare. Nya osedda 2.53-frågor prioriteras vid
lika historik. Förväntad vilja: mer tillämpning, nära distraktorer
och mindre återanvändning. Svårighet behöver fortsätta kalibreras
i verkligt spel; professionell granskning återstår.

Frågeunderlag: tools/millionaire-hard-253.txt. Generatorn verifierar
exakt Git-blob 2.52 före tillägget. Alla gamla ID:n, tier-värden,
facit, frågor och snapshots bevaras. Automatisk exakt textdubblettkontroll
mot vuxenbanken och 2.52 samt separat likhetskontroll (det närmaste
oxidationstalsparet ersattes med ett neutralisationsproblem).
35 kvantitativa/logiska facit kontrolleras av tools/audit-millionaire-253.py.
Punktvis källkontroll:
- Jacob Lawrence, The Migration Series: https://www.moma.org/calendar/exhibitions/444
- Subsidiaritetsprincipen: https://eur-lex.europa.eu/eli/treaty/teu_2016/art_5/oj/eng

Additiv migration 20261224171341_aventyrsakademin_millionaire_253.sql
lägger endast till 120 poster i aa_league.millionaire_catalog.
SQL-test i rollback verifierar att både 2.52- och 2.53-kvitton fungerar,
att engångsstjärnor inte dubbelregistreras, att privata tabeller fortsatt
är spärrade och att ordinarie kataloger och veckopool är oförändrade.
Det äldre SQL-testets katalogantal gäller endast 2.52.
Cache v80, ordinarie frågebanksrevisioner och progression oförändrade.

## 2.55 – Fördjupning
70 nya spelunika frågor: 40 vuxna (två per ämne på vardera steg 4 och 5)
och 10 per barnprofil (3, 5, 6). Vuxenpool 1 628; barnpooler 1 443,
1 434, 1 283; 5 788 profilposter totalt, 270 särskilt författade frågor.
Det långsiktiga målet om 1 900 nya är inte uppnått. Separata barnfrågor
är endast för miljonärspelet, inte nya lärandefrågor eller diagnoser.
Tidigare 5 718 katalogposter och 200 originalfrågor är byteverifierade
innan tillägget. Nya frågor sparas i tools/millionaire-hard-255.txt
och tools/millionaire-child-255.txt. Facit, exakt dubblettkontroll,
tokenlikhet mot befintliga ämnesfrågor (granskade träffar) och
22 oberoende räkne-/logikkontroller. Svårighet är en redaktionell
uppskattning; verkligt spelutfall och professionell granskning återstår.
Oförändrade lagringsnycklar, poängregler, snapshots och lärandebanker.
Cache v82. Serverns additiva seed tas fram oberoende via
tools/build-millionaire-255-sql.py, endast vuxenfrågor.

Migration 20261224192950_aventyrsakademin_millionaire_255.sql: tillagd i befintligt projekt. SQL-rollbackprov före/efter godkänt (2.52, 2.53, 2.55), 1 628 vuxenposter och oförändrad veckopool 1 778. RLS aktiv och ingen läsåtkomst för anon/authenticated till privat katalog. Testbranchens kodregression och Chromium godkända i Actions 51652996573; WebKit hoppades över.
