# Mobilanpassning – appversion 2.48

Responsskiktet `mobile.css?rev=2.48` laddas sist på huvudsidan, föräldrasidan
och den isolerade testmiljön. Det finns med i service worker-cache v75. Samma
adresser och lagringsnycklar gäller. Frågebanksrevisioner, databasen och alla
regler för progression, spargris, liga och repetition är oförändrade.

- Säkra skärmområden, stående och liggande vy, tillåtelse att zooma.
- Svar i övning, diagnos, repetition och veckoutmaning får minst 56 px höjd;
  andra knappar/sammanfattningar minst 44 px. Formulär använder minst 16 px.
- Långa ord, koder, namn och poäng får brytas. Flexrader får radbrytas.
- Kartstatistik i två kolumner på telefon, mindre panelmarginaler, staplade
  spargrisåtgärder vid särskilt liten bredd och anpassade topplistor.
- Fokusramar, större läsbar text i de trängsta kartdelarna.
- Räknekladd och språkverkstad finns kvar. Inga fasta knappar över tangentbordet.
- När övning/diagnos/repetition byter fråga på liten skärm följs den nya
  frågan vid behov bara om spelaren fortfarande tittar på frågepanelen.
  Automatisk väntetid och serverkvitton är oförändrade.

Test: `node tests/mobile.cjs` plus ordinarie regressioner. Testet kontrollerar
CSS-länk, cache, pinchzoom, safe area samt sju scenarier för frågerullning.
Webbläsartester på verklig iPhone/Safari, Android och talsyntes behöver
fortfarande utföras på fysisk enhet. Automatiska kodtester garanterar inte
pixelperfekt visning eller fullständig WCAG-efterlevnad.

`tests/mobile-browser.cjs` kör ett separat webbläsartest med Playwright,
avsiktligt med syntetiska konton och blockerad extern trafik. Testar
sju bredder (320, 375, 390, 430, 667, 768, 1280 px), barnmatte,
tyska, vuxensolo, ligainloggning, långa namn i ligan, veckoutmaningen,
inloggning, föräldrabutik, lärandeöversikt och testmiljö. Kan köras med
Chromium (eller `AA_BROWSER=webkit` om WebKit finns installerat).
Detta är inte ett test mot den riktiga databasen.

GitHub Actions kör Chromium automatiskt med mobil viewport-emulering.
WebKit-jobbet kan köras via workflow_dispatch på Ubuntu 24.04; installationen
av WebKit har ännu inte slutförts i testmiljön och är därför inte ett godkänt test.
WebKit är motorn som Safari använder, men även ett godkänt emuleringstest
ersätter inte prov på iPhone.
