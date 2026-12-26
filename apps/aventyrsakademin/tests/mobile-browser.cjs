// Browser regression. Uses local HTTP and a fresh browser context only.
// Outbound traffic is intercepted: never access production Supabase, auth or storage.
const assert=require('node:assert/strict'),http=require('node:http'),path=require('node:path'),fs=require('node:fs');
const {chromium,webkit}=require('playwright');
const root=path.resolve(__dirname,'..');
const mime={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.json':'application/json; charset=utf-8','.svg':'image/svg+xml'};
const server=http.createServer((req,res)=>{
 const file=path.resolve(root,'.'+new URL(req.url,'http://localhost').pathname.replace(/\/$/,'/index.html'));
 if(!file.startsWith(root+path.sep)||!fs.existsSync(file))return res.writeHead(404).end();
 res.writeHead(200,{'Content-Type':mime[path.extname(file)]||'application/octet-stream'});fs.createReadStream(file).pipe(res);
});
const longName='W'.repeat(28),longReward='Belöning med ett mycket långt namn '.repeat(2);
const fakeSdk=`
const name=${JSON.stringify(longName)},reward=${JSON.stringify(longReward)};
window.supabase={createClient(url,key,opts){
 const league=opts.auth.storageKey.includes('league'),user={id:'synthetic-user',is_anonymous:league},ok=data=>({data,error:null});
 const mode=new URL(location.href).searchParams.get('layout');
 const signedIn=mode==='parent'||mode==='league';
 const profile={id:'profile',label:'Äventyraren med ett mycket långt visningsnamn',grade:3,available:999999,reserved:5,spent:3,earned:1000007};
 const card={id:'reward',title:reward,price:999999,active:true};
 const member={id:'player',name,avatar:'👑',owner:true};
 const questions={id:'q',subject:'historia',prompt:'Vilket alternativ passar bäst in i den här långa frågan?',options:['En kort text','Ett mycket långt men trovärdigt alternativ som måste få radbrytas','Ett annat alternativ','Ett fjärde alternativ']};
 const ws={member:'player',week:'2026-12-21',ends_at:'2026-12-28T00:00:00Z',started:true,expired:false,stale:false,answered:0,score:0,question:questions,last:null,board:[{id:'player',name,avatar:'👑',started:true,answered:0,score:null},{id:'other',name:'En annan spelare',avatar:'🦊',started:true,answered:10,score:9}],previous_board:[]};
 return {auth:{getSession:async()=>ok({session:signedIn?{user}:null}),getUser:async()=>ok({user})},rpc:async(fn)=>{
 if(fn==='aa_wallet_snapshot')return ok({role:'parent',profiles:[profile],devices:[],requests:[{id:'request',profile_id:'profile',title:reward,status:'pending',price:5,created_at:'2026-12-23T12:00:00Z'}],rewards:[card]});
 if(fn==='aa_learning_parent')return ok({enabled:true,reports:[]});
 if(fn==='aa_league')return ok({member,group:'L'.repeat(40),state:{},revision:0,board:[{id:'player',name,avatar:'👑',stars:999999,weekly:3,levels:1,subjects:{}}]});
 if(fn==='aa_weekly_challenge')return ok(ws);
 return {error:{message:'Only synthetic read-only RPCs are supported'}};
 }};
}};`;
async function audit(page,label,selector){
 await page.locator(selector).first().waitFor({state:'visible',timeout:15000});
 const result=await page.evaluate(()=>{
  const vw=document.documentElement.clientWidth;
  const scroll=document.documentElement.scrollWidth;
  const visible=e=>e.getClientRects().length&&getComputedStyle(e).visibility!=='hidden';
  const overflow=[...document.querySelectorAll('button,.btn,input,select,textarea,.league-line,.weekly-line,.shop-card,.zone,.achievement-item')].filter(e=>{
   if(!visible(e))return false;
   const r=e.getBoundingClientRect();return r.left < -1 || r.right > vw+1 || (!e.matches('input,select,textarea') && e.scrollWidth > e.clientWidth+2);
  }).map(e=>[e.id||e.className,e.textContent.trim().slice(0,40)]);
  const short=[...document.querySelectorAll('.answer,.repeat-answers button,.weekly-answer')].filter(e=>visible(e)&&e.getBoundingClientRect().height<55).map(e=>e.className);
  return {vw,scroll,overflow,short};
 });
 assert(result.scroll<=result.vw+1,label+' document overflow '+JSON.stringify(result));
 assert.equal(result.overflow.length,0,label+' element overflow '+JSON.stringify(result));
 assert.equal(result.short.length,0,label+' answer targets '+JSON.stringify(result));
}
(async()=>{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 const origin='http://127.0.0.1:'+server.address().port;
 const browserType=process.env.AA_BROWSER==='webkit'?webkit:chromium;
 const browser=await browserType.launch({headless:true,...(process.env.AA_CHROME?{executablePath:process.env.AA_CHROME}:{}),...(browserType===chromium?{args:['--no-sandbox']}: {})});
 try{
 for(const [width,height] of [[320,568],[375,667],[390,844],[430,932],[667,375],[768,1024],[1280,800]]){
  const context=await browser.newContext({viewport:{width,height},serviceWorkers:'block',hasTouch:width<768,isMobile:width<768});
  await context.route('**/*',route=>{
   if(route.request().url().startsWith(origin+'/'))return route.continue();
   if(route.request().url().startsWith('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@'))return route.fulfill({contentType:'text/javascript',body:fakeSdk});
   return route.abort();
  });
  const page=await context.newPage();
  try{
   await page.goto(origin+'/');
   await audit(page,width+' child math','#answers .answer');
   assert.equal(await page.locator('.aa-bottom').isVisible(),true);
   assert.equal(await page.locator('.aa-bottom [data-aa-family]').getAttribute('href'),'./family.html?profile=9');
   assert.equal(await page.locator('.aa-bottom').evaluate(e=>getComputedStyle(e).position),'fixed');
   assert.equal(await page.locator('.academy-primary').getAttribute('href'),'#learningContent');
   await page.locator('#gameWorldNav').click();
   assert.equal(await page.locator('#millionaireLink').getAttribute('href'),'./millionaire.html?profile=9');
   assert.equal(await page.locator('#gameWorld #millionaireLink').count(),1);
   await page.locator('#gameWorld .academy-back').click();
   await page.locator('#mathNotes').fill('123 + 456 = 579');
   assert.equal(await page.locator('#mathNotes').inputValue(),'123 + 456 = 579');
   await page.locator('#answers .answer').last().click();
   await page.locator('#next').click();
   assert.equal(await page.locator('#mathNotes').inputValue(),'');
   await page.locator('[data-profile="11"]').click();
   assert.equal(await page.locator('#millionaireLink').getAttribute('href'),'./millionaire.html?profile=11');
   await page.waitForFunction(()=>document.querySelector('.aa-bottom [data-aa-family]').getAttribute('href')==='./family.html?profile=11');
   await page.locator('[data-subject="tyska"]').click();
   await audit(page,width+' German practice','#answers .answer');
   await page.goto(origin+'/?mode=adult');
   await audit(page,width+' adult solo','#answers .answer');
   assert.equal(await page.locator('#walletNav').isVisible(),false);
   assert.equal(await page.locator('#gameWorld #leagueLink').isVisible(),true);
   await page.goto(origin+'/?mode=adult&league=1');
   await audit(page,width+' league signup','#leagueCreate');
   await page.goto(origin+'/?mode=adult&league=1&layout=league');
   await audit(page,width+' league standings','#leagueBoard .league-line');
   assert.equal(await page.locator('#leagueGameWorld #weeklyCard').isVisible(),true);
   assert.equal(await page.locator('#leagueGameWorld a[href="./millionaire.html?league=1"]').isVisible(),true);
   assert.equal(await page.locator('#leagueGameWorld a[href="./duel.html"]').isVisible(),true);
   await page.locator('#weeklyStart').click();
   await audit(page,width+' weekly question','.weekly-answer');
   await page.goto(origin+'/spargris-konto.html');
   await audit(page,width+' parent login','#email');
   assert.equal(await page.locator('.aa-signed-out').isVisible(),true);
   await page.locator('.aa-signed-out a[href="#pairing"]').click();
   assert.equal(await page.locator('#pair-code').isVisible(),true);
   await page.goto(origin+'/spargris-konto.html?layout=parent');
   await audit(page,width+' rewards','#parent-rewards .shop-card');
   assert.equal(await page.locator('.aa-parent-links').isVisible(),true);
   assert.equal(await page.locator('#parent').evaluate(e=>!!(e.compareDocumentPosition(document.getElementById('parent-shop'))&Node.DOCUMENT_POSITION_FOLLOWING)),true);
   await audit(page,width+' learning overview','#learning-results .learn-card');
   await page.goto(origin+'/spargris-test.html');
   await audit(page,width+' test lab','#login');
   console.log('Browser layouts passed:',width+'×'+height);
  }finally{await context.close()}
 }

 // End-to-end recovery: a real child page completes a diagnosis before a
 // delayed server snapshot arrives. All accounts and RPCs are synthetic.
 const context=await browser.newContext({viewport:{width:390,height:844},serviceWorkers:'block',hasTouch:true,isMobile:true});
 const uid='11111111-1111-4111-8111-111111111111';
 const fakeWalletSdk=String.raw`
 window.supabase={createClient(){
  const user={id:'11111111-1111-4111-8111-111111111111',is_anonymous:true},ok=data=>({data,error:null});
  return {auth:{getSession:async()=>ok({session:{user}}),getUser:async()=>ok({user})},rpc:async(fn,args)=>{
   if(fn==='aa_wallet_snapshot'){
    while(!window.allowWalletSnapshot)await new Promise(r=>setTimeout(r,25));
    const paid=Number(localStorage.getItem('mock-wallet-paid')||0);
    return ok({role:'child',profiles:[{id:'33333333-3333-4333-8333-333333333333',local_key:'11',grade:5,earned:paid,available:paid,reserved:0,spent:0}],paired_at:new Date(Date.now()-86400000).toISOString()});
   }
   if(fn==='aa_claim_diagnostic'){
    const n=Number(localStorage.getItem('mock-wallet-calls')||0);localStorage.setItem('mock-wallet-calls',String(n+1));localStorage.setItem('mock-wallet-proof',JSON.stringify(args));
    if(localStorage.getItem('mock-wallet-paid'))return ok({status:'already_credited',correct:5,stars:0});
    localStorage.setItem('mock-wallet-paid','5');return ok({status:'credited',correct:5,stars:5});
   }
   return {error:{code:'22023',message:'Unrelated synthetic RPC'}};
  }};
 }};
`;
 await context.addInitScript(({uid})=>{
  localStorage.setItem('aventyrsakademin-wallet-auth-v1',JSON.stringify({user:{id:uid,is_anonymous:true}}));
  window.allowWalletSnapshot=localStorage.getItem('mock-wallet-release')==='yes';
 },{uid});
 await context.route('**/*',route=>{
  if(route.request().url().startsWith(origin+'/'))return route.continue();
  if(route.request().url().startsWith('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@'))return route.fulfill({contentType:'text/javascript',body:fakeWalletSdk});
  return route.abort();
 });
 const walletPage=await context.newPage();
 try{
  await walletPage.goto(origin+'/');await walletPage.locator('#answers .answer').first().waitFor();
  await walletPage.evaluate(()=>{
   data.active='11';data.subject='tyska';const p=progress();p.blockIndex=4;p.questionIndex=0;p.questionSet=null;
   renderAll();showQuestion();p.questionIndex=6;showQuestion();startDiagnostic();
  });
  for(let i=0;i<5;i++){
   const correct=await walletPage.evaluate(()=>currentQuestion.correctIndex);
   await walletPage.locator('[data-diag="'+correct+'"]').click();await walletPage.locator('#next').click();
  }
  assert.match(await walletPage.locator('#question').textContent(),/Godkänt! 5\/5/);
  assert.equal(await walletPage.evaluate(()=>localStorage.getItem('mock-wallet-calls')),null);
  const learned=await walletPage.evaluate(()=>JSON.parse(localStorage.getItem('aventyrsakademin-block-v1')).profiles['11']);
  await walletPage.evaluate(()=>{localStorage.setItem('mock-wallet-release','yes');window.allowWalletSnapshot=true;});
  await walletPage.waitForFunction(()=>document.querySelector('#walletAmount')?.textContent==='⭐ 5');
  const sent=await walletPage.evaluate(()=>JSON.parse(localStorage.getItem('mock-wallet-proof')));
  assert.equal(sent.p_subject,'tyska');assert.equal(sent.p_checkpoint,'tyska-block-5');assert.equal(sent.p_revision,'2.46');assert.equal(sent.p_answers.length,5);
  assert.deepEqual(await walletPage.evaluate(()=>JSON.parse(localStorage.getItem('aventyrsakademin-block-v1')).profiles['11']),learned);
  await walletPage.reload();await walletPage.waitForFunction(()=>document.querySelector('#walletAmount')?.textContent==='⭐ 5');
  await walletPage.evaluate(()=>wallet.sync());
  assert.equal(await walletPage.evaluate(()=>localStorage.getItem('mock-wallet-calls')),'1');
  console.log('Browser wallet recovery passed: delayed binding, actual German diagnosis, 5 confirmed stars, reload and retry, unchanged learning progress.');
 }finally{await context.close()}

 }finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1}).finally(()=>server.close());
