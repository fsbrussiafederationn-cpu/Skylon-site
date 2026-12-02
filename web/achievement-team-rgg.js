export const TEAM_RGG = 'team_rgg';
export const TEAM_RGG_DURATION = 6550;

const leafStart = 900;
const leafInterval = 180;
const stampStart = 3700;
const stampHit = 4100;
const sealStart = 4390;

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
  return `<div class="team-rgg-forge" style="--stamp-start:${stampStart}ms;--stamp-hit:${stampHit}ms;--seal-start:${sealStart}ms">
    <div class="team-rgg-halo" aria-hidden="true"></div>
    <div class="team-rgg-rim" aria-hidden="true"></div>
    <div class="team-rgg-stems" aria-hidden="true"><i></i><i></i></div>
    <div class="team-rgg-laurel" aria-hidden="true">${leaves}</div>
    <div class="team-rgg-stamp" aria-hidden="true"><i></i><i></i><i></i></div>
    <div class="team-rgg-impact" aria-hidden="true"></div>
    <div class="team-rgg-seal">${art}</div>
    <div class="team-rgg-sweep" aria-hidden="true"></div>
  </div>`;
}

export function playTeamRggFanfare(context,elapsedMs=0) {
  if (!context || context.state!=='running') return ()=>{};
  const now = context.currentTime;
  const start = now+.022-elapsedMs/1000;
  const mix = context.createGain();
  mix.gain.value = .92;
  mix.connect(context.destination);
  const playing = new Set();

  function attach(source,envelope,at,end) {
    source.connect(envelope).connect(mix);
    playing.add(source);
    source.onended = ()=>{
      source.disconnect();
      envelope.disconnect();
      playing.delete(source);
      if (!playing.size) mix.disconnect();
    };
    source.start(at);
    source.stop(end+.035);
  }

  function tone(offset,frequency,duration,volume,{shape='sine',attack=.045,endFrequency=frequency,wave}={}) {
    const at = start+offset;
    if (at<now) return;
    const source = context.createOscillator(), envelope = context.createGain();
    if (wave) source.setPeriodicWave(wave);
    else source.type = shape;
    source.frequency.setValueAtTime(frequency,at);
    source.frequency.exponentialRampToValueAtTime(endFrequency,at+duration*.87);
    envelope.gain.setValueAtTime(.0001,at);
    envelope.gain.exponentialRampToValueAtTime(volume,at+attack);
    envelope.gain.exponentialRampToValueAtTime(.0001,at+duration);
    attach(source,envelope,at,at+duration);
  }

  const brass = context.createPeriodicWave(
    new Float32Array(7),new Float32Array([0,1,.48,.29,.15,.07,.02])
  );
  // Low drum and slowly rising strings, written for this launch.
  tone(.10,118,.72,.24,{shape:'triangle',attack:.018,endFrequency:45});
  for (const [offset,note] of [[.33,98],[.54,146.83],[.74,195.99]]) {
    tone(offset,note,2.0,.072,{shape:'triangle',attack:.7,endFrequency:note*1.015});
  }

  // Every leaf has its own brief metal lock-in, alternating high and low.
  for (let step=0;step<leafPositions.length*2;step++) {
    const offset=(leafStart+step*leafInterval+200)/1000;
    const note=(step%2 ? 555 : 740)+step*13;
    tone(offset,note,.26,.085,{attack:.006});
    tone(offset,note*2.71,.13,.041,{attack:.004});
    tone(offset,159+step*3,.11,.054,{attack:.007,endFrequency:86});
  }

  tone(3.55,195.99,.53,.105,{wave:brass,attack:.11,endFrequency:293.66});

  // The press lands on the same beat as the visual stamp. Midrange overtones
  // carry the impact on phone speakers, with a shorter ring above the drum.
  const impact=stampHit/1000;
  tone(impact,171,.51,.31,{shape:'triangle',attack:.009,endFrequency:57});
  for (const [note,duration,volume] of [[420,.38,.16],[813,.43,.115],[1597,.29,.094],[2797,.19,.055]]) {
    tone(impact,note,duration,volume,{attack:.003});
  }
  for (const [offset,note,duration] of [[4.39,293.66,.57],[4.67,392,.61],[4.98,587.33,1.31]]) {
    tone(offset,note,duration,.135,{wave:brass,attack:.075});
  }
  for (const [index,note] of [293.66,349.23,440,587.33,880].entries()) {
    tone(4.46+index*.047,note,1.66,.061,{shape:'triangle',attack:.10});
    tone(4.46+index*.047,note*2.91,1.02,.022,{attack:.023});
  }
  if (!playing.size) mix.disconnect();

  return ()=>{
    for (const source of playing) {
      source.onended=null;
      source.stop(context.currentTime);
      source.disconnect();
    }
    playing.clear();
    mix.disconnect();
  };
}
