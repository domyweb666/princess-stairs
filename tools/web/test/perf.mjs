import {open} from './lib.mjs';
const [,,dir,port,q]=process.argv;const g=await open(dir,+port,{query:q||'debug&pilot=pro'});
const Z=ms=>new Promise(r=>setTimeout(r,ms));await g.down(1,312,760);await Z(80);await g.up(1);
let f=[],n=0,d0=0;const t0=Date.now();while(Date.now()-t0<22000){const s=await g.st();if(s.phase!==0)break;f.push(s.fps);const [d,k]=s.goal;if(k!=n){k?await g.down(1,312,760):await g.up(1);n=k}if(d!==d0){await g.up(2);if(d)await g.down(2,d<0?47:164,760);d0=d}await Z(16)}
f=f.slice(60);console.log(dir,'平均',(f.reduce((a,b)=>a+b,0)/f.length).toFixed(1),'最低5%',f.sort((a,b)=>a-b)[f.length*.05|0],g.err.length,g.err[0]||'');await g.close();
