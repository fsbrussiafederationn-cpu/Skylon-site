export const TEAM_RGG = 'team_rgg';
export const TEAM_RGG_DURATION = 5200;

// The plate, stamp and light burst align with attacks in the supplied MP3.
const rimStart = 210, rimHit = 650;
const coreStart = 710, coreHit = 1120;
const crestStart = 990;
const leafStart = 990, leafInterval = 116;
const stampStart = 2830, stampHit = 3130;
const plaqueStart = 3160, plaqueHit = 3340;
const sealStart = 3405, flareStart = 3960;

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

const trackURL = '/web/achievements/team-rgg-ceremony.mp3';
const trackCache = new WeakMap();

export function loadTeamRggSound(context) {
  let track = trackCache.get(context);
  if (!track) {
    track = fetch(trackURL).then(response=>{
      if (!response.ok) throw Error('Team RGG soundtrack unavailable');
      return response.arrayBuffer();
    }).then(data=>context.decodeAudioData(data)).catch(error=>{
      trackCache.delete(context);
      throw error;
    });
    trackCache.set(context,track);
  }
  return track;
}

export function playTeamRggSound(context,track,elapsedMs) {
  const offset = Math.max(0,elapsedMs)/1000;
  if (context.state!=='running' || !track || offset>=track.duration) return null;
  const source = context.createBufferSource();
  const level = context.createGain();
  level.gain.value = .87;
  source.buffer = track;
  source.connect(level).connect(context.destination);
  let playing = true;
  function release() {
    if (!playing) return;
    playing = false;
    source.disconnect();
    level.disconnect();
  }
  source.onended = release;
  source.start(context.currentTime,offset);
  return ()=>{
    if (playing) source.stop();
    release();
  };
}
