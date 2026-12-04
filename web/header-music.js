import { bandLevel, bassEnergy, followLevel, setupMusicSpectrum } from './music-spectrum.js';

const reduced=matchMedia('(prefers-reduced-motion: reduce)');
const motionOff=()=>reduced.matches || document.body.classList.contains('v11reduce');

export function setupHeaderMusic({header,brand,radio,canvas,playerCanvas,protest}) {
  const drawing=canvas.getContext('2d');
  const drawPlayer=setupMusicSpectrum(playerCanvas);
  const playerPanel=playerCanvas.closest('.music-console');
  const spectrumStage=playerCanvas.parentElement;
  let context, analyser, frequencies, hz, headerGlow, headerBars;
  let frame=0, displayBass=0, playerSized=false, playerInView=false, lastDraw=0;

  function resize(surface) {
    const rect=surface.getBoundingClientRect();
    const scale=Math.min(2,window.devicePixelRatio || 1);
    const width=Math.max(1,Math.round(rect.width*scale));
    const height=Math.max(1,Math.round(rect.height*scale));
    if(surface.width!==width) surface.width=width;
    if(surface.height!==height) surface.height=height;
    return rect.width>0 && rect.height>0;
  }
  function resizeHeader() {
    resize(canvas);
    if(!drawing)return;
    const {width,height}=canvas;
    const count=Math.max(10,Math.min(26,Math.round(width/14)));
    headerBars=Array.from({length:count},(_,i)=>({frequency:52*2**(i/(count-1)*5.35),level:0}));
    headerGlow=drawing.createRadialGradient(width*.49,height*.83,0,width*.49,height*.83,width*.53);
    headerGlow.addColorStop(0,'#9959ff9c');
    headerGlow.addColorStop(1,'#9959ff00');
  }
  new ResizeObserver(resizeHeader).observe(brand);
  new ResizeObserver(()=>{
    playerSized=resize(playerCanvas);
    if(playerSized) drawPlayer();
  }).observe(playerCanvas);
  new IntersectionObserver(([entry])=>{
    playerInView=entry.isIntersecting;
    if (!playerInView) spectrumStage.style.removeProperty('--music-bass-glow');
    else if (!frame && playerSized) drawPlayer();
  }).observe(playerCanvas);
  resizeHeader();

  function stopBars() {
    cancelAnimationFrame(frame);frame=lastDraw=displayBass=0;
    for (const bar of headerBars??[]) bar.level=0;
    drawing?.clearRect(0,0,canvas.width,canvas.height);
    if(playerSized && playerInView) drawPlayer();
    spectrumStage.style.removeProperty('--music-bass-glow');
  }

  function drawHeader(elapsed) {
    const {width,height}=canvas;
    const step=width/headerBars.length;
    drawing.clearRect(0,0,width,height);
    drawing.globalAlpha=displayBass*.65;
    drawing.fillStyle=headerGlow;
    drawing.fillRect(0,0,width,height);
    drawing.globalAlpha=.22+displayBass*.29;
    drawing.fillStyle='#be9bff';
    for(let i=0;i<headerBars.length;i++){
      const bar=headerBars[i];
      bar.level=followLevel(bar.level,bandLevel(frequencies,hz,bar.frequency),elapsed,.038,.15);
      const size=Math.max(1,height*(bar.level**1.75)*.68);
      drawing.fillRect(i*step+step*.19,height-size,step*.62,size);
    }
    drawing.globalAlpha=1;
  }

  function bars(now) {
    if(!analyser || radio.paused || document.hidden || motionOff())return stopBars();
    frame=requestAnimationFrame(bars);
    if(lastDraw && now-lastDraw<30)return;
    const elapsed=lastDraw?Math.min(.10,(now-lastDraw)/1000):.034;
    lastDraw=now;
    analyser.getByteFrequencyData(frequencies);
    displayBass=followLevel(displayBass,bassEnergy(frequencies,hz),elapsed,.03,.22);
    drawHeader(elapsed);
    if(playerSized && playerInView){
      drawPlayer(frequencies,hz,displayBass,elapsed);
      spectrumStage.style.setProperty('--music-bass-glow',(displayBass*.78).toFixed(2));
    }
  }

  function kickBars() {
    if(!frame && analyser && !radio.paused && !document.hidden && !motionOff())frame=requestAnimationFrame(bars);
  }

  function enableAnalysis() {
    if(!drawing || motionOff())return;
    if(analyser){
      if(context.state==='running')kickBars();
      else void context.resume().then(kickBars).catch(()=>{});
      return;
    }
    const Audio=window.AudioContext || window.webkitAudioContext;
    if(!Audio)return;
    try {
      context??=new Audio();
      const attach=()=>{
        // Attach only after resume so autoplay never becomes silent behind a suspended context.
        if(analyser || context.state!=='running')return;
        analyser=context.createAnalyser();
        analyser.fftSize=2048;
        analyser.smoothingTimeConstant=.36;
        hz=context.sampleRate/analyser.fftSize;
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

  radio.addEventListener('play',kickBars);
  radio.addEventListener('pause',stopBars);
  radio.addEventListener('ended',stopBars);
  playerPanel.addEventListener('pointerdown',()=>{
    if(!radio.paused)enableAnalysis();
  },{once:true});
  document.addEventListener('visibilitychange',()=>document.hidden?stopBars():kickBars());
  reduced.addEventListener('change',()=>motionOff()?stopBars():enableAnalysis());
  new MutationObserver(()=>motionOff()?stopBars():kickBars()).observe(document.body,{attributes:true,attributeFilter:['class']});
  setupLetters(header,brand,protest);
  return enableAnalysis;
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
  const scenePlaying=()=>document.body.classList.contains('nicotine-track');
  new MutationObserver(()=>{if(active && scenePlaying())reset();}).observe(document.body,{attributes:true,attributeFilter:['class']});
  button.addEventListener('click',()=>{
    if(active || scenePlaying() || header.classList.contains('brand-walking'))return;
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
