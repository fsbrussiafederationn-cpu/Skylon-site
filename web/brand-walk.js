const idleTime = 60_000;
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

export function setupBrandWalk({app,header,layer,profileButton,profileView,openProfile,giftArt}) {
  const sources=[...header.querySelectorAll('.brand-word .brand-letter')];
  const reduced=matchMedia('(prefers-reduced-motion: reduce)');
  let lastActivity=performance.now(), idleTimer=0, walk;

  function enabled() {
    return app.classList.contains('active') && !document.hidden &&
      !reduced.matches && !document.body.classList.contains('v11reduce');
  }

  function canWalk() {
    return enabled() && !document.body.classList.contains('astral-menu-open') &&
      !document.querySelector('dialog[open],.pm.show,#maintenance-screen:not(.hidden),#page-profile.active #rd-edit:not([hidden])') &&
      !document.activeElement?.matches('input,textarea,select,[contenteditable=true]');
  }

  function schedule() {
    if (idleTimer || walk || !enabled()) return;
    idleTimer=setTimeout(()=>{
      idleTimer=0;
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
      duration,delay,easing:'cubic-bezier(.36,.1,.3,1)',fill:'backwards'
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

  function activity() {
    lastActivity=performance.now();
    const current=walk;
    if (current && !current.returning) {
      current.returning=true;
      current.controller.abort();
      profileButton.classList.remove('brand-walk-press');
      layer.dataset.scene='return';
      requestAnimationFrame(async()=>{
        if (walk!==current) return;
        await moveGroup(current,homePositions(),4200,70);
        if (walk!==current) return;
        cleanUp();
        schedule();
      });
    }
    schedule();
  }

  function sync() {
    if (!enabled()) {
      clearTimeout(idleTimer);
      idleTimer=0;
      cleanUp();
      lastActivity=performance.now();
      return;
    }
    if (!canWalk()) activity();
    schedule();
  }

  async function start() {
    const controller=new AbortController();
    const {signal}=controller;
    const actors=sources.map(letter=>{
      const actor=document.createElement('span');
      actor.className='brand-walker';
      const bounds=letter.getBoundingClientRect(), style=getComputedStyle(letter);
      actor.style.width=`${bounds.width}px`;
      actor.style.height=`${bounds.height}px`;
      actor.style.font=style.font;
      actor.style.letterSpacing=style.letterSpacing;
      actor.style.transform=translate(point(bounds,0,0));
      actor.innerHTML='<span class="walk-body"><span class="walk-glyph"></span><span class="walk-face"></span><i class="walk-arm"></i><i class="walk-arm"></i><i class="walk-leg"></i><i class="walk-leg"></i><span class="walk-gift"></span></span>';
      actor.querySelector('.walk-glyph').textContent=letter.textContent;
      return actor;
    });
    const state=walk={controller,actors,returning:false};
    const proceed=()=>!signal.aborted && canWalk();
    layer.hidden=false;
    layer.dataset.scene='walk';
    layer.replaceChildren(...actors);
    header.classList.add('brand-walking');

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
  window.addEventListener('resize',()=>{ cleanUp(); activity(); },{passive:true});
  reduced.addEventListener('change',sync);
  document.addEventListener('visibilitychange',sync);
  const observer=new MutationObserver(sync);
  observer.observe(app,{attributes:true,attributeFilter:['class']});
  observer.observe(document.body,{attributes:true,attributeFilter:['class']});
  sync();
}
