# Äventyrsakademin – frågebankens automatiska kontroll

**Status: utkast för lärargranskning.** Inte godkänd för elevbelöningar innan ämneslärare har granskat innehållet.

## Omfattning

- Ämnen: 10
- Namngivna frågeblock: 269
- Övningsfrågor: 2518
- Diagnosfrågor: 1345
- Automatiska struktur-/facitfel i inkluderade frågor: 0

| Ämne | Block | Övningsfrågor | Diagnosfrågor |
|---|---:|---:|---:|
| Matematik | 45 | 430 | 225 |
| Svenska | 26 | 246 | 130 |
| Engelska | 28 | 264 | 140 |
| Geografi | 23 | 213 | 115 |
| Historia | 24 | 224 | 120 |
| Religion | 27 | 235 | 135 |
| Biologi | 26 | 235 | 130 |
| Fysik | 23 | 221 | 115 |
| Kemi | 24 | 226 | 120 |
| Samhällskunskap | 23 | 224 | 115 |

## Struktur och progression

- Matematik börjar med **Multiplikation – tabeller, grupper och problemlösning**, följt av **Addition – huvudräkning och uppställning**, subtraktion och division.
- Övriga ämnen är uppdelade i namngivna innehållsområden. Religion har särskilda block för bland annat kristendom, islam, buddhism och hinduism där frågorna kunde klassificeras.
- Varje block har upp till 10 övningsfrågor och 5 diagnosfrågor.
- Diagnosen är godkänd vid minst 80 % (4 av 5 rätt).
- Varje fråga ger en stjärna vid rätt svar enligt föreslagen belöningsmodell.
- Nästa block bör låsas upp först när diagnosen är godkänd. Stjärnor löses in enligt en gräns som familjen/läraren bestämmer.

## Automatiska tester

- Fyra svarsalternativ per fråga.
- Inga identiska alternativ inom samma fråga.
- Facitindex pekar på samma svar som fältet answer.
- Exakta dubbletter bland övningsfrågor tas bort inom varje block.
- Varje inkluderat block har minst sex övningsfrågor och fem diagnosfrågor.

**Automatiskt resultat: PASS.**

## Lärargranskning krävs

Automatiska tester kan kontrollera struktur och att facit pekar på rätt svarsalternativ i datafilen. De kan inte bevisa att ämnesfakta är riktiga, att distraktorer är pedagogiskt bra, att frågorna passar årskursen eller att varje fråga följer Lgr22. Varje block är därför markerat för lärargranskning och ska inte användas för belöningar innan granskningen är klar.

**Viktigt:** Frågebanken är nu en separat datafil i repot. Den är inte ännu inkopplad i den publicerade appens blockflöde; det är nästa integrationssteg.
