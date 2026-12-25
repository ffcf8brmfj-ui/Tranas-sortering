do $audit$
begin
 if (select count(*) from aa_league.duel_catalog)<>1628 then raise exception 'Duellkatalog saknas';end if;
 if exists(select 1 from aa_league.duel_catalog d left join aa_league.millionaire_catalog m on m.id=d.source_id
   where m.id is null or m.subject<>d.subject or m.tier<>d.tier or m.answer<>d.answer or m.options<>d.options)
 then raise exception 'Duellkälla avviker från granskad vuxenkatalog';end if;
 if (select count(*) from (select subject,tier from aa_league.duel_catalog group by subject,tier having count(distinct family_key)>=4) x)<>50
  or (select count(distinct family_key) from aa_league.duel_catalog where tier=5)<100 then raise exception 'Otillräcklig frågepool';end if;
end $audit$;
