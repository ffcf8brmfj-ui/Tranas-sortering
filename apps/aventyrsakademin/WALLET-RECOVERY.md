# Spargrisen 2.55.1 – diagnoskvitton

## Incident
24 december 2026: Upptäckaren årskurs 5 rapporterades ha klarat tyska checkpoint 5, men spargrisen visade 0. Vid felsökning 25 december fanns inga verkliga diagnosresultat eller diagnosutbetalningar i backend. Edge-loggen för 24 december visade 37 wallet_snapshot-anrop men inga claim_diagnostic-anrop. Den specifika mobilens sparade historik är inte åtkomlig här; exakt orsak för den enheten är därför inte fastslagen.

## Åtgärd
- Sparade, kompletta godkända checkpointdiagnoser kan återhämtas först när den aktiva enhetens kopplingstid är verifierad av servern.
- Endast fem sammanhängande faktiska svar (unika katalogfrågor, exakt svar/alternativ, rätt profil/ämne/checkpoint/revision, minst 4 rätt) får bilda ett återhämtat kvitto. Varje svar måste ligga efter aktuell enhetskoppling. Ingen utbetalning från poäng eller skärmbild, ingen gissning och ingen belöning före koppling.
- Äldre råa käll-ID:n och entydiga gamla runtime-frågor stöds konservativt. Om en källfråga har ändrats eller är okänd, eller om historik saknas, lämnas den utan automatisk återhämtning.
- Kvitton sparas innan anrop, redan behandlade kvitton markeras lokalt, serverns befintliga idempotens och validering behålls. Vid nätförlust kvarstår väntande kvitto. Inga optimistiska saldon eller manuella krediter.
- Ingen ändring av frågebank, belöningsregler, lärandestjärnor, XP, profiler, vanlig progression, vuxna, liga eller Kunskapsmiljonären. History får endast ett nytt revisionsfält framåt.
- Servermigrationen 20261225101857 utökar enbart egna aktiva barnenhetens snapshot med paired_at. Behörigheter oförändrade; anon saknar åtkomst, förälder får inte barnenhetens fält. Ingen premiumfunktion aktiverad.

## Kontroller
- wallet-sync.cjs: 45 befintliga scenarier.
- wallet-recovery.cjs: 120 kontroller, samtliga 83 checkpoints, 12 ämnen, årskurs 3/5/6.
- regression.cjs: verklig språkdiagnos i simulerad DOM; kvitto återhämtas från färdig sparad historik när initial bindning inte var klar.
- supabase/tests/wallet-recovery-2551.sql: syntetiska profiler och enheter, 344 scenarier, 83 checkpoints med 3/5 avvisat, 4/5 ger fem stjärnor, retry ger noll, saldo samt avkopplad enhet, egen pairing-tid. Transaktionen rullas alltid tillbaka. Genomfört före och efter migrationen; efter migration: 344 godkända, pairing_time_tested=true. Inga verkliga resultat eller femstjärneposter skapades.
- mobile-browser.cjs: extra verkligt Chromium-flöde med syntetiskt SDK, fördröjd kopplingsverifiering, godkänd tysk diagnos, 5 bekräftade stjärnor och ingen ombokning efter reload. Fullständiga CI- och livekontroller krävs före publicering.

## Verifiering hos användaren
Öppna samma webapp på samma kopplade mobil, utan att nollställa eller koppla om. Version 2.55.1, tryck synka. Enbart verifierbara historiska svar från tiden efter just den enhetens koppling kan återhämtas. Kontrollera fem bokförda stjärnor och att omladdning inte ger dubbelbelöning. Om de inte dyker upp behövs ytterligare undersökning av verklig svarshistorik; gör inte om diagnosen eller radera data innan dess.

## 2.61.1 – omkoppling
En verifierad tidigare koppling på samma webbläsare bevaras lokalt med serverprofilens UUID och tid för senaste lyckade verifiering, utan tokens. Kvitton med fem faktiska svar och bevarade tidsstämplar kan skickas igen efter omkoppling till exakt samma verifierade serverprofil. Historisk återhämtning får bara täcka den tidigare verifierade tidsperioden; mellanrum eller annan profil kan inte ge belöning. Serverns befintliga kontroll av fem svar, unik checkpoint och idempotens gäller oförändrat. Äldre historik utan verifierbar kopplingstid lämnas för manuell felsökning. Separat engångskorrigering av ett bekräftat saknat resultat bokfördes i befintliga tabeller med särskild administrativ markör, utan att skapa fiktiva svar eller ändra RPC. Inga profilidentifierare i denna publika dokumentation.
