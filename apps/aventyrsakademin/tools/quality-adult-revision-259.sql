-- Draft only; one transaction, review before applying.
create table aa_league.quality_superseded_259(
 old_id text primary key references aa_league.questions(id),
 new_id text not null unique references aa_league.questions(id)
);
alter table aa_league.quality_superseded_259 enable row level security;
revoke all on aa_league.quality_superseded_259 from public,anon,authenticated;
create temporary table quality_adult_edits_259(
 old_id text primary key,new_id text unique,level_id text,base_id text,subject text,
 prompt text,old_answer text,old_options text[],new_options text[],explanation text
) on commit drop;
insert into quality_adult_edits_259 values
('adult-kemi-04-q01','adult-kemi-04-q01-r259','adult-kemi-04','adult-kemi-04-q01','kemi','Vad betecknar pH ungefär i en utspädd vattenlösning?','Negativa tiologaritmen av vätejonaktiviteten',array['Protonmottagare','Negativa tiologaritmen av vätejonaktiviteten','Amfolyt','pH sjunker en enhet'],array['Negativa tiologaritmen av hydroxidjonaktiviteten','Negativa tiologaritmen av vätejonaktiviteten','Tiologaritmen av förhållandet mellan vätejonaktivitet och hydroxidjonaktivitet','Negativa naturliga logaritmen av vätejonaktiviteten'],'Lägre pH betyder högre vätejonaktivitet.'),
('adult-biologi-02-q02','adult-biologi-02-q02-r259','adult-biologi-02','adult-biologi-02-q02','biologi','Vad är genotyp?','En individs genetiska sammansättning vid ett eller flera loci',array['En individs genetiska sammansättning vid ett eller flera loci','Mutation','RNA bildas med DNA som mall','Heterozygot'],array['En individs genetiska sammansättning vid ett eller flera loci','En individs observerbara egenskaper till följd av gener och miljö','En populations fördelning av allelfrekvenser över flera generationer','En förändring i DNA-sekvensen vid ett eller flera loci'],'Fenotypen påverkas ofta också av miljön.'),
('adult-biologi-06-q01','adult-biologi-06-q01-r259','adult-biologi-06','adult-biologi-06-q01','biologi','Vad skiljer bakterier från typiska eukaryota celler?','Bakterier saknar membranomsluten cellkärna',array['Bakterier saknar membranomsluten cellkärna','Kapsel','Svampar','En värdcell'],array['Bakterier saknar membranomsluten cellkärna','Bakterier saknar alltid ribosomer för att tillverka protein','Bakterier har alltid arvsmassa innesluten i mitokondrier','Bakterier har alltid flera membranomslutna cellkärnor'],'Deras DNA finns i cytoplasmans nukleoid.'),
('adult-biologi-07-q11','adult-biologi-07-q11-r259','adult-biologi-07','adult-biologi-07-q11','biologi','Varför är fosfolipider amfifila?','De har både hydrofil och hydrofob del',array['Klyvöppningar','Glykolys','De har både hydrofil och hydrofob del','ATP'],array['De har två vattenlösliga delar och saknar opolära kedjor','De är helt opolära och saknar laddningsbara eller polära grupper','De har både hydrofil och hydrofob del','De består enbart av hydrofila sockergrupper utan lipidkedjor'],'Det möjliggör spontana membranstrukturer.'),
('adult-biologi-08-q05','adult-biologi-08-q05-r259','adult-biologi-08','adult-biologi-08-q05','biologi','Vad är en confounder?','En bakomliggande faktor som kan förvränga sambandet',array['Hypotes','Placebogrupp','Gelelektrofores','En bakomliggande faktor som kan förvränga sambandet'],array['En mellanliggande faktor som ligger i orsakskedjan från exponering till utfall','En effektmodifierare som ändrar sambandet mellan exponering och utfall','Ett slumpmässigt mätfel som uppstår oberoende av både exponering och utfall','En bakomliggande faktor som kan förvränga sambandet'],'Den kan vara kopplad till både exponering och utfall.'),
('adult-samhallskunskap-05-q01-a47','adult-samhallskunskap-05-q01-a47-r259','adult-samhallskunskap-05','adult-samhallskunskap-05-q01','samhallskunskap','Vilken skillnad finns mellan Europeiska rådet och Europeiska unionens råd?','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar',array['Det senare är en europeisk domstol','Det förra beslutar om FN:s budget','Båda består av exakt samma personer','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar'],array['Det förra samlar medlemsstaternas ministrar, det senare stats- och regeringscheferna','Det förra består av EU-domstolens domare, det senare av Europaparlamentets ledamöter','Det förra samlar EU-kommissionens ledamöter, det senare medlemsstaternas centralbankschefer','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar'],'Organen har olika deltagare och uppgifter även om namnen liknar varandra.'),
('adult-allmanbildning-12-q08','adult-allmanbildning-12-q08-r259','adult-allmanbildning-12','adult-allmanbildning-12-q08','allmanbildning','Vad är ett skjutmått främst avsett för?','Mätning av bland annat yttre, inre och djupmått',array['Beläggning med zink','Fräsning','Svarvning','Mätning av bland annat yttre, inre och djupmått'],array['Mätning av ytjämnhet och mikroskopiska repor på material','Mätning av vinkelavvikelser och vinkellägen hos plana ytor','Mätning av vridmoment och rotationskraft hos skruvförband','Mätning av bland annat yttre, inre och djupmått'],'Verktyget har käftar och ofta en djupmätare.'),
('adult-historia-04-q01-a47','adult-historia-04-q01-a47-r259','adult-historia-04','adult-historia-04-q01','historia','Vilket dokument antogs 1789 under franska revolutionen och formulerade medborgerliga rättigheter?','Förklaringen om människans och medborgarens rättigheter',array['Förklaringen om människans och medborgarens rättigheter','Wienkongressens slutakt','Magna Carta','Versaillesfördraget'],array['Förklaringen om människans och medborgarens rättigheter','Förklaringen om kvinnans och medborgarinnans rättigheter','Deklarationen om den amerikanska självständigheten','Förenta staternas tillägg om medborgerliga rättigheter'],'Dokumentet uttryckte bland annat frihet och rättslig jämlikhet.');

do $guard$
begin
 if exists(select from quality_adult_edits_259 e left join aa_league.questions q on q.id=e.old_id
  left join aa_league.questions base on base.id=e.base_id
  left join aa_league.weekly_pool p on p.id=e.old_id
  where q.id is null or base.id is null or base.variant_of is not null or p.id is null
  or (q.level_id,coalesce(q.variant_of,q.id),q.answer,q.options,p.subject,p.prompt,p.answer,p.options)
   is distinct from (e.level_id,e.base_id,e.old_answer,e.old_options,e.subject,e.prompt,e.old_answer,e.old_options))
 then raise exception 'Historical league/weekly source mismatch';end if;
 if exists(select from quality_adult_edits_259 e join aa_league.questions r on r.variant_of=e.old_id and r.review_kind='replacement') then raise exception 'Source already superseded';end if;
end $guard$;
insert into aa_league.questions(id,level_id,answer,options,variant_of,review_kind)
select e.new_id,e.level_id,e.old_answer,e.new_options,e.base_id,coalesce(q.review_kind,'replacement')
from quality_adult_edits_259 e join aa_league.questions q on q.id=e.old_id;
insert into aa_league.weekly_pool(id,subject,prompt,options,answer,explanation)
select new_id,subject,prompt,new_options,old_answer,explanation from quality_adult_edits_259;
insert into aa_league.quality_superseded_259(old_id,new_id)
select old_id,new_id from quality_adult_edits_259;
create or replace function aa_league.weekly_question_ids(w date) returns text[]
language sql stable set search_path='' as $$
 with legacy as (
  select p.id,p.subject,row_number() over(partition by p.subject order by md5('weekly-v1:'||p.id),p.id) n,
    count(*) over(partition by p.subject) c
  from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id where q.variant_of is null
 ), eligible as (
  select p.id,p.subject
  from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id
  where not exists(select 1 from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement')
  and not exists(select 1 from aa_league.quality_superseded_259 x where x.old_id=q.id)
 ), revised as (
  select e.id,e.subject,row_number() over(partition by e.subject order by
    case when exists(select 1 from legacy l where l.id=e.id and l.n=1) then 1 else 0 end,
    md5('weekly-v2:'||e.id),e.id) n,count(*) over(partition by e.subject) c
  from eligible e
 ), picked as (
  select id,subject from legacy where w<date '2026-12-28' and n=1+(((w-date '2026-12-21')/7%c)+c)%c
  union all
  select id,subject from revised where w>=date '2026-12-28' and n=1+(((w-date '2026-12-28')/7%c)+c)%c
 )
 select coalesce((select question_ids from aa_league.weekly_rounds where week=w),
    (select array_agg(id order by md5(w::text||':'||subject),subject) from picked))
$$;
