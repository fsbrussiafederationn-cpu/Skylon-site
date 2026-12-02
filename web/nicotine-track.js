import { drawMop, drawSweeper } from './dock-snow.js';

const firstHit = 1.35;
const hitGap = .13;
const cleanerStart = 2.45;
const cleanerAlarm = 4.65;
const progress = (time, from, to) => Math.max(0, Math.min(1, (time-from)/(to-from)));
const lerp = (a, b, ratio) => a+(b-a)*ratio;
const scatter = (index, salt) => {
  const value = Math.sin(index*127.1+salt*311.7)*43758.5453;
  return value-Math.floor(value);
};

function drawAssassin(ctx, x, y, time, striking) {
  const stride = Math.sin(time*32);
  ctx.save();
  ctx.translate(x,y-Math.abs(stride)*2);
  ctx.lineJoin = 'round';
  ctx.lineCap = 'round';

  ctx.strokeStyle = '#28232d';
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(-2,-11);
  ctx.lineTo(-2+stride*7,-1);
  ctx.moveTo(3,-11);
  ctx.lineTo(3-stride*7,-1);
  ctx.stroke();

  ctx.fillStyle = '#100a12';
  ctx.strokeStyle = '#bb526c';
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.moveTo(-7,-23);
  ctx.quadraticCurveTo(-15,-18,-17-stride*2,-8);
  ctx.lineTo(4,-11);
  ctx.quadraticCurveTo(10,-16,7,-24);
  ctx.closePath();
  ctx.fill();
  ctx.stroke();

  ctx.fillStyle = '#19111e';
  ctx.beginPath();
  ctx.moveTo(-9,-25);
  ctx.quadraticCurveTo(-10,-34,1,-37);
  ctx.quadraticCurveTo(10,-33,10,-25);
  ctx.quadraticCurveTo(2,-20,-9,-25);
  ctx.closePath();
  ctx.fill();
  ctx.stroke();

  ctx.fillStyle = '#a6213c';
  ctx.fillRect(-6,-27,14,2);
  ctx.fillStyle = '#ffe1e7';
  ctx.fillRect(1,-29,3,1.5);
  ctx.fillRect(6,-29,2,1.5);

  ctx.translate(6,-20);
  ctx.rotate(striking ? Math.sin(time*43)*.74-.55 : -.3+stride*.25);
  ctx.strokeStyle = '#352832';
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(0,0);
  ctx.lineTo(7,3);
  ctx.stroke();
  ctx.fillStyle = '#eeedf3';
  ctx.beginPath();
  ctx.moveTo(7,2);
  ctx.lineTo(18,-3);
  ctx.lineTo(14,3);
  ctx.lineTo(8,5);
  ctx.closePath();
  ctx.fill();
  ctx.restore();
}

function drawStrike(ctx, letter, age) {
  if (age<0 || age>.29) return;
  const edge = 1-age/.29;
  ctx.save();
  ctx.globalAlpha = edge;
  ctx.strokeStyle = '#ff4c65';
  ctx.lineWidth = 4;
  ctx.beginPath();
  ctx.moveTo(letter.x-9,letter.y+5);
  ctx.quadraticCurveTo(letter.x+3,letter.y-5,letter.x+11,letter.y-23);
  ctx.stroke();
  ctx.lineWidth = 1.4;
  ctx.strokeStyle = '#fff1f4';
  ctx.stroke();
  ctx.restore();
}

function drawStreams(ctx, letters, surface, time) {
  for (const [index, letter] of letters.entries()) {
    const age = time-firstHit-index*hitGap;
    if (age<=0) continue;
    const length = Math.min(surface-letter.y,age*(200+index*17)+age*age*57);
    if (length<=0) continue;
    const flex = (index-2.5)*13+Math.sin(time*2.7+index)*9;
    const bend = Math.sin(time*1.72+index*1.8)*Math.min(27,length*.23);
    const tail = Math.cos(time*1.3+index)*Math.min(19,length*.15);
    const thickness = 3.5+index%3*2+Math.sin(time*4+index)*1.1;
    const end = letter.y+length;
    const stream = ctx.createLinearGradient(0,letter.y,0,end);
    stream.addColorStop(0,'#e53249e0');
    stream.addColorStop(.24,'#ae102fde');
    stream.addColorStop(.83,'#7c071ebe');
    stream.addColorStop(1,'#d72b46dc');
    ctx.fillStyle = stream;
    ctx.beginPath();
    ctx.moveTo(letter.x-thickness*.65,letter.y-2);
    ctx.bezierCurveTo(letter.x+bend-thickness,letter.y+length*.24,letter.x+flex*.35+tail-thickness,end-length*.33,letter.x+flex-thickness*.3,end);
    ctx.quadraticCurveTo(letter.x+flex,end+thickness,letter.x+flex+thickness*.34,end);
    ctx.bezierCurveTo(letter.x+flex*.37+tail+thickness,end-length*.33,letter.x+bend+thickness,letter.y+length*.24,letter.x+thickness*.7,letter.y-2);
    ctx.closePath();
    ctx.fill();
    ctx.strokeStyle='#ff607156';
    ctx.lineWidth=1;
    ctx.beginPath();
    ctx.moveTo(letter.x-thickness*.35,letter.y+2);
    ctx.quadraticCurveTo(letter.x+bend*.32,letter.y+length*.17,letter.x+(bend+tail)*.4+flex*.17,letter.y+length*.34);
    ctx.stroke();
  }
}

function drawSpray(ctx, letters, surface, width, time) {
  ctx.fillStyle = '#c51e3c';
  for (let index=0;index<77;index++) {
    const source = index%letters.length;
    const letter = letters[source];
    const spread = scatter(index,1);
    const start = firstHit+source*hitGap+spread*1.35;
    if (time<start) continue;
    const life = 1.25+scatter(index,2)*.9;
    const age = (time-start)%(life+.18);
    const y = letter.y+190*age+210*age*age;
    const drift = (scatter(index,3)-.47)*Math.min(width*.92,355);
    const x = letter.x+drift*age+Math.sin(age*7+index)*4;
    if (y>surface || x<0 || x>width) continue;
    const size = 1+scatter(index,4)*2.65;
    ctx.globalAlpha=.35+scatter(index,5)*.51;
    ctx.beginPath();
    ctx.ellipse(x,y,size,size*(1.15+age),-.27+drift*.0017,0,Math.PI*2);
    ctx.fill();
  }
  ctx.globalAlpha=1;
}

function drawFlood(ctx, width, height, surface, time) {
  if (surface>=height) return;
  const fill = ctx.createLinearGradient(0,surface,0,height);
  fill.addColorStop(0,'#ea354da8');
  fill.addColorStop(.26,'#ac18377e');
  fill.addColorStop(.64,'#840920af');
  fill.addColorStop(1,'#4e0016f0');
  ctx.fillStyle = fill;
  ctx.beginPath();
  const wave = x => surface+Math.sin(x*.039+time*2.7)*4.5+Math.cos(x*.076-time*2.1)*2.4;
  ctx.moveTo(0,wave(0));
  for (let x=6;x<width;x+=6) ctx.lineTo(x,wave(x));
  ctx.lineTo(width,wave(width));
  ctx.lineTo(width,height);
  ctx.lineTo(0,height);
  ctx.closePath();
  ctx.fill();
  ctx.strokeStyle='#ff667c8c';
  ctx.lineWidth=1.3;
  ctx.beginPath();
  ctx.moveTo(0,wave(0));
  for (let x=6;x<width;x+=6) ctx.lineTo(x,wave(x));
  ctx.lineTo(width,wave(width));
  ctx.stroke();

  for (let i=0;i<23;i++) {
    const x=(scatter(i,8)*width+Math.sin(time*.8+i)*8+width)%width;
    const y=surface+scatter(i,9)*Math.max(3,Math.min(50,height-surface));
    ctx.strokeStyle='#fb3e6073';
    ctx.beginPath();
    ctx.ellipse(x,y,1+scatter(i,11)*3,.7+scatter(i,10)*1.9,0,0,Math.PI*2);
    ctx.stroke();
  }
}

function drawCleaner(ctx, dock, time) {
  if (time<cleanerStart) return;
  const middle=dock.left+dock.width*.49;
  const ledge=dock.top+2;
  const start=dock.left-24;
  if (time<cleanerAlarm) {
    drawSweeper(ctx,lerp(start,middle,progress(time,cleanerStart,cleanerAlarm)),ledge,time-cleanerStart);
    return;
  }

  const drop=progress(time,cleanerAlarm,cleanerAlarm+.54);
  drawMop(ctx,middle+7+drop*25,ledge-23+drop*21-Math.sin(drop*Math.PI)*13,1+drop*5.1);
  const flee=progress(time,cleanerAlarm+.15,cleanerAlarm+1.55);
  if (flee<1) {
    drawSweeper(ctx,lerp(middle,-28,flee),ledge,time-cleanerAlarm,true);
  }
  const alert=progress(time,cleanerAlarm,cleanerAlarm+.44);
  if (alert<1) {
    ctx.fillStyle='#ffe1a0';
    ctx.globalAlpha=1-alert;
    ctx.font='bold 14px system-ui, sans-serif';
    ctx.fillText('!',middle+4,ledge-40-alert*6);
    ctx.globalAlpha=1;
  }
}

export function setupNicotine({app, header, dock}) {
  const canvas=document.createElement('canvas');
  canvas.className='nicotine-scene';
  canvas.setAttribute('aria-hidden','true');
  canvas.hidden=true;
  document.body.append(canvas);
  const ctx=canvas.getContext('2d');
  const letters=[...header.querySelectorAll('.brand-word .brand-letter')];
  const reduced=matchMedia('(prefers-reduced-motion: reduce)');
  let active=false, frame=0, previous=0, elapsed=0, width=0, height=0;

  function reveal(raise=false) {
    canvas.hidden=false;
    if (typeof canvas.showPopover!=='function') return;
    if (!canvas.hasAttribute('popover')) canvas.setAttribute('popover','manual');
    try {
      if (raise && canvas.matches(':popover-open')) canvas.hidePopover();
      if (!canvas.matches(':popover-open')) canvas.showPopover();
    } catch {
      canvas.removeAttribute('popover');
    }
  }

  function cancelFrame() {
    cancelAnimationFrame(frame);
    frame=previous=0;
  }

  function hide() {
    cancelFrame();
    if (canvas.hasAttribute('popover') && canvas.matches(':popover-open')) canvas.hidePopover();
    canvas.hidden=true;
  }

  function resize() {
    const box=canvas.getBoundingClientRect();
    const scale=Math.min(devicePixelRatio||1,2);
    width=box.width;
    height=box.height;
    canvas.width=Math.round(width*scale);
    canvas.height=Math.round(height*scale);
    ctx.setTransform(scale,0,0,scale,0,0);
  }

  function tick(now) {
    elapsed+=previous ? Math.min((now-previous)/1000,.055) : 0;
    previous=now;
    const targets=letters.map(letter=>{
      const rect=letter.getBoundingClientRect();
      return {x:rect.left+rect.width/2,y:rect.top+rect.height*.72};
    });
    const first=targets[0], last=targets.at(-1);
    const dockRect=dock.getBoundingClientRect();
    const lastHit=firstHit+hitGap*(targets.length-1);
    const surface=lerp(height+1,dockRect.top-15,progress(elapsed,3.05,6.8));

    ctx.clearRect(0,0,width,height);
    drawStreams(ctx,targets,Math.min(surface,height),elapsed);
    drawSpray(ctx,targets,Math.min(surface,height),width,elapsed);
    drawFlood(ctx,width,height,surface,elapsed);

    if (elapsed<firstHit) {
      const approach=progress(elapsed,.15,firstHit);
      drawAssassin(ctx,lerp(-38,first.x-10,approach),first.y+28-Math.sin(approach*Math.PI)*11,elapsed,false);
    } else if (elapsed<lastHit+.15) {
      const strike=progress(elapsed,firstHit,lastHit+.15);
      drawAssassin(ctx,lerp(first.x-10,last.x-6,strike),lerp(first.y,last.y,strike)+19,elapsed,true);
    } else if (elapsed<3.12) {
      const escape=progress(elapsed,lastHit+.15,3.12);
      drawAssassin(ctx,lerp(last.x-6,width+30,escape**.82),last.y+19+escape*65,elapsed,false);
    }
    targets.forEach((letter,i)=>drawStrike(ctx,letter,elapsed-firstHit-i*hitGap));
    drawCleaner(ctx,dockRect,elapsed);
    frame=requestAnimationFrame(tick);
  }

  function sync() {
    if (!active || !ctx || !app.classList.contains('active') || reduced.matches ||
        document.body.classList.contains('v11reduce')) {
      hide();
      return;
    }
    if (document.hidden) {
      cancelFrame();
      return;
    }
    if (canvas.hidden) {
      reveal();
      resize();
    }
    if (!frame) frame=requestAnimationFrame(tick);
  }

  window.addEventListener('resize',()=>{if (!canvas.hidden) resize();},{passive:true});
  reduced.addEventListener('change',sync);
  document.addEventListener('visibilitychange',sync);
  const observer=new MutationObserver(sync);
  observer.observe(app,{attributes:true,attributeFilter:['class']});
  observer.observe(document.body,{attributes:true,attributeFilter:['class']});
  // Promote the decorative overlay after a native modal enters the browser's top layer.
  new MutationObserver(changes=>{
    if (!canvas.hidden && changes.some(change=>change.target instanceof HTMLDialogElement && change.target.open)) {
      reveal(true);
    }
  }).observe(document.body,{subtree:true,attributes:true,attributeFilter:['open']});

  return value=>{
    if (value===active) return;
    active=value;
    elapsed=0;
    document.body.classList.toggle('nicotine-track',value);
    sync();
  };
}
