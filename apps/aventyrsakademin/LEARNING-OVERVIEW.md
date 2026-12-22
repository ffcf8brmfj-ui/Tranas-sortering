# Fördjupad föräldraöversikt – 2.43

**Lokala framsteg är fortsatt auktoritativa för lärandespelet.** Ingen
synkronisering skriver till barnets lokala progression. Lärandestjärnor,
spargrisstjärnor och ligastjärnor förblir separata.

- Lokal föräldraöversikt: barnens profiler, nivåer, passerade checkpoints,
  senaste diagnos per ämne, rätt/antal, områden med färska svar, repetition,
  nästa rekommenderade övning. Resultat markerade som underlag för
  övning, inte skolbetyg.
- Familjens konto: föräldern kan aktivt aktivera delning för den egna
  vanliga familjen. Berätta för barnen. Ingen sammanfattning skickas
  innan en verifierad, kopplad barnsession får serverns medgivande.
  Stäng av för att radera familjens sammanfattningar; frånkoppling raderar
  just den enhetens sammanfattning. Ingen delning för test eller vuxenläge.
- Ett begränsat numeriskt ögonblicksfoto per aktiv enhet, inte råa
  frågor, fritext, anteckningar, direkta svar, autentiseringstoken,
  personnamn eller rå svarshistorik. Skickas vid verifierad online-
  plånbokssynk (öppning, fokus, ungefär varje minut), separat felhantering.
  Uppdaterad tid kan vara upp till tio minuter gammal för oförändrade
  sammanfattningar. Ingen separat lokal lagringsnyckel.
- Föräldern ser senaste rapport per mobil och när den uppdaterades.
  Ingen summering över olika mobiler och ingen automatisk sammanslagning
  av historik; enhetens lokala data kan vara äldre, återställd eller
  ofullständig. Om ingen data finns visas detta uttryckligen.
- Kunskapsområden använder samma klassificering som kunskapskartan:
  upp till 8 färska svar per område. Jämförelse senaste/föregående 10
  tidsatta ordinarie svar visas endast om båda grupper finns. Frågorna
  kan ha olika svårighet; jämförelsen är inte en betygsmätning.
- Molnrapporten är en klientberäknad sammanfattning, inte ett serververifierat
  kunskapsprov. Diagnoscounts kommer från klarade nivå-checkpoints;
  spargrisen har fortsatt sin egen verifiering.
- Revisionsbunden wire-format v1: learning-catalog.js har ämnes- och
  ämnesområdesordning för årskurs 3, 5 och 6 från bank 2.36. Backend
  accepterar enbart avgränsade heltalsarrayer med giltiga dimensioner,
  revision, profilstorlekar. Vid ändring av bank måste wire-katalog och
  SQL-gränser ses över; använd en ny revision vid ändrad indexordning.
- Server: aa_private.aa_learning_settings och aa_learning_reports,
  RLS utan direkt klientåtkomst. Privata definer-funktioner med tom
  search_path, publika invoker-RPC:er och ägar-/sessions-/scope-kontroll.
  Delning av som standard. Server kontrollerar igen vid uppladdning.
  Återanvänder befintligt Supabase Free och GitHub Pages.

Migrationer: 20261222144803_aventyrsakademin_learning_overview och
20261222144909_aventyrsakademin_learning_opt_in_check. Cache v68,
frågebanksrevisioner oförändrade; inga nya betaltjänster eller ändringar
av befintliga spargris-/ligaregler. Fysisk inloggad mobiltest återstår.
