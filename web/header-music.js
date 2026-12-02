const playlist=[
  {name:'Lil Peep — Save That Shit',url:'/web/music/save-that-shit.mp3'},
  {name:'WhiteG — ROUTINE',url:'/web/music/routine.mp3'},
  {name:'madk1d — так похуй',url:'/web/music/madk1d-tak-pohuy.mp3'},
  {name:'ICEGERGERT — Мать императрица',url:'/web/music/icegergert-mat-imperatritsa.mp3'},
  {name:'madk1d, тёмный принц — ты че обиделась',url:'/web/music/madk1d-temnyi-prints-ty-che-obidelas.mp3'},
  {name:'SEREBRO — Сломана',url:'/web/music/serebro-slomana.mp3'},
  {name:'Megazvers, Don Tobol, Edgars Bukovskis — Bulletproof',url:'/web/music/bulletproof.mp3'},
  {name:'fortexe, qwzbtw0 — Mania x Hardtekk',url:'/web/music/mania-x-hardtekk.mp3'},
  {name:'xxxmanera — Скажи мне кто ты',url:'/web/music/xxxmanera-skazhi.mp3'},
  {name:'главный герой — КАРТА В БЛОКЕ',url:'/web/music/karta-v-bloke.mp3'},
  {name:'shadowave — Flayday Chinatown',url:'/web/music/flayday-chinatown.mp3'},
  {name:'Toxi$ — HURTZ',url:'/web/music/toxics-hurtz.mp3'},
  {name:'Hanumankind feat. Kalmi — Big Dawgs',url:'/web/music/big-dawgs.mp3'},
  {
    name:'JMHBM — Conceited',url:'/web/music/jmhbm-conceited.mp3',
    source:'https://freemusicarchive.org/music/beat-mekanik/single/conceited/',license:'CC BY 4.0'
  },
  {
    name:'Alex Morgan — Trap Beat',url:'/web/music/alex-morgan-trap-beat.mp3',
    source:'https://freemusicarchive.org/music/alex-morgan/hip-hop-phonk-trap-beats/trap-beat/',license:'CC BY 4.0'
  },
  {
    name:'Alex Morgan — Neon Synthwave Phonk for Cyberpunk Visuals',url:'/web/music/alex-morgan-neon-synthwave-phonk.mp3',
    source:'https://freemusicarchive.org/music/alex-morgan/phonk-drift/neon-synthwave-phonk-for-cyberpunk-visuals/',license:'CC BY 4.0'
  },
  {
    name:'HoliznaCC0 — Pantheon',url:'/web/music/holizna-pantheon.mp3',
    source:'https://freemusicarchive.org/music/holiznacc0/phonk-aura-farming/pantheon/',license:'CC0 1.0'
  },
  {
    name:'Kevin MacLeod — Lewis and Dekalb',url:'/web/music/kevin-macleod-lewis-and-dekalb.mp3',
    source:'https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1600027',license:'CC BY 4.0'
  }
];
const licenseUrls={
  'CC BY 4.0':'https://creativecommons.org/licenses/by/4.0/',
  'CC0 1.0':'https://creativecommons.org/publicdomain/zero/1.0/'
};
const preference='skylon.background-music';
const reduced=matchMedia('(prefers-reduced-motion: reduce)');
const motionOff=()=>reduced.matches || document.body.classList.contains('v11reduce');
const titleIcons={
  play:'<path d="M8 5v14l11-7z"/>',
  pause:'<path d="M9 5v14m6-14v14"/>'
};
const soundIcon=key=>`<svg viewBox="0 0 24 24" aria-hidden="true">${titleIcons[key]}</svg>`;

export function setupHeaderMusic({header,brand,radio,external,buttons,tracksRoot,creditsRoot,nowPlaying,canvas,protest}) {
  const drawing=canvas.getContext('2d');
  let index=0, context, analyser, frequencies, frame=0, activation, enabled=true, bass=0, displayBass=0;
  let playingRequest=0;
  try { enabled=localStorage.getItem(preference)!=='off'; } catch {}
  radio.volume=.45;
  radio.preload='none';

  function updateButtons() {
    const playing=!radio.paused || !external.paused;
    buttons.forEach(button=>{
      button.setAttribute('aria-label',playing?'Приостановить музыку':'Включить музыку');
      button.setAttribute('aria-pressed',String(playing));
      button.innerHTML=soundIcon(playing?'pause':'play');
    });
    [...tracksRoot.querySelectorAll('button')].forEach((button,i)=>{
      button.setAttribute('aria-pressed',String(!radio.paused && index===i));
    });
  }

  function disarm() {
    if(!activation)return;
    for(const event of ['pointerdown','keydown','click'])document.removeEventListener(event,activation,true);
    activation=null;
  }

  function arm() {
    if(activation || !enabled)return;
    activation=event=>{
      if(!event.isTrusted || event.altKey || event.ctrlKey || event.metaKey)return;
      if(event.target instanceof Element && event.target.closest('[data-sound-toggle]'))return;
      disarm();
      void start(true);
    };
    for(const event of ['pointerdown','keydown','click'])document.addEventListener(event,activation,true);
  }

  function resize() {
    if(!drawing)return;
    const rect=canvas.getBoundingClientRect();
    const scale=Math.min(2,window.devicePixelRatio || 1);
    canvas.width=Math.max(1,Math.round(rect.width*scale));
    canvas.height=Math.max(1,Math.round(rect.height*scale));
  }
  new ResizeObserver(resize).observe(brand);
  resize();

  function stopBars() {
    cancelAnimationFrame(frame);frame=0;bass=displayBass=0;
    drawing?.clearRect(0,0,canvas.width,canvas.height);
  }
  function bars() {
    frame=0;
    if(!analyser || !drawing || radio.paused || document.hidden || motionOff())return stopBars();
    analyser.getByteFrequencyData(frequencies);
    const hz=context.sampleRate/analyser.fftSize;
    const startBin=Math.ceil(35/hz), endBin=Math.floor(165/hz);
    let sum=0;
    for(let i=startBin;i<=endBin;i++)sum+=(frequencies[i]/255)**2;
    const energy=Math.sqrt(sum/(endBin-startBin+1));
    bass+=(energy-bass)*.035;
    const intensity=Math.min(1,Math.max(0,(energy-.24)*.95+Math.max(0,energy-bass)*1.5));
    displayBass+=(intensity-displayBass)*(intensity>displayBass?.28:.12);
    const width=canvas.width,height=canvas.height;
    drawing.clearRect(0,0,width,height);
    if(displayBass>.03){
      const glow=drawing.createRadialGradient(width*.49,height*.83,0,width*.49,height*.83,width*.53);
      glow.addColorStop(0,`rgba(153,89,255,${displayBass*.42})`);
      glow.addColorStop(1,'rgba(153,89,255,0)');
      drawing.fillStyle=glow;drawing.fillRect(0,0,width,height);
    }
    const count=Math.max(10,Math.min(26,Math.round(width/14))), step=width/count;
    for(let i=0;i<count;i++){
      const bin=Math.max(1,Math.floor((45*2**(i/(count-1)*4.6))/hz));
      const value=frequencies[bin]/255;
      const bar=Math.max(1,height*(value**1.8)*.72);
      drawing.fillStyle=`rgba(188,151,255,${.16+displayBass*.34})`;
      drawing.fillRect(i*step+step*.17,height-bar,step*.65,bar);
    }
    frame=requestAnimationFrame(bars);
  }

  function kickBars() {
    if(!frame && analyser && !radio.paused && !document.hidden && !motionOff())frame=requestAnimationFrame(bars);
  }

  function enableAnalysis() {
    if(!drawing || motionOff())return;
    if(analyser){kickBars();return;}
    const Audio=window.AudioContext || window.webkitAudioContext;
    if(!Audio)return;
    try {
      context??=new Audio();
      const attach=()=>{
        // Attach only after resume so autoplay never becomes silent behind a suspended context.
        if(analyser || context.state!=='running')return;
        analyser=context.createAnalyser();
        analyser.fftSize=2048;
        analyser.smoothingTimeConstant=.55;
        frequencies=new Uint8Array(analyser.frequencyBinCount);
        const source=context.createMediaElementSource(radio);
        source.connect(analyser);
        analyser.connect(context.destination);
        kickBars();
      };
      if(context.state==='running')attach();
      else void context.resume().then(attach).catch(()=>{});
    } catch {}
  }

  function select(next) {
    index=next;
    radio.src=playlist[index].url;
    nowPlaying.textContent=playlist[index].name;
    updateButtons();
  }

  async function start(gesture=false) {
    if(!enabled)return;
    const request=++playingRequest;
    if(!radio.getAttribute('src'))select(index);
    external.pause();
    nowPlaying.textContent=playlist[index].name;
    if(gesture || navigator.userActivation?.hasBeenActive)enableAnalysis();
    try {
      await radio.play();
      if(request!==playingRequest)return;
      if(!enabled){radio.pause();return;}
      if(analyser)disarm();
      else arm();
    } catch (error) {
      if(request===playingRequest && error.name==='NotAllowedError')arm();
    }
  }

  function pause() {
    playingRequest++;
    disarm();
    radio.pause();
    stopBars();
    updateButtons();
  }

  buttons.forEach(button=>button.addEventListener('click',()=>{
    enabled=radio.paused && external.paused;
    try{localStorage.setItem(preference,enabled?'on':'off');}catch{}
    if(enabled)void start(true);
    else{pause();external.pause();}
  }));
  external.addEventListener('play',pause);
  external.addEventListener('pause',updateButtons);
  radio.addEventListener('play',()=>{external.pause();nowPlaying.textContent=playlist[index].name;updateButtons();kickBars();});
  radio.addEventListener('pause',()=>{stopBars();updateButtons();});
  radio.addEventListener('ended',()=>{if(enabled){select((index+1)%playlist.length);void start();}});
  document.addEventListener('visibilitychange',()=>document.hidden?stopBars():kickBars());
  reduced.addEventListener?.('change',()=>motionOff()?stopBars():enableAnalysis());
  new MutationObserver(()=>motionOff()?stopBars():kickBars()).observe(document.body,{attributes:true,attributeFilter:['class']});
  playlist.forEach((track,i)=>{
    const button=document.createElement('button');
    button.type='button';button.className='btn bo';button.textContent=track.name;
    button.addEventListener('click',()=>{
      enabled=true;
      try{localStorage.setItem(preference,'on');}catch{}
      if(i!==index || !radio.getAttribute('src'))select(i);
      void start(true);
    });
    tracksRoot.append(button);
    if(track.source) {
      const item=document.createElement('li');
      const source=document.createElement('a');
      const license=document.createElement('a');
      source.href=track.source;
      source.textContent=track.name;
      license.href=licenseUrls[track.license];
      license.textContent=track.license;
      source.target=license.target='_blank';
      source.rel=license.rel='noopener';
      item.append(source,' · ',license);
      creditsRoot.append(item);
    }
  });
  updateButtons();
  setupLetters(header,brand,protest);
  return {start,pause};
}

function setupLetters(header,brand,protest) {
  const button=brand.querySelector('.brand-word');
  const letters=[...button.querySelectorAll('.brand-letter')];
  const layer=header.querySelector('.brand-escapes');
  const normalDuration=3450, turn=.65, turnTime=normalDuration*turn;
  let active=false, generation=0, revealTimer, scares=0;

  function reset() {
    generation++;
    active=false;
    clearTimeout(revealTimer);
    layer.getAnimations({subtree:true}).forEach(animation=>animation.cancel());
    layer.replaceChildren();
    header.classList.remove('brand-playing','brand-eyes','brand-running');
  }

  window.addEventListener('resize',()=>{if(active)reset();},{passive:true});
  reduced.addEventListener?.('change',()=>{if(motionOff())reset();});
  button.addEventListener('click',()=>{
    if(active || header.classList.contains('brand-walking'))return;
    const token=++generation;
    active=true;
    header.classList.add('brand-eyes');
    if(motionOff()) {revealTimer=setTimeout(reset,850);return;}
    const targets=[...header.querySelectorAll('[data-brand-hide]')]
      .filter(el=>el.getClientRects().length && el.offsetWidth>=25);
    if(!targets.length){revealTimer=setTimeout(reset,550);return;}
    const attempt=++scares;
    const sitOut=attempt===5;
    const duration=sitOut?turnTime:normalDuration+(attempt-1)*650;
    if(sitOut)scares=0;
    header.classList.add('brand-playing');
    revealTimer=setTimeout(async()=>{
      if(token!==generation || motionOff()){reset();return;}
      const area=layer.getBoundingClientRect();
      header.classList.add('brand-running');
      const journeys=letters.map((letter,i)=>{
        const start=letter.getBoundingClientRect();
        const target=targets[i%targets.length].getBoundingClientRect();
        const actor=letter.cloneNode(true);
        actor.classList.add('brand-actor');
        actor.setAttribute('aria-hidden','true');
        actor.style.left=`${start.left-area.left}px`;
        actor.style.top=`${start.top-area.top}px`;
        actor.style.width=`${start.width}px`;
        actor.style.height=`${start.height}px`;
        const typography=getComputedStyle(letter);
        actor.style.font=typography.font;
        actor.style.letterSpacing=typography.letterSpacing;
        layer.append(actor);
        const x=target.left+target.width/2-start.left-start.width/2;
        const y=target.top+target.height/2-start.top-start.height/2;
        const right=target.left<area.left+area.width*.48?1:-1;
        const peek=x+right*(target.width/2+start.width*.31);
        const move=(dx,dy,scale=1,angle=0)=>`translate(${dx}px,${dy}px) rotate(${angle}deg) scale(${scale})`;
        const frames=[
          {transform:move(0,0),offset:0,easing:'ease-in-out'},
          {transform:move(-right*5,-3,1.05,-right*8),offset:.09,easing:'ease-in'},
          {transform:move(x*.48,-7+i%3*8,.86,right*12),offset:.24,easing:'ease-out'},
          {transform:move(x,y,.49),offset:.40},
          {transform:move(x,y,.49),offset:.46,easing:'ease-out'},
          {transform:move(peek,y-3,.68,right*10),offset:.55},
          {transform:move(peek,y-3,.68,right*10),offset:.59,easing:'ease-in-out'},
          {transform:move(x,y,.49),offset:.65,easing:'ease-in'},
          {transform:move(x*.46,3,.83,-right*6),offset:.81,easing:'ease-out'},
          {transform:move(0,0),offset:1}
        ];
        const trip=actor.animate(frames.filter(frame=>!sitOut || frame.offset<=turn).map(frame=>{
          const time=frame.offset<=turn?frame.offset*normalDuration:
            turnTime+(duration-turnTime)*(frame.offset-turn)/(1-turn);
          return {...frame,offset:time/duration};
        }),{duration,delay:i*58,fill:'both'});
        return trip.finished.catch(()=>{});
      });
      await Promise.all(journeys);
      if(token!==generation)return;
      if(sitOut)void protest([...layer.children].map(actor=>actor.getBoundingClientRect()));
      reset();
    },330);
  });
}
