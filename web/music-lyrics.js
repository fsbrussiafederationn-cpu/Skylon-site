const catalogue = {
  'save-that-shit':51457,
  routine:18232576,
  'madk1d-tak-pohuy':18275393,
  'icegergert-mat-imperatritsa':33738807,
  'madk1d-temnyi-prints-ty-che-obidelas':18741415,
  'serebro-slomana':5095331,
  bulletproof:38610737,
  'xxxmanera-skazhi':22690449,
  'karta-v-bloke':39489997,
  'toxics-hurtz':5747146,
  'big-dawgs':23911511,
  'polka-yasmi-omut':36898563,
  'last-christmas':7518169,
  'troetochie-chto-takoe-lyubov':24474554,
  'big-baby-tape-topboy':31584426,
  'rockabye-x-mylancore':5618464,
  'cupreous-nicotine':8984677
};

// Match the uploaded edit's vocal cues to the timestamps of the source recording.
// Blank cues end a verse where the edit cuts to an instrumental section.
const rockabyeEdit = [
  [.92,37.53],[4.52,41.73],[6.8,43.98],[9.28,47.15],[12.58,51.65],
  [14.54,53.87],[17.68,56.42],[20.66,60.11],[21.88,61.51],[25.02,64.74],
  [25.86,66.26],[28.4],
  [58.22,104.38],[59.96,106.38],[61.7,108.4],[63.8,110.73],[65.68,113.07],
  [67.42,114.96],[68.74,116.76],[70.58,119.11],[71.86,120.74],
  [73.1,122.42],[76.52,126.27],[78.5,128.81],[80.3],
  [81.82,131.75],[85.88,137.23],[89,140.39],[89.9,142.35],
  [92.64,144.86],[93.9,146.81],[97.25],
  [116.64,173.45],[118.46,175.7],[120,177.61],[121.62,169.82],
  [123.3,171.73],[124.72,173.45],[126.3,175.7],[127.88,177.61],
  [129.96,122.42],[132.52,126.27],[134.54,128.81],[137.32,131.75],
  [140.2,135.78],[141.94,137.23],[145,140.39],[145.88,142.35],
  [148.72,144.86],[149.92,146.81],[157.6]
];

const instrumentals = new Set([
  'jmhbm-conceited',
  'alex-morgan-trap-beat',
  'alex-morgan-neon-synthwave-phonk',
  'holizna-pantheon',
  'kevin-macleod-lewis-and-dekalb'
]);

const timestamp = /\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]/g;
const timedLine = /^\s*((?:\[\d{1,3}:\d{2}(?:[.:]\d{1,3})?\]\s*)+)(.*)$/;

function parseLrc(value) {
  const offset = Number(value.match(/^\s*\[offset\s*:\s*([+-]?\d+)\]/im)?.[1] || 0)/1000;
  const cues = new Map();
  for (const line of value.split(/\r?\n/)) {
    const match=line.match(timedLine);
    if (!match) continue;
    const text = match[2].replace(/<\d{1,3}:\d{2}(?:[.:]\d{1,3})?>/g,'').trim();
    for (const [,minutes,seconds,fraction] of match[1].matchAll(timestamp)) {
      if (Number(seconds)>=60) continue;
      const at = Math.max(0,Number(minutes)*60+Number(seconds)+Number('0.'+(fraction||0))-offset);
      const previous = cues.get(at);
      if (!previous || (text && previous!==text)) cues.set(at,previous ? previous+'\n'+text : text);
    }
  }
  return [...cues].sort(([a],[b])=>a-b).map(([time,text])=>({time,text}));
}

function adaptRockabye(source) {
  const lines=new Map(source.map(({time,text})=>[Math.round(time*100),text]));
  const cues=rockabyeEdit.map(([time,original])=>({
    time,text:original===undefined?'':lines.get(Math.round(original*100))
  }));
  return cues.some(cue=>cue.text===undefined)?[]:cues;
}

export function setupMusicLyrics(root,cover) {
  const viewport = cover.querySelector('[data-lyrics="viewport"]');
  const list = cover.querySelector('[data-lyrics="lines"]');
  const status = cover.querySelector('[data-lyrics="status"]');
  const retry = cover.querySelector('[data-lyrics="retry"]');
  const cache = new Map();
  let selected, pending, position=0, cues=[], rows=[], active=-2, centered;

  function state(name,message='') {
    cover.dataset.lyricsState=name;
    const plain=name==='plain';
    viewport.hidden=name!=='synced' && !plain;
    if (plain) viewport.tabIndex=0;
    else viewport.removeAttribute('tabindex');
    retry.hidden=name!=='error';
    status.textContent=message;
    status.hidden=!message;
  }

  function center() {
    if (!centered || !viewport.clientHeight) return;
    const y = (viewport.clientHeight-centered.offsetHeight)/2-centered.offsetTop;
    list.style.setProperty('--lyrics-y',y+'px');
  }

  function sync(time) {
    position=time;
    if (!cues.length) return;
    const index=cues.findLastIndex(cue=>cue.time<=time);
    if (index===active) return;
    const current=rows[index];
    rows[active]?.removeAttribute('aria-current');
    current?.setAttribute('aria-current','true');
    active=index;
    centered=current||rows.slice(index+1).find(Boolean)||rows.findLast(Boolean);
    center();
  }

  function render(result) {
    cues=result.cues;
    active=-2;
    list.replaceChildren();
    rows=result.lines.map(text=>{
      if (!text) return null;
      const row=document.createElement('li');
      row.textContent=text;
      if (cues.length) row.className='music-lyric-line';
      list.append(row);
      return row;
    });
    const kind=cues.length?'synced':rows.length?'plain':result.instrumental?'instrumental':'missing';
    state(kind,({plain:'Текст без синхронизации',instrumental:'Инструментальный трек',missing:'Текст для этой версии пока недоступен'})[kind]||'');
    viewport.scrollTop=0;
    sync(position);
  }

  async function load() {
    const id=catalogue[selected?.slug];
    if (!id || pending || cache.has(id) || !root.classList.contains('active')) return;
    const remix=selected.slug==='rockabye-x-mylancore';
    const controller=new AbortController();
    pending=controller;
    const timeout=setTimeout(()=>controller.abort(),8000);
    state('loading','Загружаем текст…');
    try {
      const response=await fetch('https://lrclib.net/api/get/'+id,{signal:controller.signal});
      if (!response.ok) throw new Error('Lyrics request failed');
      const data=await response.json();
      if (pending!==controller) return;
      const source=typeof data.syncedLyrics==='string' ? parseLrc(data.syncedLyrics) : [];
      const parsed=remix ? adaptRockabye(source) : source;
      const timed=parsed.some(cue=>cue.text);
      const lines=timed ? parsed.map(cue=>cue.text) :
        (!remix && typeof data.plainLyrics==='string' ? data.plainLyrics.trim().split(/\r?\n/).filter(Boolean) : []);
      const result={cues:timed?parsed:[],lines,instrumental:data.instrumental===true};
      cache.set(id,result);
      render(result);
    } catch {
      if (pending===controller) state('error','Текст временно недоступен');
    } finally {
      clearTimeout(timeout);
      if (pending===controller) pending=null;
    }
  }

  function select(track) {
    pending?.abort();
    pending=null;
    selected=track;
    position=0;
    cues=[];
    rows=[];
    centered=null;
    list.replaceChildren();
    list.style.removeProperty('--lyrics-y');
    const id=catalogue[track.slug];
    if (cache.has(id)) render(cache.get(id));
    else if (id) {
      state('loading','Загружаем текст…');
      void load();
    } else if (instrumentals.has(track.slug)) state('instrumental','Инструментальный трек');
    else state('missing','Текст для этой версии пока недоступен');
  }

  retry.addEventListener('click',()=>void load());
  const layout=new ResizeObserver(center);
  layout.observe(viewport);
  layout.observe(list);
  new MutationObserver(()=>{
    if (cover.dataset.lyricsState==='loading') void load();
    center();
  }).observe(root,{attributes:true,attributeFilter:['class']});

  return {select,sync};
}
