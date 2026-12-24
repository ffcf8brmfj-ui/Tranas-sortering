'use strict';
const fs=require('node:fs'),path=require('node:path'),http=require('node:http'),assert=require('node:assert/strict');
const {chromium}=require('playwright');
const root=path.resolve(__dirname,'..');
const server=http.createServer((req,res)=>{const u=new URL(req.url,'http://localhost');let name=u.pathname==='/'?'index.html':u.pathname.slice(1);const f=path.resolve(root,name);if(!f.startsWith(root+path.sep)||!fs.existsSync(f)){res.writeHead(404);return res.end()}res.setHeader('content-type',({'html':'text/html; charset=utf-8','css':'text/css','js':'text/javascript','json':'application/json','svg':'image/svg+xml'})[name.split('.').at(-1)]||'text/plain');res.end(fs.readFileSync(f))});
(async()=>{
 await new Promise(ok=>server.listen(0,'127.0.0.1',ok));const url='http://127.0.0.1:'+server.address().port;
 const browser=await chromium.launch({executablePath:process.env.AA_CHROME||undefined,args:['--no-sandbox']});
 try{
 for(const width of [320,375,430,768]){
  const context=await browser.newContext({viewport:{width,height:760},serviceWorkers:'allow'}),page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
  await page.goto(url+'/millionaire.html?profile=adult');await page.locator('#setup').waitFor();
  await page.locator('#mode').selectOption('matte');await page.locator('#start').click();await page.locator('#prompt').waitFor();
  assert.equal(await page.locator('#step').textContent(),'Fråga 1 av 15');
  const layout=await page.evaluate(()=>({vw:innerWidth,scroll:document.documentElement.scrollWidth,bad:[...document.querySelectorAll('body *')].filter(e=>e.getClientRects().length&&e.getBoundingClientRect().right>innerWidth+1).map(e=>[e.id,e.tagName,e.textContent.trim().slice(0,35)]).slice(0,20)}));assert(layout.scroll<=layout.vw,'horizontal overflow '+width+' '+JSON.stringify(layout));
  assert(await page.locator('#options button').first().evaluate(e=>e.getBoundingClientRect().height>=56));
  await page.locator('#swap').click();assert(await page.locator('#swap').isDisabled());
  await page.locator('#halve').click();assert.equal(await page.locator('#options button:disabled').count(),2);
  await page.locator('#hint').click();assert((await page.locator('#clue').textContent()).length>5);
  await page.reload();await page.locator('#prompt').waitFor();assert(await page.locator('#swap').isDisabled());
  const right=await page.evaluate(()=>JSON.parse(localStorage.getItem('aventyrsakademin-millionaire-v1:adult')).round.questions[0].answer);
  const ix=await page.locator('#options button').evaluateAll((bs,right)=>bs.findIndex(b=>b.textContent.slice(3)===right),right);assert(ix>=0);await page.locator('#options button').nth(ix).click();await page.locator('#next').click();assert.equal(await page.locator('#step').textContent(),'Fråga 2 av 15');
  await page.locator('#pause').click();await page.locator('#setup').waitFor();await page.locator('#start').click();assert.equal(await page.locator('#step').textContent(),'Fråga 2 av 15');
  await page.waitForFunction(()=>navigator.serviceWorker.controller!==null,{},{timeout:20000});
  await context.setOffline(true);await page.reload();await page.locator('#prompt').waitFor();assert.equal(await page.locator('#step').textContent(),'Fråga 2 av 15');
  assert.deepEqual(errors,[]);await context.close();
 }
 console.log('Millionaire Chromium: 320/375/430/768 px, lifelines, saved snapshot, pause, offline reload');
 }finally{await browser.close();server.close()}
})().catch(e=>{console.error(e);server.close();process.exitCode=1});
