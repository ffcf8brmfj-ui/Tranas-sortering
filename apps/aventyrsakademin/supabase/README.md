# Spargrisen – status 2026-12-22

Public app stays on 2.36. Development branch: `aventyrsakademin-2.37-spargris`.

Supabase project Aventyrsakademin, EU North, project ref `llxsqbvbrocjexrdxhqk`. Cost quoted by Supabase for creating project: 0 USD/month. No paid project branch or paid feature activated.

## Applied and verified

- Migration `20261222061809_aventyrsakademin_wallet_foundation`: 7 RLS-enabled, non-exposed tables in `aa_private`; no direct authenticated/anon table access.
- 10 public SECURITY INVOKER wrappers, private SECURITY DEFINER implementations with pinned search_path and session/ownership checks.
- Parent creates family with existing local profile keys 9, 11, 12, pairs and revokes child device sessions, manages rewards, opens balance once, credits manually.
- Child can reserve server-priced rewards from own wallet; parent approves/rejects; available/reserved/spent/earned separated. Per-profile locks and unique keys prevent double credit/reservation/decision.
- `tests/wallet-foundation.sql` executed successfully against actual database: 23 scenarios. All synthetic users and data rolled back.
- Supabase issues: security, performance and health checks complete, no warning-level issues. Seven INFO notices for intentionally no permissive RLS policy (deny direct table access). No public SECURITY DEFINER functions.
- Database verified empty of actual users, families, profiles and transactions after test.

## Remaining before release

1. Configure and verify real parent login and child device pairing; anonymous Auth must be reviewed before enabling, including rate-limiting and abuse prevention. Never put a secret/service role key in the public app.
2. Confirm reward credit rule and legacy-star import with parent. Implement verifiable, idempotent checkpoint claims (grade/profile/subject/checkpoint validation, server-controlled award amount). Public client-side question bank cannot by itself prove that a child actually answered without help; no promise of tamper-proof offline evidence.
3. Build mobile wallet and parent view, clear online/offline state, session handling, automatic sync. Maintain `aventyrsakademin-block-v1` unchanged; reward balance independent of local learning stars and XP.
4. Database/API/CI regressions, separate browser tests with parent and paired child, actual physical mobile tests if possible. Publish only after passing. Do not copy learning data or personal names into this DB without defined consent and purpose.

The previous `wallet-foundation.draft.sql` is superseded; use recorded migration only.

## Etapp 2–3 (2026-12-22)

- Föräldrakonto och en faktisk barnmobil (åk 5) kopplade och verifierade. Åk 3 och 6 kan kopplas senare. Den separata kontosidan använder samma auth-lagringsnyckel som spargrisen.
- Version 2.37 integrerar separat saldo och diagnoskvitton i lärandeappen. Frågebanken är oförändrad (katalogrevision och bank-URL 2.36); service worker-cache v62. Lärandets lagringsnyckel bevaras.
- Fem spargrisstjärnor per godkänd diagnos, en gång per checkpoint, start 0. Endast en kopplad barnsession får skicka kvitton för sin profil; föräldrars session visar saldon men kan inte göra anspråk på stjärnor. Gamla slutförda diagnoser importeras inte. Äldre påbörjad diagnos utan komplett kvitto behåller sitt läranderesultat men kan inte belönas.
- Lokala offlinekvitton knyts till verifierad profil och auth-uid, synkas vid återkomst online och vid öppning/fokus; servern kontrollerar källfråge-ID och svar. Dubbla anspråk är idempotenta. Avvisade kvitton visas tydligt. Inga auth-hemligheter kopieras till kvittolagret.
- Tester: 718 simulerade nivåer, 7898 frågeurval, 64 scenarier, 38 synkkontroller och 22 kontoinloggningstester lokalt. Regressionen matchar de fem diagnosfrågorna mot serverns 83 checkpoint-regler. Fysisk test av en faktisk diagnos i 2.37 återstår.
- Belöningsbutik och förälderns godkännandegränssnitt är nästa etapp. Inga belöningsköp från appen i denna version. Frågebankens facit är offentligt; inget påstående om manipulationssäker bevisning av faktisk kunskap.


## Version 2.38 – isolerad testmiljö
- Migration `20261222104124_aventyrsakademin_isolated_test_lab` införd. Varje förälder kan skapa exakt en separat testfamilj; vanlig familj och testfamilj har olika primärnycklar, profiler, konton, saldon, belöningar och begäranden. Befintliga API:er väljer alltid vanlig familj; nya `aa_test_*`-API:er väljer enbart testfamiljen och nekar fel roll/scope. Interna scope-funktioner har inte EXECUTE för klientroller.
- `spargris-test.html` kan öppnas från föräldrakontot. Samma befintliga föräldrasession används, medan ett automatiskt kopplat anonymt testbarn använder en separat auth-nyckel `aventyrsakademin-test-auth-v1`. Testprofilen är tekniskt åk 6; 20+-frågebanken byggs senare. Ingen ny elevprofil i vanliga lärandets lagring.
- Simulera 3/5 och 5/5 med riktiga katalogfrågor, upprepa för idempotenskontroll, skapa testbelöning för 3 stjärnor, reservera, godkänn/avslå, nollställ enbart testfamiljens saldon och belöningar. Reset bevarar testkopplingen. Testfamilj skapas först när föräldern startar testkontot.
- 30 verkliga SQL-scenarier godkända i rollback före och efter migrationen. 26 lokala kontroller av testkontots klient, inklusive server-scope, ingen mutation i vanlig plånbok och separata sessioner. Verkliga data oförändrade efter migrationen: 1 familj, 3 profiler, 1 barnmobil, 0 stjärntransaktioner. Inga nya betaltjänster. Supabase rapporterar rekommendation om skydd mot läckta lösenord (inte aktiverat).
- Service worker v63; frågebankens revision ligger kvar på 2.36. Test- och kontosidorna får inte falla tillbaka till lärandeappen offline. Verkligt testkonto startas genom inloggad föräldersession; skarp fysisk mobilkontroll återstår.

Publiceringsnotering: regressionen godkändes på testbranch och main. Första Pages-körningen och omkörningen stoppades av artefaktmetadata (ingen respektive två `github-pages`-artefakter). Denna dokumentationsändring triggar en helt ny publiceringskörning utan ändring av appkod eller databas.

## Version 2.39 – belöningsbutiken

- Barn och föräldrar använder befintlig kontosida, med direktlänk från spargrisen. Barnets saldo, aktiva belöningar och alla egna begäranden visas. Föräldern skapar, ändrar och aktiverar/avaktiverar, beslutar om begäranden och kan läsa stjärntransaktioner 50 per sida.
- Migration `20261222114936_aventyrsakademin_reward_shop` återanvänder transaktionslås och befintlig bokföring. `aa_shop_request` kontrollerar att visat pris och namn fortfarande gäller, `aa_parent_history` är föräldraspecifik. Ordinarie/test-RPC för begäran har uttrycklig scope-kontroll. Ingen ny tabell eller offentligt direktåtkomst.
- Barnets väntande belöningskvitto i `aventyrsakademin-reward-pending-v1:` är bundet till auth-UID och profil, skickas med samma UUID igen vid ett osäkert nätverkssvar. Nya köp blockeras tills tidigare begäran bekräftats. Inga köp köas automatiskt offline. Förälderns skapande använder befintligt API; vid osäkert svar måste listan kontrolleras innan nytt skapande.
- 21 riktiga SQL-scenarier och 30 isolerade testmiljöscenarier godkända i rollback. Verkliga data oförändrade: 1 familj, 3 profiler, 1 kopplad mobil, 0 verkliga transaktioner/begäranden. 23 nya klientkontroller och simulerade DOM-flöden för båda roller godkända lokalt. Lokal Chromium saknade själva binären; fysisk iPhone och inloggad skarp UI-kontroll återstår.
- Cache v64, fråga/revision 2.36 oförändrad. Säkerhetsrådgivaren har inga nya varningar; befintlig rekommendation om skydd mot läckta lösenord kvarstår. Ingen betaltjänst aktiverad.

## Version 2.41 – Mästarligan

Separat privat `aa_league`-schema (6 RLS-aktiverade tabeller), autentiserad
RPC med intern kontroll av separat anonym session, medlemskap och åtkomstkod.
100 nivåregler och 1100 frågor från vuxenbanken 2.40. Poäng bokförs atomärt
med versionskontrollerad progress och unik nyckel per spelare/nivå. Inga
ändringar av spargrisens data, funktioner, sessioner eller frågebank. Se
`../ADULT.md` och `tests/master-league.sql` för regler och verifiering.

## Version 2.43 – Fördjupad föräldraöversikt
Se `../LEARNING-OVERVIEW.md`. Två nya privata RLS-tabeller, opt-in per
vanlig familj, endast minimerade per-enhetssammanfattningar. Föräldern
aktiverar delning på familjens kontosida; avstängning raderar molnrapporter
utan att röra lokala framsteg. Inga nya betaltjänster.

## Version 2.44 – Veckans utmaning
Se `../WEEKLY-CHALLENGE.md`. Tre separata RLS-tabeller i aa_league;
serverstyrd Stockholmsvecka, fryst 2.40-pool med 1100 källfrågor,
poäng från ett försök per medlem och vecka. Befintliga ligapoäng och
spargris påverkas inte. Inga nya betaltjänster.


## Version 2.45 – Prestationsmärken och rekord
Se `../ACHIEVEMENTS.md`. Skrivskyddad RPC `aa_achievements` härleder spelarens verifierade prestationer från befintliga ligakvitton och slutförda veckoutmaningar. Ingen ny tabell eller poängbokföring. Migration `20261222182722_aventyrsakademin_achievements`. Inga nya betaltjänster.


## Språkverkstaden 2.46

Migration `20261222184905_aventyrsakademin_language_review_246.sql` adds language-only revision 2.46 (473 questions, six checkpoints, 473 scoped rules) without modifying the old 2.36 catalog. Old receipts remain replayable; the existing unique checkpoint constraint prevents duplicate credit across revisions. Rollback test `tests/language-review.sql`: 14 scenarios. See `../LANGUAGE-REVIEW.md`.

## 2.47 – första vuxenbanksutökningen

Migration `20261222192336_aventyrsakademin_adult_review_247.sql` lägger
till två katalogfält och 105 nya rader i vardera questions och weekly_pool.
Nivåtabellen och verkliga användardata ändras inte. Samtliga 1 100 tidigare
frågor, facit och alternativ är kvar. Kvitton accepterar exakt fråge-ID eller
explicit variant av rätt bas-ID; gamla ID:n förblir giltiga. Från 28 december
väljs nya veckor ur den utökade aktiva poolen, medan lagrade veckor aldrig
omräknas. RLS och RPC-privilegier är oförändrade. Regression i rollback:
adult-review, master-league, weekly-challenge och achievements.


### 2.47.2 – Adult distractor review

Migration `20261223064439_aventyrsakademin_adult_distractors_2472.sql` appends 244 replacement rows to both private question catalogs. Existing rows, levels, rules, permissions, weekly rounds and player records are preserved. Run `tests/adult-distractors.sql` and the archival adult-review, master-league and weekly-challenge SQL tests in rollback. 1 449 catalog rows / 1 196 active.

Pre-publication clarification migration `20261223064741_aventyrsakademin_adult_distractor_clarification_2472.sql` updates only three new (not yet published) r472 weekly prompts, after checking no frozen round contains them.
