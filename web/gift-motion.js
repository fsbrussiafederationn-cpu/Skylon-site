const posed = (x,y,z,rx,ry,rz,s,light=1) => ({
  transform:`translate3d(${x}px,${y}px,${z}px) rotateX(${rx}deg) rotateY(${ry}deg) rotateZ(${rz}deg) scale(${s})`,
  filter:`brightness(${light})`
});
const rest=posed(0,0,0,0,0,0,1);
const motions = {
  shadow_dragon: [posed(-22,-8,-48,22,-52,-16,.84),posed(18,-24,90,-12,35,13,1.07,1.28)],
  astral_crown: [posed(0,13,-48,-33,5,-8,.88),posed(0,-27,85,23,62,6,1.08,1.35)],
  lunar_fox: [posed(-34,8,-40,0,-55,-12,.89),posed(21,-21,75,-14,14,11,1.04,1.18)],
  emerald_dragon: [posed(16,-9,12,17,48,9,.96,1.1),posed(-25,-12,92,-23,-43,-11,1.04,1.32)],
  void_chest: [posed(0,14,-65,38,0,0,.85),posed(0,-15,93,-24,0,0,1.08,1.38)],
  solar_fox: [posed(18,12,-30,10,42,16,.9),posed(-19,-30,106,-18,-30,-15,1.06,1.43)]
};
function motionFor(code) {
  if (Object.hasOwn(motions,code)) return motions[code];
  let n=2166136261;
  for (const c of code) n=Math.imul(n^c.codePointAt(0),16777619)>>>0;
  const direction=n&1?1:-1;
  return [
    posed(direction*(12+n%17),7,-24-n%31,8+n%21,direction*(24+n%35),direction*(6+n%11),.89),
    posed(-direction*(8+n%20),-12-n%19,34+n%41,-9-n%22,-direction*(16+n%38),-direction*(5+n%13),1.03,1.16+n%14/100)
  ];
}
export function giftMotion(dialog) {
  let active, video;
  const cancel=()=>{
    active?.cancel();
    active=null;
    video?.pause();
    video?.remove();
    video=null;
  };
  const reduced=matchMedia('(prefers-reduced-motion: reduce)');
  dialog.addEventListener('close',cancel);
  document.addEventListener('visibilitychange',()=>{if(document.hidden)cancel();});
  reduced.addEventListener?.('change',()=>{if(reduced.matches)cancel();});
  return code=>{
    cancel();
    if(!dialog.open||document.hidden||reduced.matches||localStorage.getItem('v11motion')==='1')return;
    const art=dialog.querySelector('.gd-art .giftart');
    if((code==='snop_hol' || code==='plush_pepe') && art) {
      const clip=document.createElement('video');
      clip.className='snop-video';
      clip.muted=true;
      clip.playsInline=true;
      clip.src=code==='plush_pepe'?'/web/gifts/plush-pepe.mp4':'/web/gifts/snop-hol.webm';
      clip.addEventListener('ended',()=>{if(video===clip)cancel();},{once:true});
      clip.addEventListener('error',()=>{if(video===clip)cancel();},{once:true});
      art.parentElement.append(clip);
      video=clip;
      void clip.play().catch(()=>{if(video===clip)cancel();});
      return;
    }
    if(!art?.animate)return;
    const [start,peak]=motionFor(code);
    active=art.animate([rest,{...start,offset:.28},{...peak,offset:.62},rest],{
      duration:1700+Array.from(code).reduce((sum,c)=>sum+c.codePointAt(0),0)%680,
      easing:'cubic-bezier(.28,.61,.28,1)'
    });
  };
}
