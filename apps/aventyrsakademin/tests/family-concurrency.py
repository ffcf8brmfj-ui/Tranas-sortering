"""Only disposable CI PostgreSQL: race on issue, answer, and invite redemption."""
import concurrent.futures,json,os,subprocess,uuid
assert os.environ.get('AA_DUEL_ISOLATED_TEST')=='1' and os.environ.get('PGDATABASE')=='aa_duel_ci'
def run(sql,allow=False):
    p=subprocess.run(['psql','-X','-v','ON_ERROR_STOP=1','-At','-q'],input=sql,text=True,capture_output=True)
    if p.returncode and not allow:raise AssertionError(p.stderr)
    return p
def uid():return str(uuid.uuid4())
def quote(s):return "'"+s.replace("'","''")+"'"
users=[uid() for _ in range(5)];sessions=[uid() for _ in users];family=uid();profile=uid();group=uid();members=[uid(),uid()]
sql=''
for i,u in enumerate(users):
    sql+=f"insert into auth.users(id,is_anonymous) values('{u}',{str(i!=0).lower()});insert into auth.sessions(id,user_id) values('{sessions[i]}','{u}');"
sql+=f"insert into aa_private.aa_families(id,owner_id,test_mode) values('{family}','{users[0]}',false);insert into aa_private.aa_profiles(id,family_id,local_key,grade,label) values('{profile}','{family}','9',3,'Concurrent child');"
for u in users[1:3]:sql+=f"insert into aa_private.aa_devices(user_id,profile_id) values('{u}','{profile}');"
sql+=f"insert into aa_league.groups(id,name,invite_hash) values('{group}','Concurrent family',sha256(convert_to('{group}','UTF8')));"
for i,m in enumerate(members):
    sql+=f"insert into aa_league.members(id,group_id,name,avatar,access_hash) values('{m}','{group}','Concurrent adult {i}','🦉',sha256(convert_to('{m}','UTF8')));insert into aa_league.devices(uid,member_id) values('{users[i+3]}','{m}');"
run(sql)
def call(i,a,payload=None,allow=False):
    claims={'sub':users[i],'session_id':sessions[i],'is_anonymous':i!=0,'role':'authenticated'}
    p=run('begin; set local role authenticated; select set_config(\'request.jwt.claims\','+quote(json.dumps(claims))+',true);select public.aa_family_mission('+quote(a)+','+quote(json.dumps(payload or {}))+'::jsonb);commit;',allow)
    if p.returncode:return None,p.stderr
    return json.loads(p.stdout.strip().splitlines()[-1]),None
call(0,'configure',{'goal':5,'reward':'','bonus':False})
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    rs=list(pool.map(lambda i:call(i,'next')[0],(1,2)))
assert rs[0]['question']==rs[1]['question']
token=rs[0]['question']['token']
choice=run(f"select answer from aa_private.fm_questions where token='{token}'").stdout.strip()
payload={'token':token,'selected':choice}
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    rs=list(pool.map(lambda i:call(i,'answer',payload)[0],(1,2)))
assert [x['week']['points'] for x in rs]==[1,1]
p=call(0,'next')[0]['question']['token'];c=call(1,'next')[0]['question']['token']
payloads=[{'token':t,'selected':run(f"select answer from aa_private.fm_questions where token='{t}'").stdout.strip()} for t in (p,c)]
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    rs=list(pool.map(lambda i:call(i,'answer',payloads[i])[0],(0,1)))
assert max(x['week']['points'] for x in rs)==3
assert run(f"select points from aa_private.fm_weeks where family_id='{family}'").stdout.strip()=='3'
code=call(0,'invite')[0]['invite_code']
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    rs=list(pool.map(lambda i:call(i,'join',{'code':code},True),(3,4)))
assert sum(x[0] is not None for x in rs)==1,rs
assert run(f"select count(*) from aa_private.fm_adults where family_id='{family}'").stdout.strip()=='1'
print('PASS simultaneous next, duplicate answer, concurrent family contributions, one-use invitation race')
