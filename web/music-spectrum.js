// The resting pattern is decorative. Only live audio data changes bar heights.
export function setupMusicSpectrum(canvas) {
  const drawing=canvas.getContext('2d');
  if (!drawing) return ()=>{};
  let width, height, base, step, glow, wave, bars;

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
        frequency:62*2**((1-center)*5.8+(i<count/2?.22:0)),
        rim:`hsl(${hue} 100% 84%)`,
        fill
      };
    });
  }

  return function drawSpectrum(frequencies,hz) {
    if (canvas.width!==width || canvas.height!==height) geometry();
    drawing.clearRect(0,0,width,height);
    drawing.fillStyle=glow;
    drawing.fillRect(0,0,width,height);
    const pixel=Math.max(1,width/550);
    drawing.strokeStyle=wave;
    drawing.beginPath();
    for (let i=0;i<=40;i++) {
      const x=width*i/40;
      const y=base-height*(.24+.14*Math.sin(i/40*Math.PI*5.2-.8));
      if (i===0) drawing.moveTo(x,y);
      else drawing.lineTo(x,y);
    }
    drawing.lineWidth=pixel*4;
    drawing.globalAlpha=.18;
    drawing.stroke();
    drawing.lineWidth=pixel;
    drawing.globalAlpha=1;
    drawing.stroke();
    drawing.fillStyle=wave;
    drawing.fillRect(0,base,width,pixel);
    for (const bar of bars) {
      const bin=Math.max(1,Math.round(bar.frequency/hz));
      const value=frequencies ? (frequencies[bin]||0)/255 : 0;
      const size=height*(bar.rest+bar.response*value**2.3);
      drawing.fillStyle=bar.fill;
      drawing.strokeStyle=bar.rim;
      drawing.beginPath();
      if (drawing.roundRect) drawing.roundRect(bar.x,base-size,step*.58,size,step*.12);
      else drawing.rect(bar.x,base-size,step*.58,size);
      drawing.fill();
      drawing.stroke();
      drawing.globalAlpha=.16;
      drawing.fillRect(bar.x,base+pixel*2,step*.58,size*.26);
      drawing.globalAlpha=1;
    }
  };
}
