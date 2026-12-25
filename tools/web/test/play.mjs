// node play.mjs 資料夾 port touch|key 秒數 前綴 [query] [w h]
import {open,spot} from './lib.mjs';
const [,,dir,port,how,secs,tag,query='debug&pilot=pro',w=390,h=844]=process.argv;
const touch=how==='touch';
const g=await open(dir,+port,{query,w:+w,h:+h,touch});
const Z=ms=>new Promise(r=>setTimeout(r,ms));
let dir0=0,fire0=false,runs=0,best=0,stages={},bosses=0,wins=0,fps=[],shots=0,maxMem=0,objs=[];
const key=async(k,on)=>on?g.p.keyboard.down(k):g.p.keyboard.up(k);
const setDir=async d=>{if(d===dir0)return;if(touch){await g.up(2);if(d)await g.down(2,g.w*(d<0?.12:.42),g.h*.9)}else{if(dir0)await key(dir0<0?'ArrowLeft':'ArrowRight',false);if(d)await key(d<0?'ArrowLeft':'ArrowRight',true)}dir0=d};
const setFire=async f=>{if(f===fire0)return;if(touch){f?await g.down(1,g.w*.8,g.h*.9):await g.up(1)}else await key('Space',f);fire0=f};
const tap=async(x,y)=>{if(touch){await g.down(5,x,y);await Z(50);await g.up(5)}else await g.p.mouse.click(x,y)};
const t0=Date.now();let last=0,s,lastBoss=false,prev=null;
while(Date.now()-t0<secs*1000){
  s=await g.st();fps.push(s.fps);objs.push(s.objs);
  if(s.screen===0){await setDir(0);await setFire(false);await Z(200);await setFire(true);await Z(60);await setFire(false);await Z(100);continue}
  if(s.screen===5){await setDir(0);await setFire(false);if(prev!==5){runs++;console.log(`局${runs} 停在 ${s.stage} ${s.floor}樓 hp${s.hp} phase${s.phase}`);if(s.phase===3)wins++;await Z(500);await g.p.screenshot({path:`/tmp/${tag}_over${runs}.png`})}prev=5;await Z(300);s=await g.st();if(s.screen===5&&s.buttons.retry)await tap(...spot(g,s,'retry'));await Z(200);continue}
  prev=s.screen;stages[s.stage]=(stages[s.stage]||0)+1;
  if(s.boss&&!lastBoss){bosses++;await g.p.screenshot({path:`/tmp/${tag}_boss_${s.stage}.png`})}lastBoss=s.boss;
  if(s.phase===1){await setDir(0);await setFire(false);await Z(500);s=await g.st();if(s.phase===1&&s.buttons.card0){await tap(...spot(g,s,'card1'in s.buttons?'card1':'card0'))}await Z(250);continue}
  if(s.phase===3){await Z(3200);await g.p.screenshot({path:`/tmp/${tag}_win.png`});await tap(g.w/2,g.h/3);await Z(400);continue}
  if(s.phase!==0||s.paused){await setDir(0);await setFire(false);await Z(100);if(s.paused&&s.buttons.resume)await tap(...spot(g,s,'resume'));continue}
  await setDir(s.goal[0]);await setFire(s.goal[1]);
  if(Date.now()-last>7000){last=Date.now();await g.p.screenshot({path:`/tmp/${tag}_${String(shots++).padStart(3,'0')}.png`})}
  await Z(14);
}
const f=fps.filter(x=>x>1);console.log(JSON.stringify({how,runs,wins,bosses,stages,fps:Math.round(f.reduce((a,b)=>a+b,0)/f.length),low:f.sort((a,b)=>a-b)[Math.floor(f.length*.05)],objs:[objs[50],Math.max(...objs),objs.at(-1)],err:g.err.slice(0,5),nerr:g.err.length}));
await g.close();
