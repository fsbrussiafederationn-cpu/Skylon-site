const reduced=matchMedia('(prefers-reduced-motion: reduce)');
const motionOff=()=>reduced.matches || document.body.classList.contains('v11reduce');

export function setupHeaderMusic({header,brand,radio,canvas,playerCanvas,protest}) {
  const drawing=canvas.getContext('2d');
  const playerDrawing=playerCanvas.getContext('2d');
  const playerPanel=playerCanvas.closest('.music-console');
  let context, analyser, frequencies, frame=0, bass=0, displayBass=0, playerVisible=false;

  function resize(surface) {
    const rect=surface.getBoundingClientRect();
    const scale=Math.min(2,window.devicePixelRatio || 1);
    surface.width=Math.max(1,Math.round(rect.width*scale));
    surface.height=Math.max(1,Math.round(rect.height*scale));
    return rect.width>0 && rect.height>0;
  }
  new ResizeObserver(()=>resize(canvas)).observe(brand);
  new ResizeObserver(()=>{
    playerVisible=resize(playerCanvas);
    if(!playerVisible) playerPanel.style.removeProperty('--music-bass-glow');
  }).observe(playerCanvas);
  resize(canvas);

  function stopBars() {
    cancelAnimationFrame(frame);frame=0;bass=displayBass=0;
    drawing?.clearRect(0,0,canvas.width,canvas.height);
    playerDrawing?.clearRect(0,0,playerCanvas.width,playerCanvas.height);
    playerPanel.style.removeProperty('--music-bass-glow');
  }

  function draw(target,surface,hz,count,player=false) {
    if(!target) return;
    const {width,height}=surface;
    const step=width/count;
    target.clearRect(0,0,width,height);
    if(displayBass>.03){
      const glow=target.createRadialGradient(width*.49,height*.83,0,width*.49,height*.83,width*.53);
      glow.addColorStop(0,`rgba(153,89,255,${displayBass*.42})`);
      glow.addColorStop(1,'rgba(153,89,255,0)');
      target.fillStyle=glow;
      target.fillRect(0,0,width,height);
    }
    const fade=player ? .24+displayBass*.47 : .16+displayBass*.34;
    target.fillStyle=`rgba(188,151,255,${fade})`;
    for(let i=0;i<count;i++){
      const bin=Math.max(1,Math.floor((45*2**(i/(count-1)*4.6))/hz));
      const value=frequencies[bin]/255;
      const bar=Math.max(1,height*(value**1.8)*.72);
      target.fillRect(i*step+step*.17,height-bar,step*.65,bar);
    }
  }

  function bars() {
    frame=0;
    if(!analyser || radio.paused || document.hidden || motionOff())return stopBars();
    analyser.getByteFrequencyData(frequencies);
    const hz=context.sampleRate/analyser.fftSize;
    const startBin=Math.ceil(35/hz), endBin=Math.floor(165/hz);
    let sum=0;
    for(let i=startBin;i<=endBin;i++)sum+=(frequencies[i]/255)**2;
    const energy=Math.sqrt(sum/(endBin-startBin+1));
    bass+=(energy-bass)*.035;
    const intensity=Math.min(1,Math.max(0,(energy-.24)*.95+Math.max(0,energy-bass)*1.5));
    displayBass+=(intensity-displayBass)*(intensity>displayBass?.28:.12);
    draw(drawing,canvas,hz,Math.max(10,Math.min(26,Math.round(canvas.width/14))));
    if(playerVisible){
      draw(playerDrawing,playerCanvas,hz,Math.max(20,Math.min(54,Math.round(playerCanvas.width/17))),true);
      playerPanel.style.setProperty('--music-bass-glow',(displayBass*.72).toFixed(3));
    }
    frame=requestAnimationFrame(bars);
  }

  function kickBars() {
    if(!frame && analyser && !radio.paused && !document.hidden && !motionOff())frame=requestAnimationFrame(bars);
  }

  function enableAnalysis() {
    if((!drawing && !playerDrawing) || motionOff())return;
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
