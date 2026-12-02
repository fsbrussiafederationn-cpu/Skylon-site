export const TEAM_RGG = 'team_rgg';
export const TEAM_RGG_DURATION = 6250;

const leafStart = 900;
const leafInterval = 180;
const sealStart = 3700;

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
  return `<div class="team-rgg-forge">
    <div class="team-rgg-halo" aria-hidden="true"></div>
    <div class="team-rgg-rim" aria-hidden="true"></div>
    <div class="team-rgg-stems" aria-hidden="true"><i></i><i></i></div>
    <div class="team-rgg-laurel" aria-hidden="true">${leaves}</div>
    <div class="team-rgg-seal">${art}</div>
    <div class="team-rgg-sweep" aria-hidden="true"></div>
  </div>`;
}

export function playTeamRggFanfare(context) {
  if (!context || context.state!=='running') return ()=>{};
  const start = context.currentTime+.035;
  const mix = context.createGain();
  mix.gain.value = .63;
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
  tone(.10,86,.88,.18,{attack:.025,endFrequency:39});
  for (const [offset,note] of [[.33,98],[.54,146.83],[.74,195.99]]) {
    tone(offset,note,2.0,.046,{shape:'triangle',attack:.7,endFrequency:note*1.015});
  }

  // Every leaf has its own brief metal lock-in, alternating high and low.
  for (let step=0;step<leafPositions.length*2;step++) {
    const offset=(leafStart+step*leafInterval+200)/1000;
    const note=(step%2 ? 555 : 740)+step*13;
    tone(offset,note,.26,.049,{attack:.006});
    tone(offset,note*2.71,.13,.024,{attack:.004});
    tone(offset,129+step*3,.11,.036,{attack:.007,endFrequency:86});
  }

  for (const [offset,note,duration] of [[3.48,196,.50],[3.70,293.66,.56],[3.94,392,1.22],[4.30,440,.64],[4.62,587.33,1.38]]) {
    tone(offset,note,duration,.105,{wave:brass,attack:.11});
  }
  const impact=sealStart/1000+.24;
  tone(impact,103,.81,.24,{attack:.013,endFrequency:35});
  for (const [index,note] of [293.66,349.23,440,587.33,880].entries()) {
    tone(impact+index*.041,note,1.74,.049,{shape:'triangle',attack:.10});
    tone(impact+index*.041,note*3.017,1.15,.016,{attack:.023});
  }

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
