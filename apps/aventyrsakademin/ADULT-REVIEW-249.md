# 2.49 – Fördjupad granskning av matematik, logik och engelska

Vuxenbankens revision är 2.49. Antalet aktiva frågor (1 196), nivåer (100)
och checkpoints (24) är oförändrat. Barnens frågebanksrevisioner är oförändrade.

## Resultat
- Matematik: 154 facit oberoende omräknade från publicerad frågetext; samtliga
  alternativ numeriskt skilda och sannolikhetsalternativ inom intervallet 0–1.
  Inga innehållsändringar i matematik.
- Logik: 132 beräknings- och sanningslogikfacit maskinellt kontrollerade;
  22 verbala slutledningsfrågor genomlästa. 23 ersatta frågeposter: 11
  restproblem, 11 sanningsvärdesproblem och ett villkorsproblem. Restalternativ
  är alla möjliga restvärden. Sanningslogik testar nu två uttryck med fyra
  möjliga kombinationer, med explicit gruppering och förklaring.
- Engelska: 132 frågeposter genomlästa. 82 ersättningar med naturligare
  alternativ, tydligare grammatiska villkor, formell korrespondens, idiom,
  phrasal verbs och precisare betydelseskillnader.

Källstöd för riktad kontroll av grammatik och ordnyanser:
- British Council LearnEnglish: https://learnenglish.britishcouncil.org/free-resources/grammar/b1-b2/conditionals-third-mixed
- Cambridge Dictionary: https://dictionary.cambridge.org/dictionary/english/infer
- Cambridge Dictionary: https://dictionary.cambridge.org/dictionary/english/innocuous
- Cambridge Dictionary: https://dictionary.cambridge.org/dictionary/learner-english/back-out
- Cambridge English Grammar Today: https://dictionary.cambridge.org/grammar/british-grammar/prepositional-verbs

Innehållet är egenformulerat. Detta är riktad granskning, inte professionell
lärargranskning. Matematik och logik har fortfarande många parametriska
varianter med samma problemlösningsmetod; övriga vuxenämnen behöver fortsatt
faktagranskning och pedagogisk variation.

## Kompatibilitet

Generatorn reproducerar byte-identiskt revision 2.47.2 innan den applicerar
tools/adult-review-249.txt. Samtliga 105 nya ID:n har suffix -r49, pekar på
samma ursprungliga frågeplats och behåller tidigare nivåordning. Inga gamla
fråge-ID:n eller svarsalternativ i serverkatalogen ändras. Den nya katalogen
har 1 554 poster, varav 1 196 aktiva och 358 arkiverade. Redan frysta
veckoomgångar och kvitton är oförändrade; framtida ej frysta omgångar kan välja
nya ID:n. Inga ändringar av lagringsnycklar, RPC-regler eller behörigheter.

Kör generatorn, tools/audit-adult-249.py, tests/adult.cjs och befintlig
regression. SQL-test: supabase/tests/adult-review-249.sql.
Appversion 2.49, service worker v76. Ingen betaltjänst.
