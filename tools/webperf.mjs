/** Local, repeatable DevTools benchmark. Node >=22 + Edge/Chromium, no live account or network. */
import {spawn} from 'node:child_process';
import {readFileSync, existsSync, mkdtempSync, mkdirSync} from 'node:fs';
import {once} from 'node:events';
import {setTimeout as sleep} from 'node:timers/promises';
import {resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';

const root = fileURLToPath(new URL('../',import.meta.url));
const src = resolve(root,'frontend');
const runs = Number(process.env.RUNS || 5);
const bin = process.env.CHROME_PATH || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const work = resolve(root,'dist/webperf');
mkdirSync(work,{recursive:true});
const profile = mkdtempSync(resolve(work,'test-'));
const origin='http://127.0.0.1:38071';
const movie = i=>({id:i, movie_id:i, title:'Фильм '+i, release_date:'2021-01-03',
  overview:'Описание фильма', vote_average:7.4, user_rating:8, media_type:'movie'});
const library=Array.from({length:600},(_,i)=>movie(i+100));
const popular=Array.from({length:20},(_,i)=>movie(i+1));
const source=new Map(['index.html','style.css','app.js','billiards_module.js','cardgames_module.js'].map(file=>[file,readFileSync(resolve(src,file),'utf8')]));
const browser=spawn(bin,['--headless=new','--disable-background-networking','--no-first-run',
 '--no-default-browser-check','--disable-extensions','--remote-debugging-port=0',
 '--user-data-dir='+profile,'--window-size=1366,900','about:blank'],{windowsHide:true,stdio:'ignore'});
let socket;
async function connect(){
  const file=resolve(profile,'DevToolsActivePort');
  for(let i=0;!existsSync(file)&&i<200;i++)await sleep(100);
  const port=Number(readFileSync(file,'utf8').split('\n')[0]);
  const pages=await (await fetch('http://127.0.0.1:'+port+'/json/list')).json();
  const page=pages.find(p=>p.type==='page'&&p.url==='about:blank');
  socket=new WebSocket(page.webSocketDebuggerUrl);
  await once(socket,'open');
}

let seq=0, requests=[], errors=[], scenario='cinema';
const calls=new Map();
function send(method,params={}){
  return new Promise((resolve,reject)=>{
    const id=++seq;
    calls.set(id,{resolve,reject});
    socket.send(JSON.stringify({id,method,params}));
  });
}
async function serve({requestId,request}){
  const url=new URL(request.url), path=url.pathname;
  const file=path.slice(1);
  const type=url.searchParams.get('media_type');
  let body='',mime='application/json',delay=0,status=200;
  requests.push({path,method:request.method,type});
  if(request.method==='OPTIONS'){
    delay=45;
  }else if(url.host==='fonts.googleapis.com'){
    mime='text/css';delay=350;
  }else if(url.host==='cdnjs.cloudflare.com'&&path.endsWith('/chess.min.js')){
    mime='text/javascript';delay=450;body='window.Chess = function Chess() {};';
  }else if(url.origin===origin){
    if(source.has(file)){
      body=source.get(file);
      mime=file.endsWith('.js')?'text/javascript':file.endsWith('.css')?'text/css':'text/html';
    }else if(file==='config.js'){
      mime='text/javascript';body='const API_BASE_URL="http://127.0.0.1:38072";';
    }else status=404;
  }else if(url.port==='38072'){
    delay=path==='/studios'?650:path==='/popular'?190:100;
    const rows=path==='/watched'&&type==='movie'?library:path==='/popular'?popular:
      path==='/dismissed'&&type==='movie'?[{movie_id:1}]:[];
    body=JSON.stringify(rows);
    if(scenario==='failure'&&path==='/studios')status=503;
  }else status=404;
  if(delay)await sleep(delay);
  if(socket.readyState!==1)return;
  await send('Fetch.fulfillRequest',{requestId,responseCode:status,body:Buffer.from(body).toString('base64'),
    responseHeaders:Object.entries({'Content-Type':mime+'; charset=utf-8','Cache-Control':'no-store',
      'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'Content-Type','Access-Control-Allow-Methods':'GET, OPTIONS'}).map(([name,value])=>({name,value}))});
}
async function js(expression){
  const r=await send('Runtime.evaluate',{expression,awaitPromise:true,returnByValue:true});
  if(r.exceptionDetails)throw Error(r.exceptionDetails.exception?.description||r.exceptionDetails.text);
  return r.result.value;
}
async function until(expression){
  for(let i=0;i<150;i++){
    if(await js(expression))return;
    await sleep(50);
  }
  throw Error('Timed out: '+expression+' '+JSON.stringify({errors,requests}));
}
function onMessage({data}){
  const {method,params,id,result,error}=JSON.parse(data);
  if(id){const job=calls.get(id);calls.delete(id);if(job)error?job.reject(Error(error.message)):job.resolve(result);return;}
  if(method==='Fetch.requestPaused'){
    const pageErrors=errors;
    serve(params).catch(e=>{
      // Navigation cancels outstanding images from the previous sample.
      if(pageErrors===errors || !e.message.includes('Invalid InterceptionId'))errors.push(e.message);
    });
  }
  if(method==='Runtime.exceptionThrown')errors.push(params.exceptionDetails.exception?.description||params.exceptionDetails.text);
}
async function sample(n,mode='cinema'){
  scenario=mode;requests=[];errors=[];
  await send('Page.navigate',{url:origin+'/index.html?run='+n+'&mode='+mode+'&classic=1'});
  await until('location.search.startsWith("?run='+n+'&") && window.bench?.hero > 0');
  // Include the delayed control data and allow observers to report the first screen.
  await sleep(850);
  const metrics=await js('({...bench, dcl:performance.getEntriesByType("navigation")[0].domContentLoadedEventEnd,fcp:performance.getEntriesByName("first-contentful-paint")[0]?.startTime, title:document.querySelector(".hero-title").textContent, watched:document.querySelector("#watch-count").textContent})');
  const stats={...metrics,preflights:requests.filter(r=>r.method==='OPTIONS').length,
    gameRequests:requests.filter(r=>/chess\.min|_module\.js/.test(r.path)).length,
    popularGets:requests.filter(r=>r.path==='/popular'&&r.method==='GET').length};
  const diary=await js('new Promise(resolve=>{const t=performance.now(); document.querySelector("[data-tab=watched]").click();const sync=performance.now()-t;requestAnimationFrame(()=>requestAnimationFrame(()=>resolve({diarySync:sync,diaryFrame:performance.now()-t,cards:document.querySelectorAll("#watched-grid .movie-card").length})))})');
  assert.equal(errors.length,0,errors.join('\n'));
  return {...stats,...diary};
}

try{
  await connect();
  socket.addEventListener('message',onMessage);
  await send('Page.enable');await send('Runtime.enable');await send('Network.enable');
  await send('Network.setCacheDisabled',{cacheDisabled:true});
  await send('Fetch.enable',{patterns:[{urlPattern:'*'}]});
  await send('Page.addScriptToEvaluateOnNewDocument',{source:'('+function(){
    localStorage.setItem('film_user',JSON.stringify({id:10001,display_name:'Test'}));
    window.bench={hero:0,lcp:0,shifts:0};
    new PerformanceObserver(l=>{for(const e of l.getEntries())bench.lcp=e.startTime}).observe({type:'largest-contentful-paint',buffered:true});
    new PerformanceObserver(l=>{for(const e of l.getEntries())if(!e.hadRecentInput)bench.shifts+=e.value}).observe({type:'layout-shift',buffered:true});
    const observer=new MutationObserver(()=>{
      if(document.querySelector('#home-hero .hero-title')){
        observer.disconnect(); requestAnimationFrame(()=>requestAnimationFrame(()=>bench.hero=performance.now()));
      }
    });
    observer.observe(document,{childList:true,subtree:true});
  }.toString()+')()'});
  const measurements=[];
  for(let n=0;n<runs;n++){
    const m=await sample(n);
    assert.equal(m.title,'Фильм 2');assert.equal(m.watched,'600');
    measurements.push(m);
    console.log('sample',JSON.stringify(m));
  }
  const median={};
  for(const key of Object.keys(measurements[0])){
    if(typeof measurements[0][key]!=='number')continue;
    median[key]=measurements.map(m=>m[key]).sort((a,b)=>a-b)[Math.floor(runs/2)];
  }
  console.log('medians',JSON.stringify(median));
  if(process.argv.includes('--verify')){
    const m=await sample(runs,'failure');
    assert.equal(m.title,'Фильм 2');
    assert.equal(m.watched,'600');
    assert.equal(m.preflights,0); assert.equal(m.popularGets,2);
    assert.equal(m.gameRequests,0); assert.equal(m.cards,36);
    const search=value=>js(`{const field=document.querySelector("#watched-search");field.value=${JSON.stringify(value)}; field.dispatchEvent(new Event('input'));}`);
    await search('Фильм 699');
    await until('document.querySelectorAll("#watched-grid .movie-card").length===1 && document.querySelector("#watched-grid").textContent.includes("699")');
    await search('');
    await until('document.querySelector(".diary-more")!==null');
    assert.equal(await js('for(let n=0;n<18;n++)document.querySelector(".diary-more")?.click(); document.querySelectorAll("#watched-grid .movie-card").length'),600);
    await js('switchAppMode("games"); document.querySelector("#uno-open-card").click()');
    await until('document.querySelector("#uno-setup").offsetHeight>0');
    await js('switchAppMode("games"); document.querySelector("#g101-open-card").click()');
    await until('document.querySelector("#g101-setup").offsetHeight>0');
    assert.equal(requests.filter(r=>r.path.endsWith('cardgames_module.js')).length,1);
    await js('switchAppMode("games"); document.querySelector("#billiards-open-card").click()');
    await until('document.querySelector("#billiards-entry").offsetHeight>0');
    // Use a detached player fixture. Never open an external video URL.
    assert.equal(await js('buildEmbedUrl("vsembed", "tv", 55, 4, 10)'), 'https://vsembed.su/embed/tv/55/4/10');
    assert.equal(await js('buildEmbedUrl("vsembed", "movie", 55)'), 'https://vsembed.su/embed/movie/55');
    assert.equal(await js('new DOMParser().parseFromString(renderPlayerHTML(true), "text/html").querySelectorAll("#watch-source option").length'),4);
    await js('switchAppMode("cinema")');
    await until('document.querySelector("#home-hero .hero-title").textContent==="Фильм 2"');
    await js('showImportReview([1,2].map(i=>({amount:12.75,date:"2026-01-01",description:"Тест <b>"+i+"</b>",emoji:"",category:"Другое"})))');
    assert.equal(await js('document.querySelector("#import-save").disabled'),true);
    assert.equal(await js('document.querySelectorAll(".import-desc b").length'),0);
    assert.equal(await js('document.querySelector(".import-cb").click();document.querySelector("#import-check-all").indeterminate'),true);
    assert.ok(await js('document.querySelector("#import-info").textContent.includes("12,75")'));
    assert.equal(await js('document.querySelector("#import-check-all").click();document.querySelectorAll(".import-cb:checked").length'),2);
    await js('document.querySelector("#import-cancel").click()');
    console.log('PASS: statement review, explicit selection, cents and equal charges');
    assert.deepEqual(errors,[]);
    console.log('PASS: partial failure, hidden titles, search, pagination, lazy games, player links, cinema return');
  }
}finally{
  if(socket?.readyState===1){socket.send(JSON.stringify({id:++seq,method:'Browser.close'}));socket.close()}
  else if(browser.exitCode===null)browser.kill();
}
