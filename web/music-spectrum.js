export function bassEnergy(frequencies,hz) {
  let power=0, peak=0, bins=0;
  for (let bin=Math.max(1,Math.ceil(35/hz));bin<=Math.min(frequencies.length-1,Math.floor(165/hz));bin++) {
    const level=frequencies[bin]/255;
    power+=level*level;
    peak=Math.max(peak,level);
    bins++;
  }
  const energy=bins ? .72*Math.sqrt(power/bins)+.28*peak : 0;
  return Math.min(1,Math.max(0,(energy-.19)/.67));
}

export function followLevel(previous,next,elapsed,attack=.036,decay=.19) {
  return previous+(next-previous)*(1-Math.exp(-elapsed/(next>previous?attack:decay)));
}

export function bandLevel(frequencies,hz,frequency) {
  const first=Math.max(1,Math.round(frequency*.86/hz));
  const last=Math.min(frequencies.length-1,Math.round(frequency*1.16/hz));
  let peak=0;
  for (let bin=first;bin<=last;bin++) peak=Math.max(peak,frequencies[bin]);
  return peak/255;
}

// Draw a resting pattern once. Frequency samples provide all live motion.
export function setupMusicSpectrum(canvas) {
  const drawing=canvas.getContext('2d');
  if (!drawing) return ()=>{};
  let width, height, base, step, glow, wave, reflection, bars, phase=0;

  function geometry() {
    ({width,height}=canvas);
    const count=21;
    base=height*.77;
    step=width/count;
    glow=drawing.createRadialGradient(width*.5,base,0,width*.5,base,width*.48);
    glow.addColorStop(0,'#8641f681');
    glow.addColorStop(.42,'#4e56ff28');
    glow.addColorStop(1,'#214ccb00');
    wave=drawing.createLinearGradient(0,0,width,0);
    for (const [stop,color] of [[0,'#497dff00'],[.17,'#54caff'],[.5,'#dc9cff'],[.83,'#54caff'],[1,'#497dff00']]) {
      wave.addColorStop(stop,color);
    }
    reflection=drawing.createLinearGradient(0,base,0,height);
    reflection.addColorStop(0,'#a5a9ff6b');
    reflection.addColorStop(1,'#a5a9ff00');
    bars=Array.from({length:count},(_,i)=>{
      const center=1-Math.abs(2*i/(count-1)-1);
      const hue=199+Math.round(center**1.5*77);
      const fill=drawing.createLinearGradient(0,0,0,base);
      fill.addColorStop(0,`hsl(${hue} 100% 66% / .91)`);
      fill.addColorStop(.8,`hsl(${hue} 89% 55% / .55)`);
      fill.addColorStop(1,`hsl(${hue} 100% 81% / .9)`);
      return {
        x:(i+.21)*step,
        rest:.062+center**2*.15+Math.sin(i*1.76)**2*.038,
        response:.30+center*.26,
        center,
        level:0,
        frequency:53*2**((1-center)*6.15+(i<count/2?.36:0)),
        rim:`hsl(${hue} 100% 84%)`,
        fill
      };
    });
  }

  return function drawSpectrum(frequencies,hz,bass=0,elapsed=0) {
    if (canvas.width!==width || canvas.height!==height) geometry();
    phase=frequencies ? (phase+elapsed*2.2*bass)%(Math.PI*2) : 0;
    for (const bar of bars) {
      bar.level=frequencies ? followLevel(bar.level,bandLevel(frequencies,hz,bar.frequency),elapsed,.046,.16) : 0;
    }
    drawing.clearRect(0,0,width,height);
    drawing.fillStyle=glow;
    drawing.globalAlpha=.54+.46*bass;
    drawing.fillRect(0,0,width,height);
    drawing.globalAlpha=1;
    const pixel=Math.max(1,width/550);
    drawing.strokeStyle=wave;
    drawing.beginPath();
    drawing.moveTo(0,base-height*.14);
    let previousY=base-height*.14;
    for (const bar of bars) {
      const x=bar.x+step*.29;
      const movement=bar.level*.12+bar.center*bass*.12;
      const y=base-height*(.24+.09*Math.sin(x/width*Math.PI*5.2-.8+phase)+movement);
      drawing.bezierCurveTo(x-step*.55,previousY,x-step*.45,y,x,y);
      previousY=y;
    }
    drawing.lineTo(width,base-height*.14);
    drawing.lineWidth=pixel*(4+bass*3);
    drawing.globalAlpha=.14+bass*.14;
    drawing.stroke();
    drawing.lineWidth=pixel*(1+bass*.35);
    drawing.globalAlpha=.70+.30*bass;
    drawing.stroke();
    drawing.globalAlpha=1;
    drawing.fillStyle=wave;
    drawing.fillRect(0,base,width,pixel);
    for (const bar of bars) {
      const size=height*(bar.rest+bar.response*bar.level**1.8+.08*bar.center*bass);
      drawing.fillStyle=bar.fill;
      drawing.strokeStyle=bar.rim;
      drawing.beginPath();
      if (drawing.roundRect) drawing.roundRect(bar.x,base-size,step*.58,size,step*.12);
      else drawing.rect(bar.x,base-size,step*.58,size);
      drawing.fill();
      drawing.stroke();
      drawing.fillStyle=reflection;
      drawing.fillRect(bar.x,base+pixel*2,step*.58,Math.min(height-base,size*.32));
    }
  };
}
