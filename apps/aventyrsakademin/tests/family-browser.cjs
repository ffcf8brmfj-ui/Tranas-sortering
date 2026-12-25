const assert=require('node:assert/strict'),http=require('node:http'),path=require('node:path'),fs=require('node:fs');
const {chromium,webkit}=require('playwright');
const root=path.resolve(__dirname,'..'),mime={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8'};
const server=http.createServer((req,res)=>{const file=path.resolve(root,'.'+new URL(req.url,'http://localhost').pathname);if(!file.startsWith(root+path.sep)||!fs.existsSync(file))return res.writeHead(404).end();res.writeHead(200,{'Content-Type':mime[path.extname(file)]||'application/octet-stream'});fs.createReadStream(file).pipe(res)});
const uid='11111111-1111-4111-8111-111111111111';
const mock=String.raw`
window.supabase={createClient(url,key,opts){
 const u={id:'11111111-1111-4111-8111-111111111111'},ok=data=>({data,error:null});
 const role=localStorage.getItem('mock-family-role')||'child',get=k=>JSON.parse(localStorage.getItem('mock-family-'+k)||'null'),set=(k,v)=>localStorage.setItem('mock-family-'+k,JSON.stringify(v));
 const q={token:'33333333-3333-4333-8333-333333333333',subject:'matte',prompt:'Vilket alternativ passar bäst i den här långa frågan?',options:['Ett mycket långt svarsalternativ som behöver radbrytas korrekt också på en liten telefon','Alternativ två','Alternativ tre','Alternativ fyra']};
 const grade=role==='child'?3:20;
 const configured=()=>role==='parent'?!!get('configured'):true,connected=()=>role==='adult'?!!get('joined'):true;
 function snapshot(){
  if(!connected())return {role,grade,connected:false};
  if(!configured())return {role,grade,connected:true,configured:false};
  const points=get('points')||0,enabled=get('enabled')!==false;
  return {role,grade,label:'Äventyraren med ett mycket långt visningsnamn',connected:true,configured:true,enabled,week:{week:'2026-12-21',goal:5,points,reward:'En trevlig gemensam aktivitet tillsammans',bonus:false,celebrated:!!get('celebrated')},my_points:points,
   question:enabled&&get('pending')?q:null,feedback:enabled&&get('answered')?{token:q.token,prompt:q.prompt,answer:q.options[0],selected:q.options[0],correct:true,explanation:'En tydlig och pedagogisk förklaring.'}:null,
   history:[{week:'2026-12-14',goal:10,points:30,reward:'Tidigare aktivitet',bonus:true,celebrated:true}],...(role==='parent'?{settings:get('settings')||{goal:5,reward:'Familjeaktivitet',bonus:false},adults:[]}:{} )};
 }
 return {auth:{getSession:async()=>ok({session:{user:u}}),getUser:async()=>ok({user:u})},rpc:async(fn,args)=>{
 if(fn!=='aa_family_mission')throw Error('wrong RPC');
 const a=args.p_action,p=args.p_payload;
 if(a==='configure'){set('settings',p);set('configured',true)}
 if(a==='join'){if(p.code!=='abc')throw Error('bad code');set('joined',true)}
 if(a==='next'){set('pending',true);set('answered',false)}
 if(a==='answer'){if(!get('pending'))throw Error('repeat');set('pending',false);set('answered',true);set('points',(get('points')||0)+1);if(!get('lost')){set('lost',true);throw Error('response lost')}}
 if(a==='pause')set('enabled',false);if(a==='resume')set('enabled',true);
 if(a==='celebrate')set('celebrated',true);
 return ok({...snapshot(),...(a==='invite'?{invite_code:'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'}:{})});
 }};
}};
`;
(async()=>{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));const origin='http://127.0.0.1:'+server.address().port;
 const type=process.env.AA_BROWSER==='webkit'?webkit:chromium,browser=await type.launch({headless:true,...(process.env.AA_CHROME?{executablePath:process.env.AA_CHROME}:{}),...(type===chromium?{args:['--no-sandbox']}:{})});
 async function makeCtx(width,height,role,session=true){
  const c=await browser.newContext({viewport:{width,height},hasTouch:width<768,isMobile:width<768,serviceWorkers:'block'});
  if(session)await c.addInitScript(({uid,role})=>{localStorage.setItem(role==='adult'?'aventyrsakademin-league-auth-v1':'aventyrsakademin-wallet-auth-v1',JSON.stringify({user:{id:uid}}));localStorage.setItem('mock-family-role',role)},{uid,role});
  await c.route('**/*',route=>route.request().url().startsWith(origin+'/')?route.continue():route.request().url().startsWith('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@')?route.fulfill({contentType:'text/javascript',body:mock}):route.abort());
  return c;
 }
 async function layout(page){const l=await page.evaluate(()=>({w:document.documentElement.clientWidth,scroll:document.documentElement.scrollWidth,bad:[...document.querySelectorAll('button')].filter(e=>e.getClientRects().length&&(e.getBoundingClientRect().height<44||e.scrollWidth>e.clientWidth+2)).map(e=>e.textContent),short:[...document.querySelectorAll('.answer')].filter(e=>e.getBoundingClientRect().height<56).length}));assert(l.scroll<=l.w+1,JSON.stringify(l));assert.equal(l.bad.length,0,JSON.stringify(l));assert.equal(l.short,0)}
 try{
  for(const [w,h] of [[320,568],[375,667],[390,844],[430,932],[667,375],[768,1024],[1280,800]]){
   const c=await makeCtx(w,h,'child');try{const p=await c.newPage();await p.goto(origin+'/family.html?profile=9');await p.locator('#next').click();await p.locator('.answer').first().waitFor();await layout(p);assert.equal(await p.locator('.answer').count(),4);await p.locator('.answer').first().click();await p.getByText('Ingen säker bekräftelse', {exact:false}).waitFor();assert(await p.locator('.answer').first().isDisabled());await p.locator('#refresh').click();await p.getByText('Rätt! +1 familjepoäng').waitFor();assert.equal(await p.locator('#points').innerText(),'1');await p.reload();await p.getByText('Rätt! +1 familjepoäng').waitFor();assert.equal(await p.locator('#points').innerText(),'1');await p.getByText('🥇 300 %').waitFor();await layout(p);console.log('PASS family browser',w+'×'+h)}finally{await c.close()}
  }
  let c=await makeCtx(320,568,'parent');try{const p=await c.newPage();await p.goto(origin+'/family.html?parent=1');await p.locator('#saveSettings').waitFor();assert(!(await p.locator('#bonusInput').isChecked()));await p.locator('#goalInput').fill('5');await p.locator('#saveSettings').click();await p.getByText('Veckans gemensamma mål').waitFor();await p.locator('#invite').click();await p.getByText('Kod: aaaaaaaa',{exact:false}).waitFor();await p.locator('#pause').click();await p.getByText('Familjeuppdraget är pausat.').waitFor();assert(!(await p.locator('#playPanel').isVisible()));await p.locator('#pause').click();await p.locator('#next').waitFor();await layout(p);console.log('PASS parent opt-in, settings, invitations, pause/resume')}finally{await c.close()}
  c=await makeCtx(375,667,'adult');try{const p=await c.newPage();await p.goto(origin+'/family.html?league=1');await p.locator('#code').fill('abc');await p.getByRole('button',{name:'Anslut till familjen'}).click();await p.locator('#next').waitFor();assert(!(await p.locator('#settingsPanel').isVisible()));console.log('PASS adult link, no parent controls')}finally{await c.close()}
  c=await makeCtx(375,667,'child');try{const p=await c.newPage();await p.goto(origin+'/family.html?profile=11');await p.getByText('Den valda spelprofilen är inte kopplad',{exact:false}).waitFor();assert(!(await p.locator('#dashboard').isVisible()));assert.equal(await p.locator('#points').innerText(),'');console.log('PASS family profile mismatch clears private state')}finally{await c.close()}
  c=await makeCtx(375,667,'child',false);try{const p=await c.newPage();await p.goto(origin+'/family.html');await p.getByText('Logga in för att delta').waitFor();assert(!(await p.locator('#dashboard').isVisible()));console.log('PASS unauthenticated page')}finally{await c.close()}
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1}).finally(()=>server.close());
