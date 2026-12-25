// Real browser layouts and synthetic delayed/failed RPCs; no production network/user data.
const assert=require('node:assert/strict'),http=require('node:http'),path=require('node:path'),fs=require('node:fs');
const {chromium,webkit}=require('playwright');
const root=path.resolve(__dirname,'..'),mime={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.json':'application/json; charset=utf-8'};
const server=http.createServer((req,res)=>{const file=path.resolve(root,'.'+new URL(req.url,'http://localhost').pathname);if(!file.startsWith(root+path.sep)||!fs.existsSync(file))return res.writeHead(404).end();res.writeHead(200,{'Content-Type':mime[path.extname(file)]||'application/octet-stream'});fs.createReadStream(file).pipe(res)});
const uid='11111111-1111-4111-8111-111111111111',opp='22222222-2222-4222-8222-222222222222',mid='33333333-3333-4333-8333-333333333333';
const fakeSdk=String.raw`
window.supabase={createClient(){
 const me='11111111-1111-4111-8111-111111111111',other='22222222-2222-4222-8222-222222222222',match='33333333-3333-4333-8333-333333333333',user={id:me,is_anonymous:true};
 const b=[{id:me,name:'En spelare med långt namn',avatar:'🦉',rating:1000,played:0,wins:0,place:1,division:'Silver',busy:false},{id:other,name:'WWWWWWWWWWWWWWWWWWWWWWWWWWWW',avatar:'🐉',rating:1000,played:0,wins:0,place:1,division:'Silver',busy:false}];
 const ok=data=>({data,error:null});
 function snap(){const state=localStorage.getItem('mock-duel-state')||'invited',n=Number(localStorage.getItem('mock-duel-n')||0);const q={position:n+1,id:'duel-question'+(n+1),subject:'matte',tier:1,prompt:'Vilket alternativ är korrekt i den här lite längre frågan som måste få plats på en liten skärm?',options:['Ett mycket långt svarsalternativ som behöver kunna radbrytas korrekt på alla telefoner','Alternativ två','Alternativ tre','Alternativ fyra']};return {member:me,me:b[0],group:'En privat liga',server_time:new Date().toISOString(),active:state==='active'?match:null,board:b,matches:[{id:match,other_id:other,other_name:b[1].name,other_avatar:b[1].avatar,state,open:true,incoming:true,deadline:new Date(Date.now()+3600000).toISOString()}],match:{id:match,state,incoming:true,other:{id:other,name:b[1].name,avatar:b[1].avatar},deadline:new Date(Date.now()+3600000).toISOString(),my_answered:n,their_answered:0,question:state==='active'?q:null,scores:null,results:null,rating:null}}}
 return {auth:{getSession:async()=>ok({session:{user}}),getUser:async()=>ok({user})},rpc:async(fn,args)=>{if(fn!=='aa_duel')return {error:{code:'22023'}};if(args.p_action==='accept')localStorage.setItem('mock-duel-state','active');if(args.p_action==='answer'){const n=Number(localStorage.getItem('mock-duel-n')||0);if(args.p_payload.position!==n+1)throw Error('wrong index');localStorage.setItem('mock-duel-n',String(n+1));if(n===0)throw Error('lost response')}return ok(snap())}};
}};
`;
(async()=>{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));const origin='http://127.0.0.1:'+server.address().port;
 const type=process.env.AA_BROWSER==='webkit'?webkit:chromium,browser=await type.launch({headless:true,...(process.env.AA_CHROME?{executablePath:process.env.AA_CHROME}:{}),...(type===chromium?{args:['--no-sandbox']}:{})});
 try{
 for(const [width,height] of [[320,568],[375,667],[390,844],[430,932],[667,375],[768,1024],[1280,800]]){
  const c=await browser.newContext({viewport:{width,height},hasTouch:width<768,isMobile:width<768,serviceWorkers:'block'});
  try{
   await c.addInitScript(uid=>localStorage.setItem('aventyrsakademin-league-auth-v1',JSON.stringify({user:{id:uid,is_anonymous:true}})),uid);
   await c.route('**/*',route=>route.request().url().startsWith(origin+'/')?route.continue():route.request().url().startsWith('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@')?route.fulfill({contentType:'text/javascript',body:fakeSdk}):route.abort());
   const page=await c.newPage();await page.goto(origin+'/duel.html');await page.getByRole('button',{name:'Acceptera'}).click();await page.locator('.answer').first().waitFor();
   assert.equal(await page.locator('.answer').count(),4);
   const layout=await page.evaluate(()=>({w:document.documentElement.clientWidth,scroll:document.documentElement.scrollWidth,bad:[...document.querySelectorAll('button')].filter(e=>e.getClientRects().length&&(e.getBoundingClientRect().height<44||e.scrollWidth>e.clientWidth+2)).map(e=>e.textContent),short:[...document.querySelectorAll('.answer')].filter(e=>e.getBoundingClientRect().height<56).length}));
   assert(layout.scroll<=layout.w+1,JSON.stringify(layout));assert.equal(layout.bad.length,0,JSON.stringify(layout));assert.equal(layout.short,0);
   await page.locator('.answer').first().click();await page.getByText('Ingen säker bekräftelse', {exact:false}).waitFor();assert(await page.locator('.answer').first().isDisabled());
   await page.locator('#refresh').click();await page.getByText('Fråga 2 av 10',{exact:false}).waitFor();assert(!(await page.locator('.answer').first().isDisabled()));
   await page.reload();await page.getByText('Fråga 2 av 10',{exact:false}).waitFor();assert.equal(await page.evaluate(()=>localStorage.getItem('mock-duel-n')),'1');
   console.log('PASS duel browser',width+'×'+height);
  }finally{await c.close()}
 }
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1}).finally(()=>server.close());
