# 2.51 – Klurigare vuxenfrågor

Riktad, avgränsad kvalitetshöjning enligt Mathias önskemål.
32 tidigare oreviderade originalposter ersätts: åtta vardera i fysik,
kemi, biologi och samhällskunskap. 1 356 övriga aktiva poster är
innehållsmässigt oförändrade. 1 388 aktiva vuxenfrågor, 100 nivåer och
24 checkpoints kvarstår; barnbanken påverkas inte.

Nya frågor kräver tillämpning, begreppsdistinktioner och fler beräkningssteg.
Distraktorerna är jämförbara och bygger på rimliga missuppfattningar.
Särskilt åtgärdas de tvetydiga alternativen elektrisk ström/strömstyrka
och elektrisk spänning/potentialskillnad i två fysikfrågor.
Svårighetsmetadata och nivåordning bevaras för befintligt adaptivt urval;
den ökade utmaningen ligger i frågeinnehållet.
Fortsatt granskning av resterande frågor, särskilt matematik, logik,
engelska och allmänbildning, återstår. Ingen professionell granskning.

Riktat källstöd (egenformulerade frågor och förklaringar):
- https://openstax.org/books/college-physics-2e/pages/4-2-newtons-first-law-of-motion-inertia
- https://openstax.org/books/college-physics-2e/pages/8-section-summary
- https://openstax.org/books/college-physics-2e/pages/21-section-summary
- https://openstax.org/books/biology-2e/pages/4-3-eukaryotic-cells
- https://openstax.org/books/biology-2e/pages/19-2-population-genetics
- https://openstax.org/books/principles-economics-3e/pages/19-key-concepts-and-summary

Generatorn rekonstruerar exakt katalog 2.50 före överlägget.
Nya ID:n har suffix -r51 och variantOf pekar på ursprunglig frågeplats.
Gamla ID:n, svar och historisk veckopool bevaras på servern.
Katalogen växer från 1 746 till 1 778 poster: 1 388 aktiva och 390 arkiverade.
Ingen ändring av lagringsnycklar, poäng, RPC, behörigheter, struktur eller
färdiga veckoomgångar. Inga betaltjänster.

Separat audit: tools/audit-adult-251.py (nio kvantitativa facit).
SQL-test: supabase/tests/adult-review-251.sql (64 syntetiska ligakvitton,
åtta avvisade felaktiga försök, 52 framtida veckor, rollback).
Apprevision 2.51, vuxenbank 2.51, cache v78. Barnrevision 2.46.
