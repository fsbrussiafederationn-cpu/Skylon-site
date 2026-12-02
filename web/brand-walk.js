const idleTime = 60_000;
const walkingEase = 'cubic-bezier(.36,.1,.3,1)';
const clamp = (value,min,max) => Math.min(max,Math.max(min,value));
const point = (rect,x=.5,y=.5) => ({x:rect.left+rect.width*x,y:rect.top+rect.height*y});
const translate = ({x,y})=>`translate3d(${x}px,${y}px,0)`;

function wait(ms,signal) {
  return new Promise(resolve=>{
    if (signal.aborted) { resolve(); return; }
    const timer=setTimeout(done,ms);
    function done() {
      clearTimeout(timer);
      signal.removeEventListener('abort',done);
      resolve();
    }
    signal.addEventListener('abort',done,{once:true});
  });
}

export function setupBrandWalk({app,header,layer,dock,profileButton,profileView,openProfile,giftArt,holiday=false}) {
  const sources=[...header.querySelectorAll('.brand-word .brand-letter')];
  const winterTargets=[
    header.querySelector('.burger'),header.querySelector('.sound-toggle'),
    ...dock.querySelectorAll('button:not(.dock-wallet)')
  ];
  const reduced=matchMedia('(prefers-reduced-motion: reduce)');
  let lastActivity=performance.now(), idleTimer=0, walk;
  let winter=false, winterPending=false, garland;

  function enabled() {
    return app.classList.contains('active') && !document.hidden &&
      !reduced.matches && !document.body.classList.contains('v11reduce') &&
      !document.body.classList.contains('nicotine-track');
  }

  function canWalk() {
    return enabled() && !document.body.classList.contains('astral-menu-open') &&
      !document.querySelector('dialog[open],.pm.show,#maintenance-screen:not(.hidden),#page-profile.active #rd-edit:not([hidden])') &&
      !document.activeElement?.matches('input,textarea,select,[contenteditable=true]');
  }

  function schedule() {
    if (walk || !enabled()) return;
    if (winterPending && canWalk() && !header.classList.contains('brand-eyes')) {
      clearTimeout(idleTimer);
      idleTimer=0;
      winterPending=false;
      void decorate();
      return;
    }
    if (idleTimer) return;
    idleTimer=setTimeout(()=>{
      idleTimer=0;
      if (walk) return;
      if (performance.now()-lastActivity<idleTime) { schedule(); return; }
      if (!canWalk() || header.classList.contains('brand-eyes')) { activity(); return; }
      void start();
    },Math.max(0,idleTime-(performance.now()-lastActivity)));
  }

  function homePositions() {
    return sources.map(letter=>point(letter.getBoundingClientRect(),0,0));
  }

  function travel(actor,destination,duration,delay=0) {
    const start=point(actor.getBoundingClientRect(),0,0);
    actor.getAnimations().forEach(animation=>animation.cancel());
    actor.style.transform=translate(destination);
    actor.dataset.moving='true';
    actor.style.setProperty('--look',destination.x<start.x?'-1px':'1px');
    actor.style.removeProperty('--look-y');
    return actor.animate([{transform:translate(start)},{transform:translate(destination)}],{
      duration,delay,easing:walkingEase,fill:'backwards'
    }).finished.catch(()=>{});
  }

  function moveGroup(state,positions,duration,stagger=85) {
    return Promise.all(state.actors.map((actor,i)=>travel(actor,positions[i],duration,i*stagger)));
  }

  function near({x,y},dx,dy) {
    return {x:clamp(x+dx,14,innerWidth-44),y:clamp(y+dy,58,innerHeight-57)};
  }

  function cleanUp() {
    if (!walk) return;
    walk.controller.abort();
    walk.actors.forEach(actor=>actor.getAnimations().forEach(animation=>animation.cancel()));
    walk=null;
    header.classList.remove('brand-walking');
    profileButton.classList.remove('brand-walk-press');
    layer.replaceChildren();
    layer.hidden=true;
    delete layer.dataset.scene;
  }

  async function returnHome(current) {
    current.returning=true;
    current.controller.abort();
    profileButton.classList.remove('brand-walk-press');
    layer.dataset.scene='return';
    await new Promise(resolve=>requestAnimationFrame(resolve));
    if (walk!==current) return;
    await moveGroup(current,homePositions(),4200,70);
    if (walk!==current) return;
    cleanUp();
    schedule();
  }

  function activity() {
    lastActivity=performance.now();
    if (walk && walk.kind==='idle' && !walk.returning) void returnHome(walk);
    if (winterPending && idleTimer) {
      clearTimeout(idleTimer);
      idleTimer=0;
    }
    schedule();
  }

  function sync() {
    if (!enabled()) {
      clearTimeout(idleTimer);
      idleTimer=0;
      const active=app.classList.contains('active');
      const reducedMotion=reduced.matches || document.body.classList.contains('v11reduce');
      if (winter && active && (reducedMotion || walk?.kind==='winter')) {
        finishDecorations();
      }
      if (walk?.kind!=='protest' || !active || reducedMotion || document.body.classList.contains('nicotine-track')) cleanUp();
      lastActivity=performance.now();
      return;
    }
    if (!canWalk()) activity();
    schedule();
  }

  function showWalk(scene, origins=[], kind='idle') {
    const controller=new AbortController();
    const actors=sources.map((letter,i)=>{
      const actor=document.createElement('span');
      actor.className='brand-walker';
      const bounds=letter.getBoundingClientRect(), style=getComputedStyle(letter);
      actor.style.width=`${bounds.width}px`;
      actor.style.height=`${bounds.height}px`;
      actor.style.font=style.font;
      actor.style.letterSpacing=style.letterSpacing;
      const origin=point(origins[i]??bounds);
      actor.style.transform=translate({x:origin.x-bounds.width/2,y:origin.y-bounds.height/2});
      actor.innerHTML='<span class="walk-body"><span class="walk-glyph"></span><span class="walk-face"></span><i class="walk-arm"></i><i class="walk-arm"></i><i class="walk-leg"></i><i class="walk-leg"></i><span class="walk-gift"></span></span>';
      actor.querySelector('.walk-glyph').textContent=letter.textContent;
      return actor;
    });
    const state=walk={controller,actors,returning:false,kind};
    layer.hidden=false;
    layer.dataset.scene=scene;
    layer.replaceChildren(...actors);
    header.classList.add('brand-walking');
    return state;
  }

  function seats(state) {
    const edge=dock.getBoundingClientRect();
    const wallet=dock.querySelector('.dock-wallet').getBoundingClientRect();
    return state.actors.map((actor,i)=>{
      const left=i<3;
      const from=left?edge.left+25:wallet.right+23;
      const to=left?wallet.left-23:edge.right-25;
      const x=from+(to-from)*(i%3)/2;
      return {x:x-actor.offsetWidth/2,y:edge.top-actor.offsetHeight-2};
    });
  }

  function sit(state) {
    seats(state).forEach((seat,i)=>{
      state.actors[i].style.transform=translate(seat);
      state.actors[i].dataset.moving='false';
    });
  }

  async function protest(origins) {
    if (walk || !enabled() || !dock.getClientRects().length) return;
    clearTimeout(idleTimer);
    idleTimer=0;
    const state=showWalk('march',origins,'protest');
    const {signal}=state.controller;
    state.actors.forEach(actor=>actor.insertAdjacentHTML('beforeend',
      '<span class="walk-sign">STOP<br>BULLING</span><span class="walk-sleep-mark">z</span>'));
    await moveGroup(state,seats(state),4700,60);
    if (signal.aborted) return;
    sit(state);
    layer.dataset.scene='signs';
    await wait(10_000,signal);
    if (signal.aborted) return;
    layer.dataset.scene='sleep';
    await wait(30_000,signal);
    if (signal.aborted) return;
    layer.dataset.scene='return';
    await moveGroup(state,homePositions(),4200,70);
    if (signal.aborted) return;
    cleanUp();
    lastActivity=performance.now();
    schedule();
  }

  function ornament(index) {
    const trim=document.createElement('span');
    trim.className='winter-trim';
    trim.dataset.color=String(index%3);
    trim.setAttribute('aria-hidden','true');
    return trim;
  }

  function hangTrim(target,index) {
    if (!target.querySelector('.winter-trim')) target.append(ornament(index));
  }

  function hangGarland() {
    if (garland) return garland;
    garland=document.createElement('div');
    garland.className='winter-garland';
    garland.setAttribute('aria-hidden','true');
    for (let section=0;section<3;section++) {
      const cord=document.createElement('span');
      cord.className='winter-cord';
      for (let index=1;index<=8;index++) {
        const bulb=document.createElement('i');
        const position=index/9;
        bulb.style.left=100*position+'%';
        bulb.style.top=100*Math.sqrt(1-(2*position-1)**2)+'%';
        cord.append(bulb);
      }
      garland.append(cord);
    }
    header.append(garland);
    return garland;
  }

  function finishDecorations() {
    winterPending=false;
    winterTargets.forEach(hangTrim);
    hangGarland().getAnimations().forEach(animation=>animation.finish());
  }

  async function stretchGarland(state) {
    const {actors,controller:{signal}}=state;
    const top=header.getBoundingClientRect();
    const middle=top.left+top.width/2;
    layer.dataset.scene='gather';
    await moveGroup(state,actors.map((actor,i)=>({
      x:middle+(i-2.5)*15-actor.offsetWidth/2,
      y:top.top+28+(i%2)*5
    })),1900,60);
    if (signal.aborted) return;

    layer.dataset.scene='stretch';
    const wire=hangGarland();
    const span=wire.getBoundingClientRect();
    const duration=1950;
    wire.animate([{clipPath:'inset(-5px 45% -12px 45%)'},{clipPath:'inset(-5px -10px -12px -10px)'}],{
      duration,easing:walkingEase
    });
    await moveGroup(state,actors.map((actor,i)=>({
      x:span.left+span.width*i/(actors.length-1)-actor.offsetWidth/2,
      y:span.top+12+(i%2)*5
    })),duration,0);
    if (signal.aborted) return;
    actors.forEach(actor=>{ actor.dataset.moving='false'; });
    await wait(500,signal);
  }

  async function decorate() {
    const state=showWalk('decorate',[],'winter');
    const {signal}=state.controller;
    const stops=winterTargets.map((target,i)=>{
      const box=target.getBoundingClientRect();
      const actor=state.actors[i];
      const top=i<2;
      actor.querySelector('.walk-gift').append(ornament(i));
      actor.dataset.carry='true';
      return near(point(box,i%2===0?.68:.32,top?1:0),-actor.offsetWidth/2,top?7:-actor.offsetHeight-11);
    });
    await moveGroup(state,stops,2850,140);
    if (signal.aborted) return;
    state.actors.forEach((actor,i)=>{
      actor.dataset.moving='false';
      delete actor.dataset.carry;
      actor.querySelector('.walk-gift').replaceChildren();
      hangTrim(winterTargets[i],i);
    });
    layer.dataset.scene='hang';
    await wait(650,signal);
    if (signal.aborted) return;
    await stretchGarland(state);
    if (!signal.aborted) void returnHome(state);
  }

  function setWinter(active) {
    if (winter===active) return;
    winter=winterPending=active;
    document.body.classList.toggle('winter-track',active);
    if (active) {
      activity();
      return;
    }
    if (!holiday) {
      winterTargets.forEach(target=>target.querySelector('.winter-trim')?.remove());
      garland?.remove();
      garland=null;
    }
    if (walk?.kind==='winter' && !walk.returning) {
      walk.actors.forEach(actor=>actor.querySelector('.walk-gift').replaceChildren());
      void returnHome(walk);
    }
  }

  async function start() {
    const state=showWalk('walk');
    const {actors}=state, {signal}=state.controller;
    const proceed=()=>!signal.aborted && canWalk();
    const button=profileButton.getBoundingClientRect();
    const anchor=point(button,.5,0);
    await moveGroup(state,actors.map((_,i)=>near(anchor,-i*34-3,-35-(i%2)*18)),5500);
    if (!proceed()) { if (!signal.aborted) activity(); return; }
    actors[0].dataset.moving='false';
    actors[0].dataset.press='true';
    profileButton.classList.add('brand-walk-press');
    await wait(260,signal);
    profileButton.classList.remove('brand-walk-press');
    delete actors[0].dataset.press;
    if (!proceed()) { if (!signal.aborted) activity(); return; }
    openProfile();

    await wait(350,signal);
    if (!proceed()) { if (!signal.aborted) activity(); return; }
    const avatar=profileView.querySelector('.avatar-stage .av');
    const focus=avatar ? point(avatar.getBoundingClientRect()) : {x:innerWidth/2,y:innerHeight*.35};
    layer.dataset.scene='profile';
    await moveGroup(state,actors.map((_,i)=>near(focus,(i-2.5)*29-6,62+Math.abs(i-2.5)*-8)),3400,65);
    if (!signal.aborted) actors.forEach((actor,i)=>{
      actor.dataset.moving='false';
      actor.style.setProperty('--look',i<3?'1px':'-1px');
      actor.style.setProperty('--look-y','-1px');
    });
    await wait(5000,signal);
    if (!proceed()) { if (!signal.aborted) activity(); return; }

    const gifts=[...profileView.querySelectorAll('.avatar-stage .float-gift')].slice(0,actors.length);
    if (gifts.length) {
      const stops=gifts.map(gift=>near(point(gift.getBoundingClientRect()),-10,13));
      await Promise.all(gifts.map((_,i)=>travel(actors[i],stops[i],1000,i*90)));
      if (!proceed()) { if (!signal.aborted) activity(); return; }
      gifts.forEach((gift,i)=>{
        const holder=actors[i].querySelector('.walk-gift');
        holder.innerHTML=giftArt(gift.dataset.code);
        actors[i].dataset.carry='true';
        holder.animate([{transform:'scale(.55)',opacity:0},{transform:'scale(1)',opacity:1}],{
          duration:320,easing:'ease-out'
        });
      });
    }

    layer.dataset.scene='roam';
    let leg=0;
    while (proceed()) {
      const side=leg++%2===0;
      const pivot={x:innerWidth*(side?.72:.26),y:innerHeight*(side?.57:.47)};
      const points=actors.map((_,i)=>near(pivot,(i-2.5)*33,(i%3)*41));
      await moveGroup(state,points,3800,120);
    }
    if (!signal.aborted) activity();
  }

  for (const event of ['pointermove','pointerdown','touchstart','keydown','input','wheel','click']) {
    document.addEventListener(event,activity,{capture:true,passive:true});
  }
  window.addEventListener('resize',()=>{
    if (walk?.kind==='protest') {
      if (['signs','sleep'].includes(layer.dataset.scene)) sit(walk);
      return;
    }
    if (winter && walk?.kind==='winter') finishDecorations();
    cleanUp();
    activity();
  },{passive:true});
  reduced.addEventListener('change',sync);
  document.addEventListener('visibilitychange',sync);
  const observer=new MutationObserver(sync);
  observer.observe(app,{attributes:true,attributeFilter:['class']});
  observer.observe(header,{attributes:true,attributeFilter:['class']});
  observer.observe(document.body,{attributes:true,attributeFilter:['class']});
  if (holiday) finishDecorations();
  sync();
  return {protest,setWinter};
}
