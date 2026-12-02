export const TEAM_RGG = 'team_rgg';
export const TEAM_RGG_DURATION = 6800;

const rimStart = 230, rimHit = 610;
const coreStart = 740, coreHit = 1170;
const crestStart = 1420;
const leafStart = 1090, leafInterval = 170;
const stampStart = 3740, stampHit = 4140;
const plaqueStart = 4250, plaqueHit = 4620;
const sealStart = 4680, flareStart = 5210;

// Build the laurel from its base, alternating sides at each height.
const leafPositions = [
  [39,63,-28], [31,58,-18], [25,51,3],
  [21,44,21], [20,36,39], [24,29,59], [29,23,71]
];

export function teamRggForge(art) {
  const leaves = leafPositions.flatMap(([x,y,angle],row)=>[false,true].map((right,side)=>{
    const delay = leafStart+(row*2+side)*leafInterval;
    const mirrored = right ? 180-angle : angle;
    return `<i class="team-rgg-leaf" style="--x:${right?100-x:x}%;--y:${y}%;--angle:${mirrored}deg;
      --from:${right?82:-82}px;--twist:${right?-48:48}deg;--delay:${delay}ms"></i>`;
  })).join('');
  return `<div class="team-rgg-forge" style="--shot:${TEAM_RGG_DURATION}ms;--rim-start:${rimStart}ms;--rim-hit:${rimHit}ms;
    --core-start:${coreStart}ms;--core-hit:${coreHit}ms;--crest-start:${crestStart}ms;
    --stamp-start:${stampStart}ms;--stamp-hit:${stampHit}ms;--plaque-start:${plaqueStart}ms;--plaque-hit:${plaqueHit}ms;
    --seal-start:${sealStart}ms;--flare-start:${flareStart}ms">
    <div class="team-rgg-halo" aria-hidden="true"></div>
    <div class="team-rgg-rays" aria-hidden="true"></div>
    <div class="team-rgg-camera">
      <div class="team-rgg-rim" aria-hidden="true"></div>
      <div class="team-rgg-core" aria-hidden="true"></div>
      <div class="team-rgg-crests" aria-hidden="true"><i></i><i></i></div>
      <div class="team-rgg-stems" aria-hidden="true"><i></i><i></i></div>
      <div class="team-rgg-laurel" aria-hidden="true">${leaves}</div>
      <div class="team-rgg-stamp" aria-hidden="true"><i></i><i></i><i></i></div>
      <div class="team-rgg-impact" aria-hidden="true"></div>
      <div class="team-rgg-plaque" aria-hidden="true"><i></i></div>
      <div class="team-rgg-seal">${art}</div>
      <div class="team-rgg-sweep" aria-hidden="true"></div>
    </div>
  </div>`;
}

const noiseCache = new WeakMap();

function soundTexture(context) {
  const cached = noiseCache.get(context);
  if (cached) return cached;
  const buffer = context.createBuffer(1,Math.ceil(context.sampleRate*.95),context.sampleRate);
  const channel = buffer.getChannelData(0);
  let seed = 0x7f4a7c15;
  for (let i=0;i<channel.length;i++) {
    seed ^= seed<<13;
    seed ^= seed>>>17;
    seed ^= seed<<5;
    channel[i]=(seed>>>0)/0x80000000-1;
  }
  noiseCache.set(context,buffer);
  return buffer;
}

export function playTeamRggFanfare(context,elapsedMs=0) {
  if (!context || context.state!=='running') return ()=>{};
  const now = context.currentTime;
  const start = now+.022-elapsedMs/1000;
  const mix = context.createGain();
  const compressor = context.createDynamicsCompressor();
  mix.gain.value = .94;
  compressor.threshold.value = -12;
  compressor.knee.value = 12;
  compressor.ratio.value = 3.2;
  compressor.attack.value = .003;
  compressor.release.value = .13;
  mix.connect(compressor).connect(context.destination);
  const playing = new Map();

  function disconnectMix() {
    mix.disconnect();
    compressor.disconnect();
  }

  function attach(source,at,duration,volume,attack,filter) {
    const envelope = context.createGain();
    const end = at+duration;
    envelope.gain.setValueAtTime(.0001,at);
    envelope.gain.exponentialRampToValueAtTime(volume,at+attack);
    envelope.gain.exponentialRampToValueAtTime(.0001,end);
    (filter ? source.connect(filter) : source).connect(envelope).connect(mix);
    const disconnect = ()=>{
      source.disconnect();
      filter?.disconnect();
      envelope.disconnect();
    };
    playing.set(source,disconnect);
    source.onended = ()=>{
      disconnect();
      playing.delete(source);
      if (!playing.size) disconnectMix();
    };
    source.start(at);
    source.stop(end+.014);
  }

  function tone(offset,frequency,duration,volume,{shape='sine',attack=.045,endFrequency=frequency,wave}={}) {
    const at = start+offset;
    if (at<now) return;
    const source = context.createOscillator();
    if (wave) source.setPeriodicWave(wave);
    else source.type = shape;
    source.frequency.setValueAtTime(frequency,at);
    source.frequency.exponentialRampToValueAtTime(endFrequency,at+duration*.87);
    attach(source,at,duration,volume,attack);
  }

  function sweep(offset,duration,volume,from,to,attack=.014) {
    const at = start+offset;
    if (at<now) return;
    const source = context.createBufferSource();
    source.buffer = soundTexture(context);
    const filter = context.createBiquadFilter();
    filter.type = 'bandpass';
    filter.Q.value = 1.15;
    filter.frequency.setValueAtTime(from,at);
    filter.frequency.exponentialRampToValueAtTime(to,at+duration*.86);
    attach(source,at,duration,volume,attack,filter);
  }

  function strike(offset,weight=1) {
    tone(offset,145,.47,.29*weight,{shape:'triangle',attack:.008,endFrequency:48});
    sweep(offset,.19,.3*weight,3200,540,.004);
    tone(offset,493,.38,.119*weight,{attack:.004});
    tone(offset+.009,1138,.28,.09*weight,{attack:.003});
    tone(offset+.014,1820,.23,.053*weight,{attack:.004});
  }

  const brass = context.createPeriodicWave(
    new Float32Array(7),new Float32Array([0,1,.48,.29,.15,.07,.02])
  );
  tone(.08,73.42,5.1,.089,{shape:'triangle',attack:.36,endFrequency:69.29});
  sweep(.09,.65,.22,480,2300,.17);
  strike(rimHit/1000,.83);
  sweep(coreStart/1000,.46,.18,3800,760,.11);
  strike(coreHit/1000,.76);
  sweep(1.74,.83,.26,430,3300,.23);

  for (let step=0;step<leafPositions.length*2;step++) {
    const offset=(leafStart+step*leafInterval+205)/1000;
    const note=(step%2 ? 484 : 670)+step*17;
    sweep(offset,.12,.17,4800,1200,.004);
    tone(offset,note,.23,.09,{attack:.005});
    tone(offset,note*2.39,.14,.035,{attack:.004});
  }

  sweep(stampStart/1000,.42,.29,3200,630,.09);
  strike(stampHit/1000,1.27);
  sweep(plaqueStart/1000,.41,.19,2200,880,.077);
  strike(plaqueHit/1000,1.02);
  sweep(flareStart/1000-.21,.85,.25,720,6200,.19);
  strike(flareStart/1000,.89);
  for (const [seconds,note,volume] of [[4.83,155.56,.116],[5.16,233.08,.126],[5.26,311.13,.14],[5.42,466.16,.116],[5.52,622.25,.098]]) {
    tone(seconds,note,1.11,volume,{wave:brass,attack:.083});
    tone(seconds+.03,note*2.97,.91,.023,{attack:.030});
  }
  if (!playing.size) disconnectMix();

  return ()=>{
    for (const [source,disconnect] of playing) {
      source.onended=null;
      source.stop(context.currentTime);
      disconnect();
    }
    playing.clear();
    disconnectMix();
  };
}
