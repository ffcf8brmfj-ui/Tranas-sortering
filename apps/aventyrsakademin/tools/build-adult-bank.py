"""Reproducible, original adult question bank. Run from any directory."""
from pathlib import Path
import json, random, re, unicodedata, math, hashlib
from fractions import Fraction
from itertools import permutations
ROOT=Path(__file__).resolve().parents[1]
rng=random.Random(240)
subjects={}
seen=set()
def key(s): return re.sub(r'[^\w]+',' ',unicodedata.normalize('NFKC',s).casefold()).strip()
def level(sid,title,rows):
    bs=subjects.setdefault(sid,{'blocks':[]})['blocks']; n=len(bs)+1; bid=f'adult-{sid}-{n:02}'
    assert len(rows)==11,(sid,title,len(rows))
    questions=[]
    for i,(prompt,answer,wrong,why) in enumerate(rows):
        opts=[str(answer)]+list(map(str,wrong))
        assert len(set(opts))==4,(prompt,opts)
        assert key(prompt) not in seen,prompt
        seen.add(key(prompt))
        rng.shuffle(opts)
        questions.append(dict(id=f'{bid}-q{i+1:02}',grade=20,question=prompt,options=opts,answer=str(answer),correctIndex=opts.index(str(answer)),explanation=why,difficulty=min(4,1+(n-1)//max(2, 4 if sid in ('matte','logik','engelska') else 2)),source='original-adult-2.40'))
    bs.append(dict(id=bid,grade=20,title=title,practiceQuestions=questions[:6],diagnostic={'questions':questions[6:]}))
def distractors(sid,title,q,a,items):
    if re.fullmatch(r'\d{4}',a):
        y=int(a); offsets=rng.sample([-29,-15,-9,-5,-3,3,5,9,15,29],3);return [str(y+x) for x in offsets]
    if sid=='geografi' and title in ['Europa – platser och gränser','Afrika och Mellanöstern','Asien och Oceanien','Amerika']:
        pools=[
          ('land|stat|republik|huvudstad är', 'Andorra|Portugal|Slovenien|Estland|Norge|Etiopien|Marocko|Benin|Sydafrika|Bhutan|Vietnam|Sydkorea|Mongoliet|Japan|Kanada|Uruguay|Chile|Ecuador|Argentina|Jordanien|Österrike|Kroatien|Algeriet|Malaysia|Paraguay|Peru'),
          ('flod','Donau|Tibern|Nilen|Tigris|Amazonfloden|Rhen|Seine|Volga|Eufrat|Mekong|Mississippi|Orinoco|Paraná'),
          ('bergskedj|bergsregion','Uralbergen|Anderna|Himalaya|Klippiga bergen|Atlasbergen|Alperna|Pyrenéerna|Karpaterna|Kaukasus'),
          ('sund|havsvik|vik|hav ligger|kanal','Öresund|Adriatiska havet|Persiska viken|Bengaliska viken|Panamakanalen|Bosporen|Gibraltar sund|Omanbukten|Röda havet|Kattegatt'),
          ('östat|ö delas|ögrupp|stor ö|öar','Madagaskar|Borneo|Honshu|Kuba|Irland|Nya Zeeland|Sumatra|Sicilien|Sri Lanka|Java'),
          ('stad|huvudstad','Rom|Amman|Tokyo|Canberra|Chicago|Bergen|Budapest|Casablanca|Hanoi|Quito|Ljubljana|Ottawa')]
        for pattern,pool in pools:
            values=pool.split('|')
            if a in values:
                return rng.sample([x for x in values if x!=a],3)
    others=list(dict.fromkeys(x[1] for x in items if x[1]!=a))
    return rng.sample(others,3)
def facts(sid,title,raw):
    items=[line.strip().split('|') for line in raw.strip().splitlines() if line.strip()]
    assert len(items)==11,(sid,title,len(items))
    rows=[]
    for item in items:
        assert len(item) in (3,6),item
        q,a,e,*w=item
        if not w:
            w=distractors(sid,title,q,a,items)
        rows.append((q,a,w,e))
    level(sid,title,rows)
def num(q,a,wrong,why):
    a=str(a); w=list(dict.fromkeys(str(x) for x in wrong if str(x)!=a))
    assert len(w)>=3,(q,a,w)
    return q,a,w[:3],why
def sv(x):
    return str(x).replace('.',',')
def frac(x):
    return f'{x.numerator}/{x.denominator}' if x.denominator!=1 else str(x.numerator)
def numeric_levels():
    for k in range(14):
        rows=[]
        for i in range(11):
            n=i+2
            if k==0:
                a=17+4*i;b=3+i;c=6+i
                y=a+b*c; row=num(f'Beräkna {a} + {b} × {c}.',y,[(a+b)*c,a*b+c,y+b],f'Multiplicera först: {b} × {c} = {b*c}. Lägg sedan till {a}.')
            elif k==1:
                a=150+40*i;p=12+2*i;y=Fraction(a*p,100)
                row=num(f'En vara kostar {a} kr. Hur många kronor är {p} % av priset?',sv(float(y)),[sv(float(a-y)),sv(float(y*2)),sv(float(y/2))],f'{p}/100 × {a} = {sv(float(y))} kr.')
            elif k==2:
                a=2+i;b=a+1;c=2*a+3;y=Fraction(a,b)+Fraction(1,c)
                row=num(f'Beräkna {a}/{b} + 1/{c}. Svara som ett förenklat bråk.',frac(y),[frac(Fraction(a+1,b+c)),frac(Fraction(a+1,b*c)),frac(y+1)],f'Med gemensam nämnare blir det ({a} × {c} + {b})/({b} × {c}) = {frac(y)}.')
            elif k==3:
                a=3+i;b=4+2*i;x=5+3*i;y=a*x+b
                row=num(f'Lös ekvationen {a}x + {b} = {y}.',x,[x+1,x-1,y-b],f'Subtrahera {b} och dela med {a}: x = ({y} − {b})/{a} = {x}.')
            elif k==4:
                a=10+2*i;b=12+i;y=a*b
                row=num(f'Ett rektangulärt rum är {a} m långt och {b} m brett. Hur stor är arean i m²?',y,[2*(a+b),y+a,y*2],f'Area = längd × bredd = {a} × {b} = {y} m².')
            elif k==5:
                a=60+5*i;t=2+i;y=a*t
                row=num(f'En bil håller {a} km/h i {t} timmar utan stopp. Hur långt kör den i km?',y,[a+t,y+a,y*2],f'Sträcka = hastighet × tid = {a} × {t} = {y} km.')
            elif k==6:
                a=1000+100*i;p=5+i;y=Fraction(a*(100+p)*(100+p),10000)
                row=num(f'{a} kr växer med {p} % per år två år i rad. Vad är slutvärdet i kronor?',sv(float(y)),[sv(float(Fraction(a*(100+2*p),100))),sv(float(Fraction(a*(100+p),100))),sv(float(y+10))],f'Ränta på ränta: {a} × (1 + {p}/100)² = {sv(float(y))}.')
            elif k==7:
                a=3+i;b=4+2*i;c=2+i;y=Fraction(a,b+c+a)
                row=num(f'En urna innehåller {a} röda, {b} blå och {c} gröna kulor. Sannolikheten för röd vid ett slumpmässigt drag?',frac(y),[frac(Fraction(a,b+c)),frac(Fraction(b,a+b+c)),frac(Fraction(a+c,a+b+c)),frac(1-y)],f'Gynnsamma utfall: {a}. Totalt: {a+b+c}. Sannolikheten är {frac(y)}.')
            elif k==8:
                a=2+i;b=a+3;c=4+i;d=2*a+5;vals=[a,b,c,d,3*a+1];m=sorted(vals)[2]
                row=num(f'Vilken är medianen för talen '+', '.join(map(str,vals))+'?',m,[m+1,m-1,max(vals),min(vals)],f'Sortera: {", ".join(map(str,sorted(vals)))}. Det tredje talet är medianen.')
            elif k==9:
                a=3*n;b=4*n;y=5*n
                row=num(f'En rätvinklig triangel har kateter {a} och {b} cm. Hur lång är hypotenusan?',y,[a+b,y+n,y-n],f'Pythagoras: √({a}² + {b}²) = √{y*y} = {y} cm.')
            elif k==10:
                m=2+i;b=3+2*i;x=4+i;y=m*x+b
                row=num(f'Linjen y = {m}x + {b} går genom vilken y-koordinat när x = {x}?',y,[m*x,b*x+m,y+b,y+1],f'Sätt in x: {m} × {x} + {b} = {y}.')
            elif k==11:
                a=2+i;b=a+3;s=a+b;p=a*b
                row=num(f'Vilket är det större heltalsvärdet på x som löser x² − {s}x + {p} = 0?',b,[a,s,p,b+1],f'Faktorisera till (x − {a})(x − {b}) = 0. Den större roten är {b}.')
            elif k==12:
                a=2+i;b=3+i;y=a*b*(b-1)
                row=num(f'Om f(x) = {a}x^{b}, vad är f″(1)?',y,[a*b,a*(b-1),y+a],f'Första derivatan är {a*b}x^{b-1}; andra är {y}x^{b-2}. Vid x=1 blir det {y}.')
            else:
                a=2+i;b=3+i;y=math.comb(a+b,2)
                row=num(f'En grupp med {a+b} personer ska välja två representanter utan inbördes ordning. Hur många par är möjliga?',y,[(a+b)*(a+b-1),y+a,y-1],f'Antalet kombinationer är {a+b} × {a+b-1}/2 = {y}; varje par räknas bara en gång.')
            rows.append(row)
        level('matte',['Räkneordning','Procent i vardagen','Bråk och gemensam nämnare','Ekvationer','Geometrisk modellering','Hastighet och tid','Ränta på ränta','Sannolikhet','Median och sortering','Pythagoras sats','Linjära funktioner','Andragradsekvationer','Derivata','Kombinatorik'][k],rows)
def logic_levels():
    titles=['Talserier','Mönster med veksel','Geometriska följder','Rest och delbarhet','Kodade symboler','Villkorslogik','Mängder','Ordning och placering','Tidslogik','Sanningsvillkor','Slutledning','Kombinationer','Optimering','Sannolikhetslogik']
    names=['Ada','Bo','Cleo','Dani','Eli','Fia','Gustav','Hanna','Ida','Johan','Kim']
    for k,title in enumerate(titles):
        rows=[]
        for i,name in enumerate(names):
            n=i+2
            if k==0:
                st=2*n+1;step=n+3;seq=[st+j*step for j in range(4)];y=st+4*step
                row=num(f'Vilket tal fortsätter följden {", ".join(map(str,seq))} om skillnaden är konstant?',y,[y+1,y-step,y+step],f'Varje steg ökar med {step}. Nästa tal är {y}.')
            elif k==1:
                st=n;seq=[st,st+n,st+n-2,st+2*n-2,st+2*n-4];y=st+3*n-4
                row=num(f'Fortsätt {", ".join(map(str,seq))} när samma två förändringar turas om.',y,[y-2,y+n,y+2,y+3],f'Mönstret växlar mellan +{n} och −2. Nu lägger vi till {n}.')
            elif k==2:
                st=n+1;m=2+i%4;seq=[st*m**j for j in range(4)];y=st*m**4
                row=num(f'Vilket värde följer efter {", ".join(map(str,seq))} vid konstant kvot?',y,[y+m,y//m,y*2],f'Kvoten mellan två på varandra följande tal är {m}. Multiplicera det sista med {m}.')
            elif k==3:
                d=n+2;x=d*(n+3)+i+1;y=x%d
                row=num(f'Vid heltalsdivision av {x} med {d}, vilken rest blir kvar?',y,[y+1,y+2,d],f'{x} = {d} × {x//d} + {y}.')
            elif k==4:
                a=n+1;b=n+3;y=3*a+2*b
                row=num(f'En triangel betyder {a} och en kvadrat {b}. Vad betyder tre trianglar och två kvadrater tillsammans?',y,[3*b+2*a,y+b,y-a,y+1],f'Tre trianglar ger {3*a}, två kvadrater {2*b}; summan är {y}.')
            elif k==5:
                rows_logic=[
                 ('Om ett kort har X är det rött. Det är inte rött. Vad följer?','Det har inte X',['Det har X','Alla röda kort har X','Alla kort är röda'],'Kontraposition: X medför rött, alltså medför inte rött att X saknas.'),
                 ('Om en fil är godkänd är den signerad. Filen är signerad. Vad följer?','Inget säkert om godkännandet',['Den är godkänd','Den är underkänd','Alla signerade filer är godkända'],'Om P så Q betyder inte att om Q så P.'),
                 ('Alla med biljett får komma in. Erik har biljett. Vad följer?','Erik får komma in',['Erik får inte komma in','Alla inne har biljett','Erik har inget namn'],'Modus ponens: från P och P medför Q följer Q.'),
                 ('För att få starta krävs både nyckel och kod. Nyckeln finns men koden saknas. Vad följer?','Startvillkoret är inte uppfyllt',['Startvillkoret är uppfyllt','Ingen nyckel finns','Koden är överflödig'],'Båda delvillkoren måste vara uppfyllda.'),
                 ('Minst ett av två larm är aktivt. Det första är avstängt. Vad gäller?','Det andra är aktivt',['Det andra är avstängt','Båda är avstängda','Båda är aktiva'],'Om minst ett är aktivt men det första inte är aktivt måste det andra vara det.'),
                 ('Exakt ett av A och B är sant. A är sant. Vad gäller B?','B är falskt',['B är sant','B kan vara både sant och falskt','A blir falskt'],'Exakt ett utesluter att båda är sanna.'),
                 ('Några deltagare är programmerare. Kan man dra slutsatsen att alla är programmerare?','Nej, inte av uppgiften',['Ja, alla är det','Nej, ingen är det','Ja, exakt hälften'],'Några anger existens, inte alla.'),
                 ('Ingen cirkel är en triangel. Figuren F är en cirkel. Vad följer?','F är inte en triangel',['F är en triangel','F är en kvadrat','F är inte en cirkel'],'F tillhör gruppen cirklar, som enligt premissen inte överlappar trianglar.'),
                 ('Om A så B. Om B så C. A gäller. Vad följer säkert?','C gäller',['C gäller inte','B gäller inte','A gäller inte'],'Implikationerna kan kedjas: A medför B och B medför C.'),
                 ('Påståendet “alla kort är blå” är falskt. Vad måste gälla?','Minst ett kort är inte blått',['Inget kort är blått','Exakt ett kort är blått','Hälften är blå'],'En negation av alla innebär minst ett motexempel.'),
                 ('Villkoret är att antingen X eller Y eller båda är sanna. X och Y är båda sanna. Gäller villkoret?','Ja, båda är tillåtna',['Nej, exakt en krävs','Nej, ingen får vara sann','Det går inte att avgöra'],'Ett inklusivt eller är sant även när båda är sanna.')]
                row=rows_logic[i]
            elif k==6:
                a=15+2*i;b=12+i;c=3+i;y=a+b-c
                row=num(f'{a} personer gillar te, {b} kaffe, varav {c} gillar båda. Hur många gillar minst en av dryckerna?',y,[a+b,y+c+1,y-c],f'Addera grupperna och dra bort dubbelräkningen: {a}+{b}−{c}={y}.')
            elif k==7:
                total=12+2*i;left=3+i;y=total-left+1
                row=num(f'{name} står som nummer {left} från vänster i en rad med {total} personer. Vilket nummer från höger?',y,[y+1,y-1,total-left-1],f'Positionerna från båda håll summerar till antal personer + 1. {total}+1−{left}={y}.')
            elif k==8:
                h=7+i;m=45-i;delta=35+3*i;t=h*60+m+delta;y=f'{t//60:02}:{t%60:02}'
                row=num(f'Ett möte börjar {h:02}:{m:02} och tar {delta} minuter. När slutar det?',y,[f'{(t+10)//60:02}:{(t+10)%60:02}',f'{(t-10)//60:02}:{(t-10)%60:02}',f'{(t+60)//60:02}:{t%60:02}'],f'Addera {delta} minuter till starttiden och växla vid 60 minuter.')
            elif k==9:
                # Distinct truth table expressions, test positive/negative literals and operators.
                expressions=[('A och B',False,True,False),('A eller B',True,False,True),('inte A och B',False,True,True),('A och inte B',True,True,False),('inte (A eller B)',False,False,True),('inte (A och B)',True,False,True),('A eller inte B',False,True,False),('inte A eller B',True,False,False),('A eller (B och C)',False,True,False),('A och (B eller C)',True,False,True),('(A eller B) och C',True,True,False)]
                expr,av,bv,y=expressions[i];cv=(i==9); ctext=f', C är {"sant" if cv else "falskt"}' if 'C' in expr else ''
                row=(f'A är {"sant" if av else "falskt"}, B är {"sant" if bv else "falskt"}{ctext}. Vad gäller för uttrycket {expr}?','Sant' if y else 'Falskt',['Falskt' if y else 'Sant','Kan inte avgöras','A och B saknar sanningsvärden'],f'Ersätt varje variabel med dess sanningsvärde och följ parenteserna. Uttrycket blir {"sant" if y else "falskt"}.')
            elif k==10:
                x,y,z=[('biologer','naturvetare','forskningsintresserade'),('snickare','hantverkare','yrkesutövare'),('lärare','anställda','skattebetalare'),('geologer','forskare','läsare'),('pianister','musiker','artister'),('sparvar','fåglar','ryggradsdjur'),('laxar','fiskar','djur'),('rosor','blomväxter','växter'),('cylindrar','föremål','materiella objekt'),('romaner','böcker','trycksaker'),('koppartrådar','ledare','föremål')][i]
                row=(f'I ett logikproblem är alla {x} {y}, och alla {y} {z}. Vilken slutsats är nödvändig?',f'Alla {x} är {z}',[f'Alla {z} är {x}',f'Inga {x} är {z}',f'Alla {z} är {y}'],f'Mängden {x} ingår i {y}, som i sin tur ingår i {z}. Inneslutningen gäller även direkt.')
            elif k==11:
                a=3+i;b=2+i%4;c=2+i%3;y=a*b*c
                row=num(f'En kod består av ett av {a} ord, en av {b} siffror och en av {c} symboler. Hur många kombinationer finns?',y,[a+b+c,a*b+c,y+a],f'Multiplikationsprincipen ger {a} × {b} × {c} = {y}.')
            elif k==12:
                a=21+3*i;b=4+i;y=math.ceil(a/b)
                row=num(f'{a} lådor måste fraktas. En bil tar högst {b} lådor per tur. Minsta antalet turer?',y,[y+1,y-1,y+2],f'Dividera {a} med {b} och avrunda uppåt: även en delvis fylld bil kräver en tur.')
            else:
                a=4+i;b=3+i;y=Fraction(a*(a-1),(a+b)*(a+b-1))
                row=num(f'{a} gröna och {b} vita kulor ligger i en påse. Två dras utan återläggning. Sannolikheten för två gröna?',frac(y),[frac(Fraction(a*a,(a+b)**2)),frac(Fraction(a,a+b)),frac(1-y),frac(y/2)],f'Första draget {a}/{a+b}, andra {a-1}/{a+b-1}. Produkten förenklas till {frac(y)}.')
            rows.append(row)
        level('logik',title,rows)
# The topical files contain distinct factual questions with topic-related distractors.
def load_facts():
    for line in (ROOT/'tools'/'adult-facts.txt').read_text(encoding='utf8').splitlines()+['@END']:
        if line.startswith('@'):
            if 'rows' in locals():facts(sid,title,'\n'.join(rows))
            if line=='@END':break
            sid,title=line[1:].split('|',1);rows=[]
        elif line.strip():rows.append(line)
numeric_levels()
logic_levels()
load_facts()
assert len(subjects)==10,subjects.keys()
assert sum(len(s['blocks']) for s in subjects.values())==100
# The 2.40 byte-identical source catalog is a compatibility contract.
legacy={'revision':'2.40','audience':'adult','status':'original_draft_content_review_required','subjects':subjects}
legacy_bytes=(json.dumps(legacy,ensure_ascii=False,separators=(',',':'))+'\n').encode('utf8')
assert hashlib.sha1(f'blob {len(legacy_bytes)}\0'.encode()+legacy_bytes).hexdigest()=='e85c9948425a8bcdbd1467563da2a8df795e521f'
# Freeze the original random stream. Review overlays must never shuffle or rewrite
# the published 2.40 questions; the server still accepts their original IDs.
base={}
for subject in subjects.values():
    for b in subject['blocks']:
        for group in (b['practiceQuestions'],b['diagnostic']['questions']):
            for i,q in enumerate(group):
                base[q['id']]=(b,group,i,q)
review_rng=random.Random(247)
new_counts={'variant':0,'replacement':0}
reviewed=set()
positions={}
for line in (ROOT/'tools'/'adult-review-247.txt').read_text(encoding='utf8').splitlines():
    if not line.strip() or line.startswith('#'):continue
    bid,mode,prompt,answer,explain,*wrong=line.split('|')
    assert bid in base and bid not in reviewed and mode in new_counts,line
    reviewed.add(bid)
    b,group,i,old=base[bid]
    opts=[answer,*wrong]
    assert len(opts)==4 and len(set(map(key,opts)))==4 and all(opts),line
    assert key(prompt) not in seen,prompt
    seen.add(key(prompt))
    assert len(explain)>=15
    # Distinct review IDs even when the answer is unchanged. Balanced positions
    # per subject are set independently of the original random stream.
    sid=bid.split('-')[1]
    if not positions.get(sid):
        positions[sid]=list(range(4));review_rng.shuffle(positions[sid])
    right_position=positions[sid].pop()
    distractor_order=wrong[:];review_rng.shuffle(distractor_order)
    opts=distractor_order[:right_position]+[answer]+distractor_order[right_position:]
    q=dict(id=bid+('-a47' if mode=='variant' else '-r47'),grade=20,
           question=prompt,options=opts,answer=answer,correctIndex=opts.index(answer),
           explanation=explain,difficulty=old['difficulty'],source='authored-adult-2.47',
           bankRevision='2.47',variantOf=bid)
    if mode=='variant':
        assert group is b['practiceQuestions']
        b.setdefault('practiceAlternatives',[]).append(q)
    else:
        group[i]=q
    new_counts[mode]+=1
assert new_counts=={'variant':96,'replacement':9},new_counts
# Explicit distractor review: keep every prior ID and option array in the server
# catalog; only the active frontend row is replaced. New IDs still reference
# the *original* slot, including existing reserve questions for that slot.
v247={'revision':'2.47','audience':'adult','status':'staged_content_review_professional_review_pending','subjects':subjects}
v247_bytes=(json.dumps(v247,ensure_ascii=False,separators=(',',':'))+'\n').encode('utf8')
assert hashlib.sha1(f'blob {len(v247_bytes)}\0'.encode()+v247_bytes).hexdigest()=='87bca2add82ac3c696945c9059dc0d26204d0320'
distractor_rng=random.Random(2472)
positions={}; repaired=set()
for line in (ROOT/'tools'/'adult-distractors-2472.txt').read_text(encoding='utf8').splitlines():
    if not line.strip() or line.startswith('#'):continue
    bid,*parts=line.split('|')
    assert len(parts) in (3,4) and bid in base and bid not in repaired,line
    wrong=parts[:3]
    b,group,i,old=base[bid]
    assert group[i]['id']==bid, 'Do not replace an already revised question: '+bid
    prompt=parts[3] if len(parts)==4 else old['question']
    if prompt!=old['question']:
        assert key(prompt) not in seen,prompt
        seen.add(key(prompt))
    assert len(set(map(key,[old['answer'],*wrong])))==4 and all(wrong),line
    sid=bid.split('-')[1]
    if not positions.get(sid):
        positions[sid]=list(range(4));distractor_rng.shuffle(positions[sid])
    right_pos=positions[sid].pop()
    distractor_rng.shuffle(wrong)
    opts=wrong[:right_pos]+[old['answer']]+wrong[right_pos:]
    group[i]=dict(old,id=bid+'-r472',question=prompt,options=opts,correctIndex=right_pos,
                  source='authored-adult-2.47.2',bankRevision='2.47.2',variantOf=bid)
    repaired.add(bid)
assert len(repaired)==244
out={'revision':'2.47.2','audience':'adult','status':'staged_content_review_professional_review_pending','subjects':subjects}
# 2.49 review overlay: preserve the exact previous catalog and its snapshots.
old_bytes=(json.dumps(out,ensure_ascii=False,separators=(',',':'))+'\n').encode('utf8')
assert hashlib.sha1(f'blob {len(old_bytes)}\0'.encode()+old_bytes).hexdigest()=='5c8e83ed665fd796fd20ac7fc7b4dcc600a83b21'
rng249=random.Random(249)
positions={}; reviewed249=set()
for line in (ROOT/'tools'/'adult-review-249.txt').read_text(encoding='utf8').splitlines():
    if not line.strip() or line.startswith('#'):continue
    bid,prompt,answer,explain,*wrong=line.split('|')
    assert bid in base and bid not in reviewed249,line
    b,group,i,old=base[bid]
    assert group[i]['id']==bid, 'Already revised: '+bid
    assert len(wrong)==3 and len(set(map(key,[answer,*wrong])))==4 and all(wrong),line
    assert len(explain)>=15,line
    if key(prompt)!=key(old['question']):
        assert key(prompt) not in seen,prompt
        seen.add(key(prompt))
    assert (prompt,answer,explain,set(wrong)) != (old['question'],old['answer'],old['explanation'],set(old['options'])-{old['answer']}),line
    sid=bid.split('-')[1]
    if not positions.get(sid):
        positions[sid]=list(range(4));rng249.shuffle(positions[sid])
    right_pos=positions[sid].pop()
    rng249.shuffle(wrong)
    opts=wrong[:right_pos]+[answer]+wrong[right_pos:]
    group[i]=dict(old,id=bid+'-r49',question=prompt,answer=answer,options=opts,
                  correctIndex=right_pos,explanation=explain,source='authored-adult-2.49',
                  bankRevision='2.49',variantOf=bid)
    reviewed249.add(bid)
assert len(reviewed249)==105
out['revision']='2.49'
# 2.50 appends original new variants, one per previously unvaried practice slot.
previous_bytes=(json.dumps(out,ensure_ascii=False,separators=(',',':'))+'\n').encode('utf8')
assert hashlib.sha1(f'blob {len(previous_bytes)}\0'.encode()+previous_bytes).hexdigest()=='dc713d83b548123672cf770db4a7b998544169c2'
rng250=random.Random(250)
positions={}; added250=set(); counts250={}
header=None
for line in (ROOT/'tools'/'adult-expansion-250.txt').read_text(encoding='utf8').splitlines():
    if not line.strip() or line.startswith('#'):continue
    if line.startswith('@'):
        header=line[1:]
        continue
    slot,prompt,answer,explain,*wrong=line.split('|')
    bid=f'adult-{header}-q{slot}'
    assert bid in base and bid not in added250,line
    b,group,i,old=base[bid]
    assert group is b['practiceQuestions'] and slot in ('02','03','05','06'),line
    assert all(q.get('variantOf')!=bid for q in b.get('practiceAlternatives',[])),line
    assert key(prompt) not in seen,prompt
    seen.add(key(prompt))
    assert len(wrong)==3 and len(set(map(key,[answer,*wrong])))==4 and all(wrong),line
    assert len(explain)>=15,line
    sid=bid.split('-')[1]
    if not positions.get(sid):
        positions[sid]=list(range(4));rng250.shuffle(positions[sid])
    right_pos=positions[sid].pop()
    rng250.shuffle(wrong)
    opts=wrong[:right_pos]+[answer]+wrong[right_pos:]
    b.setdefault('practiceAlternatives',[]).append(dict(
        id=bid+'-a50',grade=20,question=prompt,options=opts,answer=answer,
        correctIndex=right_pos,explanation=explain,difficulty=old['difficulty'],
        source='authored-adult-2.50',bankRevision='2.50',variantOf=bid))
    added250.add(bid)
    counts250[sid]=counts250.get(sid,0)+1
assert counts250=={sid:32 for sid in ('geografi','historia','fysik','kemi','biologi','samhallskunskap')},counts250
assert len(added250)==192
out['revision']='2.50'
# 2.51 replaces previously unrevised questions without altering historical IDs.
previous_bytes=(json.dumps(out,ensure_ascii=False,separators=(',',':'))+'\n').encode('utf8')
assert hashlib.sha1(f'blob {len(previous_bytes)}\0'.encode()+previous_bytes).hexdigest()=='c53cdb9ffa0e0e970240b0a4dd334b6ecc2a7ff9'
rng251=random.Random(251)
positions={}; reviewed251=set(); counts251={}
for line in (ROOT/'tools'/'adult-review-251.txt').read_text(encoding='utf8').splitlines():
    if not line.strip() or line.startswith('#'):continue
    bid,prompt,answer,explain,*wrong=line.split('|')
    assert bid in base and bid not in reviewed251,line
    b,group,i,old=base[bid]
    assert group[i]['id']==bid, 'Already revised: '+bid
    assert len(wrong)==3 and len(set(map(key,[answer,*wrong])))==4 and all(wrong),line
    assert len(explain)>=15 and key(prompt) not in seen,line
    seen.add(key(prompt))
    sid=bid.split('-')[1]
    if not positions.get(sid):
        positions[sid]=list(range(4));rng251.shuffle(positions[sid])
    right_pos=positions[sid].pop()
    rng251.shuffle(wrong)
    opts=wrong[:right_pos]+[answer]+wrong[right_pos:]
    group[i]=dict(old,id=bid+'-r51',question=prompt,answer=answer,options=opts,
                  correctIndex=right_pos,explanation=explain,source='authored-adult-2.51',
                  bankRevision='2.51',variantOf=bid)
    reviewed251.add(bid)
    counts251[sid]=counts251.get(sid,0)+1
assert counts251=={sid:8 for sid in ('fysik','kemi','biologi','samhallskunskap')},counts251
out['revision']='2.51'
(ROOT/'adult-question-bank-v1.json').write_text(json.dumps(out,ensure_ascii=False,separators=(',',':'))+'\n',encoding='utf8')
print(f'{1100+new_counts["variant"]+len(added250)} aktiva frågor, {sum(len(s["blocks"]) for s in subjects.values())} nivåer, {len(subjects)} ämnen; {new_counts}')
