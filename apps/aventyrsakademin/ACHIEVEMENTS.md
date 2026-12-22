# Prestationsmärken och personliga rekord – 2.45

Öppna **Mina märken och rekord** i barnens valda äventyrarprofil, Mästaren 20+ (solo) eller i Mästarligans konto. Varje märke visas en gång med konkret delmål. Inga extra lärandestjärnor, XP, spargrisstjärnor, ligastjärnor eller veckopoäng.

## Barn och vuxensolo

- Godkända diagnoser och ämnesframsteg härleds från tillgängliga nivåers befintliga progression, inklusive tidigare korrekt sparade framsteg. Låsta ämnen och andra årskurser räknas inte.
- Fullträffen: 5/5 på en godkänd diagnos. Perfektionisten: 3 olika sådana checkpoints. Rekordbrytaren: ett faktiskt bättre dokumenterat försök på samma checkpoint. Bästa diagnos visas med nämnaren fem.
- Resultat lagras per checkpoint i valda profilens nya egenskap `achievements` (version 1), under befintlig lagringsnyckel. Tidigare explicit `lastDiagnostic` bevaras när ny diagnos registreras. Äldre fullpoäng som inte längre kan styrkas återskapas inte. Ingen retroaktiv påhittad rekordförbättring eller datering.
- Minnesmästaren efter 3 olika Stockholmskalenderdagar med slutförd repetitionsomgång (minst ett faktiskt svar), Kunskapsodlaren efter 7. Inte i följd; ingen bestraffning för uppehåll. Räknas från 2.45, högst 7 unika datum sparas; därefter visas 7+. Baserat på enhetens klocka, inte verifierad tävling.
- Lokal profilnollställning tar även bort dess märken. Övriga profiler, spargris, historik och ögonblicksbilder påverkas inte av vanlig märkesregistrering.

## Mästarligan

En skrivskyddad RPC `aa_achievements(p_member uuid)` härleder alla prestationer direkt från befintlig serverbokföring (`aa_league.points`, `levels`, `weekly_attempts`). Inga nya tabeller, inga muterande anrop eller extra lokala lagringsnycklar. Aktiv anonym vuxensession och rätt medlems-ID krävs; barn/andra spelare nekas. Servern skickar endast sammanfattningsvärden för den anropande medlemmen.

- Varje verifierad checkpoint ger en godkänd diagnos. Fullträffen och Perfektionisten kräver 11/11 på hela checkpointen (sex övningar och fem diagnosfrågor), eftersom tidigare bokföring inte sparar diagnosens delpoäng separat.
- Veckomästaren: 10/10 i en slutförd utmaning. Bästa veckoutmaning över alla slutförda veckor. Rekordbrytaren: någon senare slutpoäng överträffar tidigare bästa slutpoäng. Första omgången är inte en rekordförbättring; likapoäng räcker inte.
- Klientens lokala historik och osynkade ligautkast räknas aldrig som verifierade märken. Repetition verifieras inte av servern och ger därför inte ligamärken. Värden hämtas vid anslutning, verifierade poängförändringar, slutförd veckoutmaning och manuell synk. Nätfel visar senast bekräftade värden med status; kontobyte rensar vyn.
- Familjespel med offentliga facit; inte manipulationssäker tävling. Inga nya kostnader.

Oförändrade frågebanksrevisioner 2.36 och 2.40; service worker v70.
Migration `20261222182722_aventyrsakademin_achievements.sql`. Test `supabase/tests/achievements.sql` körs med syntetiska data i rollback. Klienttest `tests/achievements.cjs` samt vuxen- och barnregression.
