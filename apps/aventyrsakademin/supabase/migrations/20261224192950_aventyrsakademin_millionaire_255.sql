-- 2.55: add only new adult questions. Preserve old IDs and all records.
do $$begin assert (select count(*) from aa_league.millionaire_catalog)=1588; end$$;
insert into aa_league.millionaire_catalog(id,subject,tier,answer,options) values
('mil-255-matte-4-01','matte',4,'12 cm',array['12 cm','10 cm','15 cm','13 cm']::text[]),
('mil-255-matte-4-02','matte',4,'2 timmar',array['2 timmar','4,5 timmar','1,5 timmar','3 timmar']::text[]),
('mil-255-matte-5-01','matte',5,'17',array['17','12','23','27']::text[]),
('mil-255-matte-5-02','matte',5,'12π cm²',array['12π cm²','24π cm²','18π cm²','8π cm²']::text[]),
('mil-255-logik-4-01','logik',4,'Pennan',array['Pennan','Nyckeln','Boken','Det går inte att avgöra']::text[]),
('mil-255-logik-4-02','logik',4,'Inga N är P',array['Inga N är P','Alla P är N','Alla M är N','Några N är P']::text[]),
('mil-255-logik-5-01','logik',5,'12',array['12','8','16','18']::text[]),
('mil-255-logik-5-02','logik',5,'72',array['72','80','64','90']::text[]),
('mil-255-engelska-4-01','engelska',4,'corroborated',array['corroborated','contradicted','confounded','concealed']::text[]),
('mil-255-engelska-4-02','engelska',4,'To follow the letter of the law',array['To follow the letter of the law','To bend the rules','To turn a blind eye','To make an exception']::text[]),
('mil-255-engelska-5-01','engelska',5,'would have left',array['would have left','would leave','will have left','had left']::text[]),
('mil-255-engelska-5-02','engelska',5,'equivocal',array['equivocal','unequivocal','emphatic','categorical']::text[]),
('mil-255-allmanbildning-4-01','allmanbildning',4,'Jerusalem',array['Jerusalem','Giftas','Doktor Glas','Hemsöborna']::text[]),
('mil-255-allmanbildning-4-02','allmanbildning',4,'Dramatisk ironi',array['Dramatisk ironi','Allitteration','Inre monolog','Metonymi']::text[]),
('mil-255-allmanbildning-5-01','allmanbildning',5,'Virginia Woolf',array['Virginia Woolf','E. M. Forster','Katherine Mansfield','Doris Lessing']::text[]),
('mil-255-allmanbildning-5-02','allmanbildning',5,'Sfumato',array['Sfumato','Impasto','Grisaille','Pointillism']::text[]),
('mil-255-geografi-4-01','geografi',4,'Turkiet',array['Turkiet','Bulgarien','Georgien','Grekland']::text[]),
('mil-255-geografi-4-02','geografi',4,'Donau',array['Donau','Rhône','Dnepr','Vistula']::text[]),
('mil-255-geografi-5-01','geografi',5,'Malackasundet',array['Malackasundet','Sundasundet','Lomboksundet','Makassarsundet']::text[]),
('mil-255-geografi-5-02','geografi',5,'Den bevarar lokala vinklar',array['Den bevarar lokala vinklar','Den bevarar alla ytors storlek','Den bevarar avstånd i alla riktningar','Den gör alla storcirklar räta']::text[]),
('mil-255-historia-4-01','historia',4,'Gustav IV Adolf',array['Gustav IV Adolf','Karl XIII','Karl XIV Johan','Gustav II Adolf']::text[]),
('mil-255-historia-4-02','historia',4,'1776',array['1776','1783','1789','1773']::text[]),
('mil-255-historia-5-01','historia',5,'Ming',array['Ming','Yuan','Qing','Song']::text[]),
('mil-255-historia-5-02','historia',5,'Westfaliska freden',array['Westfaliska freden','Freden i Augsburg','Freden i Nijmegen','Freden i Rijswijk']::text[]),
('mil-255-fysik-4-01','fysik',4,'2 Ω',array['2 Ω','9 Ω','4,5 Ω','3 Ω']::text[]),
('mil-255-fysik-4-02','fysik',4,'2 m/s',array['2 m/s','0,32 m/s','0,5 m/s','3,2 m/s']::text[]),
('mil-255-fysik-5-01','fysik',5,'60 V',array['60 V','960 V','120 V','90 V']::text[]),
('mil-255-fysik-5-02','fysik',5,'120 kPa',array['120 kPa','333 kPa','80 kPa','150 kPa']::text[]),
('mil-255-kemi-4-01','kemi',4,'+1',array['+1','−1','+2','−2']::text[]),
('mil-255-kemi-4-02','kemi',4,'NaNO₃',array['NaNO₃','NaCl','MgO','KBr']::text[]),
('mil-255-kemi-5-01','kemi',5,'Tetraedrisk',array['Tetraedrisk','Kvadratplan','Trigonalplan','Linjär']::text[]),
('mil-255-kemi-5-02','kemi',5,'Mot produktsidan',array['Mot produktsidan','Mot reaktantsidan','Den förskjuts inte','Mot den sida med flest gasmolekyler oberoende av reaktionen']::text[]),
('mil-255-biologi-4-01','biologi',4,'Golgiapparaten',array['Golgiapparaten','Centriolen','Cellkärnan','Peroxisomen']::text[]),
('mil-255-biologi-4-02','biologi',4,'Lungvener',array['Lungvener','Lungartärer','Kransartärer','Hålvenen']::text[]),
('mil-255-biologi-5-01','biologi',5,'50 %',array['50 %','25 %','75 %','100 %']::text[]),
('mil-255-biologi-5-02','biologi',5,'Konvergent evolution',array['Konvergent evolution','Genetisk drift','Allopatrisk artbildning','Divergent evolution']::text[]),
('mil-255-samhallskunskap-4-01','samhallskunskap',4,'Relativ majoritet men inte absolut majoritet',array['Relativ majoritet men inte absolut majoritet','Absolut majoritet','Kvalificerad två tredjedels majoritet','Enhällighet']::text[]),
('mil-255-samhallskunskap-4-02','samhallskunskap',4,'Det minskar',array['Det minskar','Det ökar','Det är oförändrat','Det fördubblas']::text[]),
('mil-255-samhallskunskap-5-01','samhallskunskap',5,'Alternativkostnad',array['Alternativkostnad','Marginalintäkt','Sunk cost','Transaktionskostnad']::text[]),
('mil-255-samhallskunskap-5-02','samhallskunskap',5,'Informationsasymmetri',array['Informationsasymmetri','Priselasticitet','Komparativ fördel','Samhällsekonomiskt överskott']::text[]);
do $$begin
 assert (select count(*) from aa_league.millionaire_catalog)=1628;
 assert (select count(*) from aa_league.questions)=1778;
 assert (select count(*) from aa_league.weekly_pool)=1778;
 assert not exists(select subject,tier from aa_league.millionaire_catalog where id like 'mil-255-%' group by subject,tier having count(*)<>2);
end$$;
