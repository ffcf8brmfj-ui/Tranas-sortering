-- Final pre-publication clarification of three newly inserted, not-yet-published prompts only.
-- No previously published ID or answer changes; abort if any new row was already selected in a frozen round.
do $$ begin
  assert not exists(select 1 from aa_league.weekly_rounds where question_ids && array['adult-geografi-02-q07-r472','adult-historia-02-q10-r472','adult-biologi-05-q09-r472']);
  assert (select count(*) from aa_league.weekly_pool where id in ('adult-geografi-02-q07-r472','adult-historia-02-q10-r472','adult-biologi-05-q09-r472'))=3;
end $$;
update aa_league.weekly_pool p set prompt=v.prompt
from (values
('adult-geografi-02-q07-r472','geografi','Vilken havsvik förbinds med Omanbukten genom Hormuzsundet?',array['Adenviken','Omanbukten','Persiska viken','Suezviken']::text[],'Persiska viken','Persiska viken ansluter till Omanbukten genom Hormuzsundet.'),
('adult-historia-02-q10-r472','historia','Vilket muslimskt rike på Iberiska halvön hade Granada som huvudstad fram till 1492?',array['Emiratet Córdoba','Kungariket Navarra','Emiratet Granada','Kungariket León']::text[],'Emiratet Granada','Det var det sista muslimska riket på Iberiska halvön före 1492.'),
('adult-biologi-05-q09-r472','biologi','Vilket organ omvandlar ammoniak till urea?',array['Lever','Bukspottkörtel','Mjälte','Njure']::text[],'Lever','Ureacykeln gör kväveavfall lättare att utsöndra.')
) as v(id,subject,prompt,options,answer,explanation)
where p.id=v.id and p.subject=v.subject and p.options=v.options and p.answer=v.answer and p.explanation=v.explanation;
