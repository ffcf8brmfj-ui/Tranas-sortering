# Äventyrsakademin – repetitionsgranskning och första åtgärd

Datum: 2026-12-20  
App: `apps/aventyrsakademin/index.html`  
Frågebank: `apps/aventyrsakademin/question-bank-teacher-review-v1.json`

## Fynd före ändringen

- 10 ämnen och 269 namngivna block.
- Flera ämnen innehöll nästan identiska begreppsfrågor som bara bytte inledning, exempelvis ”Vilket begrepp passar beskrivningen …”, ”Välj rätt begrepp …” och ”Vilket ämnesord beskriver följande …”.
- Exakt samma frågetext förekom flera gånger i samma ämne och årskurs.
- Vissa block hade färre än 10 övningsfrågor och diagnostikfrågor som överlappade övningsfrågorna.
- Biologi åk 6 har 8 block med 80 olika frågor. De frågorna har bevarats i samma ordning.

## Åtgärder i appversion 2.10

1. Varje block normaliseras till 5 övningsfrågor och 5 diagnosfrågor.
2. Inom respektive femfrågesdel väljs olika frågestammar/kunskapsbegrepp när banken erbjuder alternativ.
3. När ett block behöver kompletteras prioriteras först frågor från samma block, därefter samma ämne, årskurs och delområde, och sist samma ämne och årskurs.
4. Varje elevprofil får en egen historik med frågetext. När ett nytt block börjar prioriteras frågor som profilen inte har besvarat tidigare.
5. Vid underkänd diagnos väljs en ny uppsättning frågor inför nästa försök, i stället för att omedelbart upprepa exakt samma diagnos.
6. Befintliga stjärnor, rätt/fel-totaler, avklarade block och historik nollställs inte. Om ett äldre block hade mer än fem övningsfrågor begränsas endast den aktuella frågepositionen till fem, så att eleven fortsätter vid diagnosen i stället för att fastna utanför den nya femfrågesdelen.
7. Appen och service worker-cache har versionshöjts för att enheter ska hämta den nya koden.

## Maskinell kontroll av frågeurvalet

Simulering av normaliseringslogiken mot frågebanken:

- 269 block kontrollerade.
- 5 övningsfrågor och 5 diagnosfrågor per block.
- 0 identiska frågetexter inom samma block.
- 0 dubbletter av normaliserat begrepp i den statiska grunduppsättningen inom respektive femfrågesdel.
- 0 fel i kontrollen av fyra svarsalternativ och att `options[correctIndex]` matchar `answer`.
- Separat simulering av profilernas löpande frågehistorik visar att 161 frågeplatser fortfarande saknar en tidigare oanvänd exakt frågetext i den befintliga banken. Efter att unika texter tagit slut uppstår dessutom 74 fall där ett kunskapsbegrepp återkommer inom en femfrågedel. Detta är innehållsbrister, inte tekniska dubbletter som en formatteringsändring bör dölja.
- Biologi åk 6 bevarad.

Detta är en statisk kontroll/simulering av data och kodlogik, inte en fullständig körning i Safari på varje enhet. Facitens ämnesmässiga korrekthet har inte faktagranskats fråga för fråga.

## Kvarvarande innehållsarbete

Det här är första tekniska passet. Det minskar upprepning inom block och undviker att en elev får samma exakta frågetext igen när det finns obesvarade alternativ. Däremot finns det fortfarande för få unika frågetexter för att garantera noll upprepningar genom samtliga block i alla ämnen.

Uppskattat antal nya unika frågetexter som behövs för att fylla hela nuvarande progression utan att återanvända exakta texter:

| Ämne | Åk 3 | Åk 5 | Åk 6 |
|---|---:|---:|---:|
| Matematik | 17 | 5 | 6 |
| Svenska | 9 | 4 | 3 |
| Engelska | 11 | 4 | 3 |
| Geografi | 9 | 6 | 4 |
| Historia | 6 | 5 | 5 |
| Religion | 6 | 21 | 8 |
| Biologi | 0 | 0 | 0 |
| Fysik | 6 | 0 | 3 |
| Kemi | 9 | 0 | 5 |
| Samhällskunskap | 5 | 1 | 0 |
| **Totalt** | **78** | **46** | **37** |

Dessa är uppskattade luckor utifrån antal unika befintliga frågetexter jämfört med 10 frågor per block. De 161 luckorna räknar bara exakta frågetexter; de täcker inte fullt ut behovet av nya kunskapsbegrepp. Nästa innehållspass ska skriva nya, ämnesrelevanta frågor för dessa luckor och särskilt förbättra religion åk 5, där bristen är störst. Vi ska inte fylla luckorna med mekaniska omformuleringar som bara ser nya ut.
