# Veckans gemensamma utmaning – 2.44

Endast i den privata Mästarligan (`?mode=adult&league=1`). En omgång
per spelare och vecka, tio frågor, exakt en från varje vuxenämne. Alla
spelare får samma frågor och ordning, oavsett nivå. Inga tidsbonusar;
en rätt fråga ger en utmaningspoäng. Vid lika poäng delas placeringen.
Topplistan visar slutpoäng först när alla tio svar är bokförda. En
separat lista visar föregående veckas slutförda resultat.

- Serverns kalender använder måndag 00:00 i Europe/Stockholm
  (även vid sommartid och årsskifte). Ingen cron eller ny betaltjänst.
- Ny omgång skapas vid första start per vecka. Stabil rotation i varje
  ämnes frågepool; inga upprepningar inom ämnet innan dess pool gått
  ett varv. Alla 1 100 källposter från 2.40 är frysta i den separata
  veckopoolen, så framtida ändringar av vuxenbanken påverkar inte
  påbörjade veckor. De är inte fullständigt professionellt faktagranskade.
- Nya privata RLS-tabeller `weekly_pool`, `weekly_rounds`,
  `weekly_attempts`, utan direkta klientprivilegier. Frågor/facit
  från den befintliga 2.40-banken kontrollerades mot serverkatalogen.
  RPC `aa_weekly_challenge` (public invoker, privat definer, tom
  search_path); faktisk anonym session, aktiva sessioner, medlemskap
  och rätt spelar-ID krävs; barn och föräldrakonton nekas.
- Start och svar serialiseras per spelare med transaktionslås,
  unik rad per spelare och vecka. Servern avgör rätt svar,
  kontrollerar fråga, ordning, veckodatum och svarsalternativ.
  Dubbla eller redan bokförda svar kan inte ändra poängen.
  Frågor skickas en i taget. Inget rått svar sparas, bara rätt/fel.
- Paus och återupptagning på samma eller annan kopplad enhet.
  Internet krävs för varje svar. Vid nätfel måste klienten
  läsa serverstatus innan nytt svar skickas. Vid veckoskifte förfaller
  gamla pågående försök; gamla svar ger inte poäng i den nya veckan.
- Inga ändringar av vanlig ligapoäng, XP, lärandestjärnor,
  nivåprogression, solospel eller barnens spargris. Inga nya lokala
  lagringsnycklar. Frågebanker 2.36/2.40 oförändrade.
  Den publika frågebanken innehåller facit; privat familjespel,
  inte en manipuleringstålig tävling.
- Migration `20261222151107_aventyrsakademin_weekly_challenge`.
  Cache v69. Tester: `tests/weekly-challenge.cjs`,
  `supabase/tests/weekly-challenge.sql` (syntetiska konton, rollback).
  Skarp spelning på familjens fysiska enheter återstår.

## 2.47 – Reviderad pool från måndag 28 december 2026

Originalpoolen från 2.40 bevaras oförändrad. 105 nya källposter läggs till;
nio ersatta originalposter utesluts från ny rotation. Efter brytdatum
används 1 196 aktiva poster. Rotationens första föregående veckas frågor
(21 december) sorteras sist i respektive ämne för att undvika omedelbar
upprepning. Den gamla rotationen används före brytdatumet. En redan skapad
veckoomgång har alltid företräde (dess fråga-ID:n och facit bevaras).
Första 52 veckorna kontrollerade i SQL: 520 distinkta frågor.
Ingen ändring av befintliga veckoförsök, resultat eller regelverk.


## 2.47.2 – Svarsalternativ

244 explicita ersättningar läggs till utan att äldre frågor ändras (1 449 rader, 1 196 aktiva). Den befintliga rotationsregeln utesluter de ersatta original-ID:na från rotationen från 28 december. Den faktiska omgången som redan skapats för veckan 21 december är helt oförändrad. Ingen ändring av befintliga försök eller poäng.
