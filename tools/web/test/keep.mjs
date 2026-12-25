import {open,spot} from './lib.mjs';
const Z=ms=>new Promise(r=>setTimeout(r,ms));
const run=async(dir,port,save)=>{const g=await open(dir,port,{query:'debug&pilot=pro',save});const o={};
 const tap=async(x,y)=>{await g.down(5,x,y);await Z(60);await g.up(5)};
 o.before=await g.p.evaluate(()=>localStorage.getItem('princess-dive-1'));
 await Z(500);await tap(g.w*.8,g.h*.9);await Z(600);let s=await g.st();o.screen=s.screen;
 await tap(...spot(g,s,'pause'));await Z(400);s=await g.st();o.paused=s.paused;const t=s.tick;o.pbtn=Object.keys(s.buttons);await g.p.screenshot({path:`/tmp/keep${port}_pause.png`});
 await Z(600);s=await g.st();o.still=s.tick===t;await tap(...spot(g,s,'resume'));await Z(900);s=await g.st();o.resumed=!s.paused&&s.tick>t;
 // 不動，等牠吃掉
 for(let i=0;i<120&&s.screen!==5;i++){await Z(500);s=await g.st()}
 o.over=s.screen;o.runs=s.runs;await Z(700);s=await g.st();await tap(...spot(g,s,'retry'));await Z(700);s=await g.st();o.retry=[s.screen,s.tick,s.hp];
 o.after=await g.p.evaluate(()=>localStorage.getItem('princess-dive-1'));
 await g.p.reload();await g.p.waitForFunction(()=>window.diveHost.state!=='',{timeout:90000});s=await g.st();o.reloadRuns=s.runs;await g.p.screenshot({path:`/tmp/keep${port}_title.png`});
 o.err=g.err;await g.close();return o};
const a=await run(process.argv[2],8111,null);console.log('OLD',a);
const sv=JSON.parse(a.after);sv.gems=(sv.gems||0)+777;
const b=await run(process.argv[3],8112,sv);console.log('NEW with old save',b);
