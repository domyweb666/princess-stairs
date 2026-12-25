import { chromium } from 'playwright-core';
import chr from '@sparticuz/chromium';
import http from 'http'; import fs from 'fs'; import path from 'path';
const MIME={'.html':'text/html','.js':'text/javascript','.wasm':'application/wasm','.png':'image/png'};
export const serve=(dir,port)=>new Promise(r=>{const s=http.createServer((q,a)=>{const f=path.join(dir,decodeURIComponent(q.url.split('?')[0]).replace(/\/$/,'/index.html'));if(!fs.existsSync(f)){a.writeHead(404);return a.end()}a.writeHead(200,{'content-type':MIME[path.extname(f)]||'application/octet-stream'});fs.createReadStream(f).pipe(a)}).listen(port,()=>r(s))});
export async function open(dir,port,{w=390,h=844,touch=true,query='debug',save=null,dpr=1}={}){
  const s=await serve(dir,port);
  const b=await chromium.launch({executablePath:await chr.executablePath(),args:[...chr.args.filter(a=>!/use-gl|angle|swiftshader|single-process|webgl/.test(a)),'--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--autoplay-policy=no-user-gesture-required'],headless:true});
  const c=await b.newContext({viewport:{width:w,height:h},hasTouch:touch,isMobile:touch,deviceScaleFactor:dpr});
  const p=await c.newPage(); const err=[];
  p.on('pageerror',e=>err.push('PAGE '+e.message)); p.on('console',m=>{if(['error','warning'].includes(m.type())&&!/GPU stall|WebGL|Automatic fallback/.test(m.text()))err.push(m.type()+' '+m.text())});
  if(save)await p.addInitScript(s=>{if(!localStorage.getItem('princess-dive-1'))localStorage.setItem('princess-dive-1',s)},JSON.stringify(save));
  await p.goto(`http://localhost:${port}/?${query}`);
  await p.waitForFunction(()=>document.getElementById('wait').hidden,{timeout:90000});
  await p.waitForFunction(()=>window.diveHost.state!=='',{timeout:20000});
  const st=async()=>JSON.parse(await p.evaluate(()=>window.diveHost.state));
  const cdp=await c.newCDPSession(p);
  const fingers=new Map();
  const send=async(type)=>cdp.send('Input.dispatchTouchEvent',{type,touchPoints:[...fingers].map(([id,q])=>({x:q.x,y:q.y,id}))});
  const down=async(id,x,y)=>{fingers.set(id,{x,y});await send('touchStart')};
  const up=async(id)=>{if(!fingers.has(id))return;fingers.delete(id);await send(fingers.size?'touchMove':'touchEnd')};
  return {p,b,s,c,st,err,down,up,w,h,close:async()=>{await b.close();s.close()}};
}
// 邏輯座標 -> 網頁座標
export const spot=(g,s,k)=>{const [x,y]=s.buttons[k];const [W,H]=s.buttons.size;return [x/W*g.w,y/H*g.h]};
