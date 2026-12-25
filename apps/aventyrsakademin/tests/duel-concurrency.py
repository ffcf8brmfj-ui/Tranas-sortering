"""Concurrent transactions against ONLY disposable aa_duel_ci PostgreSQL."""
import concurrent.futures, json, os, subprocess, uuid
assert os.environ.get('AA_DUEL_ISOLATED_TEST')=='1' and os.environ.get('PGDATABASE')=='aa_duel_ci'
def run(sql,allow=False):
    p=subprocess.run(['psql','-X','-v','ON_ERROR_STOP=1','-At','-q'],input=sql,text=True,capture_output=True)
    if p.returncode and not allow: raise AssertionError(p.stderr)
    return p
def uid():return str(uuid.uuid4())
def quote(s):return "'"+s.replace("'","''")+"'"
def call(i,action,payload,allow=False):
    claims={'sub':users[i],'session_id':sessions[i],'is_anonymous':True,'role':'authenticated'}
    p=run('begin; set local role authenticated; select set_config(\'request.jwt.claims\','+quote(json.dumps(claims))+',true); select public.aa_duel('+quote(action)+','+quote(json.dumps({'member':members[i],**payload}))+'::jsonb); commit;',allow)
    if p.returncode:return None,p.stderr
    return json.loads(p.stdout.strip().splitlines()[-1]),None
group=uid();members=[uid() for _ in range(3)];users=[uid() for _ in range(3)];sessions=[uid() for _ in range(3)]
sql=f"insert into aa_league.groups(id,name,invite_hash) values('{group}','Concurrency CI',sha256(convert_to('{group}','UTF8')));"
for i in range(3):
    sql+=f"insert into auth.users values('{users[i]}',true);insert into auth.sessions(id,user_id) values('{sessions[i]}','{users[i]}');insert into aa_league.members(id,group_id,name,avatar,access_hash) values('{members[i]}','{group}','Test {i}','🦉',sha256(convert_to('{members[i]}','UTF8')));insert into aa_league.devices values('{users[i]}','{members[i]}');"
run(sql)
invites=[call(0,'invite',{'opponent':members[i],'request':uid()})[0]['match']['id'] for i in [1,2]]
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    rs=list(pool.map(lambda i:call(i+1,'accept',{'match':invites[i]},True),range(2)))
assert sum(x[0] is not None for x in rs)==1,rs
winner_idx=next(i+1 for i,x in enumerate(rs) if x[0] is not None)
mid=invites[winner_idx-1]
assert run(f"select count(*) from aa_league.duel_slots where match_id='{mid}'").stdout.strip()=='2'
questions=json.loads(run(f"select jsonb_agg(to_jsonb(q) order by position) from aa_league.duel_questions q where match_id='{mid}'").stdout)
assert len(questions)==10
def payload(q,correct=True):return {'match':mid,'position':q['position'],'question':q['question_id'],'selected':q['answer'] if correct else next(x for x in q['options'] if x!=q['answer']),'request':uid()}
for i in [0,winner_idx]:
    for q in questions[:9]:call(i,'answer',payload(q,i==0))
last=[payload(questions[-1],i==0) for i in [0,winner_idx]]
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    ret=list(pool.map(lambda k:call([0,winner_idx][k],'answer',last[k]),range(2)))
assert any(x[0]['match']['state']=='complete' for x in ret),ret
assert run(f"select count(*) from aa_league.duel_rating_receipts where match_id='{mid}'").stdout.strip()=='1'
assert run(f"select count(*) from aa_league.duel_slots where match_id='{mid}'").stdout.strip()=='0'
assert run(f"select sum(rating)||':'||sum(played)||':'||sum(wins) from aa_league.duel_ratings where member_id in('{members[0]}','{members[winner_idx]}')").stdout.strip()=='2000:2:1'
for k,i in enumerate([0,winner_idx]):assert call(i,'answer',last[k])[0]['match']['state']=='complete'
assert run(f"select count(*) from aa_league.duel_rating_receipts where match_id='{mid}'").stdout.strip()=='1'
print('PASS concurrent accept race, concurrent final answers, exactly one rating receipt and retry')
