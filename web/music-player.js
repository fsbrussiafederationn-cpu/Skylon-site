import { setupMusicLyrics } from './music-lyrics.js';
import { setupMusicVideo } from './music-video.js';
import { likedTracks } from './music-liked-tracks.js';

const likedBySlug=new Map(likedTracks.map(track=>[track.slug,track]));
const featured = [
  ['Lil Peep','Save That Shit','save-that-shit'],
  ['WhiteG','ROUTINE','routine'],
  ['madk1d','так похуй','madk1d-tak-pohuy'],
  ['ICEGERGERT','Мать императрица','icegergert-mat-imperatritsa'],
  ['madk1d, тёмный принц','ты че обиделась','madk1d-temnyi-prints-ty-che-obidelas'],
  ['SEREBRO','Сломана','serebro-slomana'],
  ['Megazvers, Don Tobol, Edgars Bukovskis','Bulletproof','bulletproof'],
  ['fortexe, qwzbtw0','Mania x Hardtekk','mania-x-hardtekk'],
  ['xxxmanera','Скажи мне кто ты','xxxmanera-skazhi'],
  ['главный герой','КАРТА В БЛОКЕ','karta-v-bloke'],
  ['shadowave','Flayday Chinatown','flayday-chinatown'],
  ['Toxi$','HURTZ','toxics-hurtz'],
  ['Hanumankind feat. Kalmi','Big Dawgs','big-dawgs'],
  ['JMHBM','Conceited','jmhbm-conceited','https://freemusicarchive.org/music/beat-mekanik/single/conceited/','CC BY 4.0'],
  ['Alex Morgan','Trap Beat','alex-morgan-trap-beat','https://freemusicarchive.org/music/alex-morgan/hip-hop-phonk-trap-beats/trap-beat/','CC BY 4.0'],
  ['Alex Morgan','Neon Synthwave Phonk for Cyberpunk Visuals','alex-morgan-neon-synthwave-phonk','https://freemusicarchive.org/music/alex-morgan/phonk-drift/neon-synthwave-phonk-for-cyberpunk-visuals/','CC BY 4.0'],
  ['HoliznaCC0','Pantheon','holizna-pantheon','https://freemusicarchive.org/music/holiznacc0/phonk-aura-farming/pantheon/','CC0 1.0'],
  ['Kevin MacLeod','Lewis and Dekalb','kevin-macleod-lewis-and-dekalb','https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1600027','CC BY 4.0'],
  ['Полка, YASMI','Омут','polka-yasmi-omut'],
  ['SKWLKR','Сирены','skwlkr-sireny'],
  ['Новогодние и Рождественские Песни','Last Christmas','last-christmas'],
  ['ТРОЕТОЧИЕ','ЧТО ТАКОЕ ЛЮБОВЬ','troetochie-chto-takoe-lyubov'],
  ['Big Baby Tape','TOPBOY','big-baby-tape-topboy'],
  ['AYTEEN, mdkprod, RXDA','ROCKABYE X MYLANCORE','rockabye-x-mylancore'],
  ['CUPREOUS','Nicotine','cupreous-nicotine']
].map(([artist,title,slug,source,license],i)=>({
  artist,title,slug,url:'/web/music/'+slug+'.mp3',tone:i%6,source,license,cover:likedBySlug.get(slug)?.cover,
  theme:({'last-christmas':'winter','cupreous-nicotine':'nicotine'})[slug]
}));

const icons = {
  play:'<path fill="currentColor" stroke="none" d="M8 4.8a1 1 0 0 0-1.5.9v12.6a1 1 0 0 0 1.5.9l11-6.3a1 1 0 0 0 0-1.8z"/>',
  pause:'<path d="M9 5v14m6-14v14" stroke-width="3"/>',
  previous:'<path d="M6 5v14m13-14L9 12l10 7z"/>',
  next:'<path d="M18 5v14M5 5l10 7-10 7z"/>',
  shuffle:'<path d="M3 6h2c5 0 6 12 11 12h5m-4-4 4 4-4 4M3 18h2c1.8 0 3-1.8 4-4m3-4c1-2.2 2.2-4 4-4h5m-4-4 4 4-4 4"/>',
  repeat:'<path d="M17 2l4 4-4 4M3 10V9a3 3 0 0 1 3-3h15M7 22l-4-4 4-4m14 0v1a3 3 0 0 1-3 3H3"/>',
  one:'<path d="M17 2l4 4-4 4M3 10V9a3 3 0 0 1 3-3h15M7 22l-4-4 4-4m14 0v1a3 3 0 0 1-3 3H3m8-7 1-1v4"/>',
  volume:'<path d="M11 5 6 9H3v6h3l5 4zm4 4a4 4 0 0 1 0 6m2-9a8 8 0 0 1 0 12"/>',
  mute:'<path d="M11 5 6 9H3v6h3l5 4zm5 5 5 5m0-5-5 5"/>',
  record:'<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="2"/><path d="M7 11a5 5 0 0 1 4-4m2 10a5 5 0 0 0 4-4"/>',
  search:'<circle cx="10.5" cy="10.5" r="5.5"/><path d="m15 15 4 4"/>',
  heart:'<path d="M12 20 4.7 12.8C-.7 7.4 7.2 1.7 12 7c4.8-5.3 12.7.4 7.3 5.8z"/>',
  more:'<path d="M4.5 12h.01m7.49 0h.01m7.49 0h.01" stroke-width="2.8"/>',
  chevron:'<path d="m9 5 7 7-7 7"/>',
  add:'<path d="M12 5v14M5 12h14"/>',
  remove:'<path d="m7 7 10 10M17 7 7 17"/>',
  external:'<path d="M13 5h6v6m0-6-9 9m7-1v6H5V7h6"/>'
};

const icon = name => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+icons[name]+'</svg>';
const preference = 'skylon.background-music';
const openerKey = 'skylon.music.openers';
const volumeKey = 'skylon.music.volume';
const optionsKey = 'skylon.music.order';

function read(key,fallback) {
  try { return JSON.parse(localStorage.getItem(key)) ?? fallback; } catch { return fallback; }
}

function save(key,value) {
  try { localStorage.setItem(key,JSON.stringify(value)); return true; } catch { return false; }
}

function shuffled(list) {
  const order=[...list];
  for (let i=order.length-1;i>0;i--) {
    const j=Math.floor(Math.random()*(i+1));
    [order[i],order[j]]=[order[j],order[i]];
  }
  return order;
}

function opener(previous) {
  const stored=read(openerKey,{});
  const urls=new Set(Array.isArray(stored.remaining)?stored.remaining:[]);
  const remaining=featured.filter(track=>urls.has(track.url));
  const available=remaining.length?remaining:featured;
  const candidates=available.filter(track=>track.url!==stored.last && track.url!==previous);
  const next=shuffled(candidates.length?candidates:available)[0];
  save(openerKey,{last:next.url,remaining:available.filter(track=>track!==next).map(track=>track.url)});
  return next;
}

function clock(value) {
  const seconds=Number.isFinite(value)?Math.max(0,Math.floor(value)):0;
  return Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0');
}

function link(url,label) {
  const anchor=document.createElement('a');
  anchor.href=url;
  anchor.textContent=label;
  anchor.target='_blank';
  anchor.rel='noopener';
  return anchor;
}

export function setupMusicPlayer({root,mini,radio,external,enableSpectrum,copyText,setTheme,onTrackChange}) {
  const find=name=>root.querySelector('[data-music="'+name+'"]');
  const controls=Object.fromEntries([
    'title','artist','status','cover','time','duration','seek','volume','mute','shuffle','repeat','up-next',
    'queue','playback-state','query','list','count','form','name','artist-input','url','credits','yandex','yandex-link',
    'preview','preview-close','preview-title','preview-frame','preview-link','favorite','copy-track','browse'
  ].map(name=>[name,find(name)]));
  const lyrics=setupMusicLyrics(root,controls.cover);
  const consolePanel=controls.cover.closest('.music-console');
  const backgroundVideo=setupMusicVideo(root,consolePanel,find('video'));
  const toggles=[...document.querySelectorAll('[data-sound-toggle]'),find('play'),mini.querySelector('[data-music="play"]')];
  const nextButtons=[find('next'),mini.querySelector('[data-music="next"]')];
  const miniTitle=mini.querySelector('[data-music="title"]');
  const miniArtist=mini.querySelector('[data-music="artist"]');
  const miniArt=mini.querySelector('.music-mini-art');
  const disc=find('disc');
  const queueDisclosure=controls.queue.closest('details');
  const actionDisclosure=controls['copy-track'].closest('details');
  const libraryHeading=root.querySelector('#music-library-title');
  const credits=controls.credits.closest('details');
  const session=navigator.mediaSession;
  const rows=new Map();
  const options=read(optionsKey,{});
  let shuffle=options.shuffle===true;
  let repeat=['off','all','one'].includes(options.repeat)?options.repeat:'all';
  let enabled=true;
  try { enabled=localStorage.getItem(preference)!=='off'; } catch {}
  const storedVolume=read(volumeKey,.45);
  let volume=Number.isFinite(storedVolume)?Math.min(1,Math.max(0,storedVolume)):.45;
  let unmuted=volume||.45;
  let awardAudioActive=false, videoAudioActive=false;
  let audio=radio, current, previous, account, personal=[], order=[], displayedQueue=[], query='', group='featured';
  let openingTrack=opener(), favorites=new Set();
  let request=0, activation, theme, errorText='';

  function setEnabled(value) {
    enabled=value;
    try { localStorage.setItem(preference,value?'on':'off'); } catch {}
  }

  function showTheme(value) {
    if (theme===value) return;
    theme=value;
    setTheme(value);
  }

  function rebuildOrder() {
    const tracks=current?.personal?personal:featured;
    order=shuffle && current?[current,...shuffled(tracks.filter(track=>track!==current))]:tracks;
  }

  function adjacent(direction,wrap=true) {
    if (!order.length) return null;
    const i=order.indexOf(current)+direction;
    return order[wrap?(i+order.length)%order.length:i];
  }

  function renderQueue() {
    const tracks=[];
    if (current && repeat==='one') tracks.push(current);
    else {
      for (let offset=1; offset<=Math.min(4,order.length); offset++) {
        const track=adjacent(offset,repeat==='all');
        if (!track) break;
        tracks.push(track);
      }
    }
    queueDisclosure.hidden=!tracks.length;
    controls['up-next'].textContent=tracks.length
      ? (repeat==='one'?'На повторе · ':'Далее · ')+tracks[0].title : '';
    if (tracks.length===displayedQueue.length && tracks.every((track,index)=>track===displayedQueue[index])) return;
    displayedQueue=tracks;
    controls.queue.replaceChildren(...tracks.map(track=>{
      const row=document.createElement('li');
      const button=document.createElement('button');
      const title=document.createElement('strong');
      const artist=document.createElement('small');
      button.type='button';
      title.textContent=track.title;
      artist.textContent=track.artist;
      button.append(title,artist);
      button.addEventListener('click',()=>{
        queueDisclosure.open=false;
        playTrack(track,true);
        (queueDisclosure.hidden?find('play'):queueDisclosure.querySelector('summary')).focus();
      });
      row.append(button);
      return row;
    }));
  }

  function updateButtons() {
    const playing=Boolean(current && !audio.paused && !audio.ended);
    consolePanel.toggleAttribute('data-playing',playing);
    mini.toggleAttribute('data-playing',playing);
    controls['playback-state'].textContent=playing?'Сейчас играет':'На паузе';
    const saved=Boolean(current && favorites.has(current.url));
    controls.favorite.disabled=!account || !current;
    controls.favorite.setAttribute('aria-pressed',String(saved));
    controls.favorite.title=saved?'Убрать из избранного':'Добавить в избранное';
    const pressed=String(playing);
    for (const button of toggles) {
      if (button.getAttribute('aria-pressed')===pressed) continue;
      button.querySelector('svg')?.remove();
      button.insertAdjacentHTML('afterbegin',icon(playing?'pause':'play'));
      button.setAttribute('aria-label',playing?'Приостановить музыку':'Включить музыку');
      button.setAttribute('aria-pressed',pressed);
    }
    const waiting=activation && enabled && !playing;
    controls.status.textContent=errorText||(waiting?'Нажми ▶, чтобы включить музыку':'');
    renderQueue();
    controls.shuffle.setAttribute('aria-pressed',String(shuffle));
    controls.repeat.setAttribute('aria-pressed',String(repeat!=='off'));
    controls.repeat.innerHTML=icon(repeat==='one'?'one':'repeat');
    controls.repeat.setAttribute('aria-label',({off:'Повтор выключен',all:'Повтор очереди',one:'Повтор трека'})[repeat]);
    controls.repeat.title=controls.repeat.getAttribute('aria-label');
    rows.forEach((button,track)=>{
      button.setAttribute('aria-pressed',String(track===current));
      button.querySelector('.music-row-action').innerHTML=icon(track===current && playing?'pause':'play');
    });
    if (session) session.playbackState=current?(playing?'playing':'paused'):'none';
  }

  function setPosition() {
    const ready=Number.isFinite(audio.duration) && audio.duration>0;
    const position=audio.currentTime;
    lyrics.sync(position);
    backgroundVideo.sync();
    controls.time.textContent=clock(position);
    controls.duration.textContent=ready?clock(audio.duration):'—:—';
    controls.seek.disabled=!ready;
    controls.seek.max=ready?audio.duration:1;
    controls.seek.value=ready?position:0;
    controls.seek.setAttribute('aria-valuetext',clock(position));
    const progress=ready?100*position/audio.duration+'%':'0%';
    controls.seek.style.setProperty('--progress',progress);
    controls.cover.style.setProperty('--lyrics-progress',progress);
    if (ready && session?.setPositionState) {
      session.setPositionState({duration:audio.duration,playbackRate:audio.playbackRate,position:Math.min(position,audio.duration)});
    }
  }

  function showCover(element,path,size,lazy=false) {
    if (!path) {
      element.innerHTML=icon('record');
      return;
    }
    const cover=document.createElement('img');
    cover.alt='';
    cover.width=cover.height=size;
    cover.decoding='async';
    if (lazy) cover.loading='lazy';
    cover.addEventListener('error',()=>{ if (cover.parentElement===element) element.innerHTML=icon('record'); },{once:true});
    cover.src=path;
    element.replaceChildren(cover);
  }

  function updateTrack() {
    const title=current?.title||'SKYLON Music';
    const artist=current?.artist||'';
    controls.title.textContent=miniTitle.textContent=title;
    controls.artist.textContent=miniArtist.textContent=artist;
    onTrackChange?.();
    controls.cover.dataset.tone=current?.theme??current?.tone??0;
    mini.dataset.tone=consolePanel.dataset.tone=controls.cover.dataset.tone;
    showCover(disc,current?.cover,72);
    showCover(miniArt,current?.cover,36);
    if (session && 'MediaMetadata' in window) {
      const artwork=current?.cover?[{src:current.cover,type:'image/webp'}]:[];
      session.metadata=current?new MediaMetadata({title,artist,album:'SKYLON Music',artwork}):null;
    }
    setPosition();
    updateButtons();
  }

  function select(track,keepOrder=false) {
    request++;
    audio.pause();
    showTheme();
    current=track;
    audio=track.personal?external:radio;
    audio.src=track.url;
    audio.loop=repeat==='one';
    errorText='';
    if (!keepOrder) rebuildOrder();
    lyrics.select(track);
    backgroundVideo.select(track,audio);
    updateTrack();
  }

  function disarm() {
    if (!activation) return;
    for (const type of ['pointerup','keydown','click']) document.removeEventListener(type,activation,true);
    activation=null;
  }

  function arm() {
    if (activation || !enabled) return;
    activation=event=>{
      if (!event.isTrusted || event.altKey || event.ctrlKey || event.metaKey ||
        event.target instanceof Element && event.target.closest('[data-sound-toggle],#page-music,.music-mini')) return;
      disarm();
      void start(true);
    };
    for (const type of ['pointerup','keydown','click']) document.addEventListener(type,activation,true);
  }

  async function start(gesture=false) {
    if (!enabled) return;
    if (audio===radio && (gesture || navigator.userActivation?.hasBeenActive)) enableSpectrum();
    if (!audio.paused && !audio.ended) return;
    disarm();
    errorText='';
    const attempt=++request;
    try { await audio.play(); }
    catch (error) {
      if (attempt!==request) return;
      if (error.name==='NotAllowedError') arm();
      else if (error.name!=='AbortError') errorText='Не удалось воспроизвести трек';
    }
    if (attempt===request) updateButtons();
  }

  function pause() {
    request++;
    disarm();
    audio.pause();
    updateButtons();
  }

  function toggle() {
    if (!audio.paused && !audio.ended) {
      setEnabled(false);
      pause();
      return;
    }
    setEnabled(true);
    void start(true);
  }

  function playTrack(track,keepOrder=false) {
    setEnabled(true);
    if (current!==track) select(track,keepOrder);
    else if (audio.ended) audio.currentTime=0;
    void start(true);
  }

  function step(direction,restart=false) {
    if (restart && audio.currentTime>3) {
      audio.currentTime=0;
      return;
    }
    const track=adjacent(direction);
    if (!track) { toggle(); return; }
    if (track===current) audio.currentTime=0;
    playTrack(track,true);
  }

  function applyPlaybackVolume() {
    radio.volume=external.volume=volume*(awardAudioActive ? .28 : 1);
    radio.muted=external.muted=volume===0 || videoAudioActive;
  }

  function setAwardAudioActive(active) {
    awardAudioActive=active;
    applyPlaybackVolume();
  }

  function setVideoAudioActive(active) {
    videoAudioActive=active;
    applyPlaybackVolume();
  }

  function setVolume(value) {
    volume=value;
    if (value>0) unmuted=value;
    applyPlaybackVolume();
    controls.volume.value=value;
    controls.volume.style.setProperty('--progress',100*value+'%');
    controls.mute.innerHTML=icon(value===0?'mute':'volume');
    controls.mute.setAttribute('aria-label',value===0?'Включить звук':'Выключить звук');
    controls.mute.setAttribute('aria-pressed',String(value===0));
    save(volumeKey,value);
  }

  function savePersonal() {
    return save('skylon_music_'+account,personal.map(track=>({name:track.title,artist:track.artist,url:track.url})));
  }

  function closePreview() {
    if (controls.preview.open) controls.preview.close();
    controls['preview-frame'].removeAttribute('src');
  }

  function openPreview(track) {
    pause();
    controls['preview-title'].textContent=track.title+' · '+track.artist;
    controls['preview-link'].href=track.source;
    controls['preview-frame'].src=track.embed;
    controls.preview.showModal();
  }

  const pauseForSource=()=>{ if (!audio.paused) pause(); };
  controls['preview-close'].addEventListener('click',closePreview);
  controls.preview.addEventListener('close',()=>{
    if (!controls.preview.open) controls['preview-frame'].removeAttribute('src');
  });

  function renderLibrary() {
    const yandex=group==='yandex';
    root.dataset.collection=group;
    controls.yandex.hidden=!yandex;
    credits.hidden=yandex;
    controls.form.closest('details').hidden=group!=='personal';
    for (const button of root.querySelectorAll('[data-music-group]')) {
      button.setAttribute('aria-pressed',String(button.dataset.musicGroup===group));
    }
    const tracks=yandex?likedTracks:group==='personal'?personal:group==='favorites'
      ? [...featured,...personal].filter(track=>favorites.has(track.url)) : featured;
    const matches=tracks.filter(track=>[track.artist,track.title].join(' ').toLocaleLowerCase().includes(query));
    rows.clear();
    controls.list.replaceChildren();
    controls.count.textContent=matches.length;
    for (const track of matches) {
      const row=document.createElement('li');
      const local=yandex?featured.find(item=>item.slug===track.slug):track;
      const button=local || track.embed?document.createElement('button'):link(track.source,'');
      if (button.tagName==='BUTTON') button.type='button';
      button.className='music-track';
      const art=document.createElement('span');
      art.className='music-track-art';
      art.dataset.tone=track.theme??track.tone??0;
      showCover(art,track.cover,44,true);
      const meta=document.createElement('span');
      const title=document.createElement('strong');
      const artist=document.createElement('small');
      title.textContent=track.title;
      artist.textContent=track.artist;
      meta.append(title,artist);
      const action=document.createElement('span');
      action.className='music-row-action';
      action.setAttribute('aria-hidden','true');
      button.append(art,meta,action);
      if (local) {
        button.addEventListener('click',()=>local===current?toggle():playTrack(local));
        rows.set(local,button);
      } else if (track.embed) {
        button.title='Открыть плеер Apple Music';
        action.innerHTML=icon('play');
        button.addEventListener('click',()=>openPreview(track));
      } else {
        action.innerHTML=icon('external');
        button.title='Открыть в '+track.service;
        button.addEventListener('click',pauseForSource);
      }
      row.append(button);
      if (yandex && track.embed) {
        const store=link(track.source,'');
        store.className='music-apple-link';
        store.setAttribute('aria-label','Открыть '+track.title+' в Apple Music');
        const badge=document.createElement('img');
        badge.alt='';
        badge.loading='lazy';
        badge.width=75;
        badge.height=24;
        badge.src='/web/music-covers/apple-music-badge.png';
        store.append(badge);
        store.addEventListener('click',pauseForSource);
        row.append(store);
      }
      if (track.personal) {
        const remove=document.createElement('button');
        remove.type='button';
        remove.className='music-remove';
        remove.innerHTML=icon('remove');
        remove.setAttribute('aria-label','Удалить '+track.title);
        remove.addEventListener('click',()=>{
          const before=personal;
          personal=personal.filter(item=>item!==track);
          if (!savePersonal()) { personal=before; return; }
          if (current===track) select(openingTrack);
          else rebuildOrder();
          renderLibrary();
        });
        row.append(remove);
      }
      controls.list.append(row);
    }
    if (!matches.length) {
      const empty=document.createElement('li');
      empty.className='music-empty';
      empty.textContent=query?'Треки не найдены':group==='favorites'
        ?'Нажми сердце в плеере, чтобы сохранить трек':'Добавь треки по ссылке';
      controls.list.append(empty);
    }
    updateButtons();
  }

  function openCollection(nextGroup) {
    group=nextGroup;
    if (group!=='yandex') delete root.dataset.musicEntry;
    controls.query.value=query='';
    renderLibrary();
  }

  controls.form.addEventListener('submit',event=>{
    event.preventDefault();
    let url;
    try { url=new URL(controls.url.value.trim()); } catch {}
    controls.url.setCustomValidity(url?.protocol==='https:'?'':'Укажи прямую HTTPS-ссылку на аудио');
    if (!controls.form.reportValidity() || !account) return;
    if (personal.length>=100) {
      controls.url.setCustomValidity('В плейлисте уже 100 треков');
      controls.url.reportValidity();
      return;
    }
    const title=controls.name.value.trim()||url.pathname.split('/').pop()||'Трек';
    const artist=controls['artist-input'].value.trim()||'Мои треки';
    personal.push({title,artist,url:url.href,personal:true,tone:personal.length%6});
    if (!savePersonal()) {
      personal.pop();
      controls.url.setCustomValidity('В этом браузере не удалось сохранить плейлист');
      controls.url.reportValidity();
      return;
    }
    controls.form.reset();
    rebuildOrder();
    renderLibrary();
  });
  controls.url.addEventListener('input',()=>controls.url.setCustomValidity(''));
  controls.favorite.addEventListener('click',()=>{
    if (!account || !current) return;
    const next=new Set(favorites);
    if (!next.delete(current.url)) next.add(current.url);
    if (!save('skylon_music_favorites_'+account,[...next])) {
      controls.status.textContent='Браузер не смог сохранить избранное';
      return;
    }
    favorites=next;
    if (group==='favorites') renderLibrary();
    else updateButtons();
  });
  controls['copy-track'].addEventListener('click',()=>{
    actionDisclosure.open=false;
    actionDisclosure.querySelector('summary').focus();
    if (current) void copyText([current.title,current.artist].filter(Boolean).join(' — '));
  });
  controls.browse.addEventListener('click',()=>{
    actionDisclosure.open=false;
    libraryHeading.focus();
  });
  actionDisclosure.addEventListener('keydown',event=>{
    if (event.key!=='Escape' || !actionDisclosure.open) return;
    actionDisclosure.open=false;
    actionDisclosure.querySelector('summary').focus();
  });
  root.addEventListener('click',event=>{
    if (actionDisclosure.open && !actionDisclosure.contains(event.target)) actionDisclosure.open=false;
  });
  controls.query.addEventListener('input',()=>{
    query=controls.query.value.trim().toLocaleLowerCase();
    renderLibrary();
  });
  root.querySelectorAll('[data-music-group]').forEach(button=>button.addEventListener('click',()=>openCollection(button.dataset.musicGroup)));
  controls['yandex-link'].addEventListener('click',pauseForSource);

  for (const item of [radio,external]) {
    item.addEventListener('playing',()=>{
      if (item!==audio || item.paused) return;
      disarm();
      previous=current.url;
      showTheme(current.theme);
      backgroundVideo.sync();
      updateButtons();
    });
    item.addEventListener('pause',()=>{
      if (item!==audio) return;
      backgroundVideo.sync();
      updateButtons();
    });
    for (const type of ['waiting','ratechange','ended','error']) {
      item.addEventListener(type,()=>{ if (item===audio) backgroundVideo.sync(); });
    }
    for (const type of ['loadedmetadata','durationchange','timeupdate','seeking','seeked','emptied']) {
      item.addEventListener(type,()=>{ if (item===audio) setPosition(); });
    }
    item.addEventListener('ended',()=>{
      if (item!==audio || !item.ended) return;
      const next=adjacent(1,repeat==='all');
      if (enabled && next) {
        if (next!==current) select(next,true);
        else item.currentTime=0;
        void start();
      } else {
        showTheme();
        updateButtons();
      }
    });
    item.addEventListener('error',()=>{
      if (item!==audio || !item.getAttribute('src')) return;
      errorText='Не удалось загрузить трек';
      showTheme();
      updateButtons();
    });
  }

  for (const button of toggles) button.addEventListener('click',toggle);
  for (const button of nextButtons) button.addEventListener('click',()=>step(1));
  find('previous').addEventListener('click',()=>step(-1,true));
  controls.seek.addEventListener('input',()=>{ audio.currentTime=Number(controls.seek.value); });
  controls.volume.addEventListener('input',()=>setVolume(Number(controls.volume.value)));
  controls.mute.addEventListener('click',()=>setVolume(volume===0?unmuted:0));
  controls.shuffle.addEventListener('click',()=>{
    shuffle=!shuffle;
    rebuildOrder();
    save(optionsKey,{shuffle,repeat});
    updateButtons();
  });
  controls.repeat.addEventListener('click',()=>{
    repeat=({off:'all',all:'one',one:'off'})[repeat];
    audio.loop=repeat==='one';
    save(optionsKey,{shuffle,repeat});
    updateButtons();
  });
  for (const name of ['previous','next','shuffle','search','add','external','heart','more','play','chevron']) {
    root.querySelectorAll('[data-music-icon="'+name+'"]').forEach(item=>{ item.innerHTML=icon(name); });
  }
  nextButtons[1].innerHTML=icon('next');

  const licenseUrls={'CC BY 4.0':'https://creativecommons.org/licenses/by/4.0/','CC0 1.0':'https://creativecommons.org/publicdomain/zero/1.0/'};
  for (const track of featured.filter(track=>track.source)) {
    const item=document.createElement('li');
    item.append(link(track.source,track.artist+' — '+track.title),' · ',link(licenseUrls[track.license],track.license));
    controls.credits.append(item);
  }

  const handlers={
    play:()=>{setEnabled(true);void start(true);},
    pause:()=>{setEnabled(false);pause();},
    nexttrack:()=>step(1),previoustrack:()=>step(-1,true),
    seekto:({seekTime})=>{audio.currentTime=seekTime;},
    seekforward:({seekOffset=10})=>{audio.currentTime+=seekOffset;},
    seekbackward:({seekOffset=10})=>{audio.currentTime=Math.max(0,audio.currentTime-seekOffset);}
  };
  if (session) for (const [action,handler] of Object.entries(handlers)) {
    try { session.setActionHandler(action,handler); } catch {}
  }

  function beginSession(id) {
    if (account!==id) {
      account=id;
      const savedFavorites=read('skylon_music_favorites_'+id,[]);
      favorites=new Set(Array.isArray(savedFavorites)?savedFavorites:[]);
      const saved=read('skylon_music_'+id,[]);
      personal=Array.isArray(saved)?saved.filter(item=>item?.url?.startsWith?.('https://')).map((item,i)=>({
        title:item.name||'Трек',artist:(typeof item.artist==='string' && item.artist.trim().slice(0,100))||'Мои треки',
        url:item.url,personal:true,tone:i%6
      })):[];
      renderLibrary();
    }
    void start();
  }

  function endSession() {
    closePreview();
    pause();
    showTheme();
    for (const item of [radio,external]) {
      item.removeAttribute('src');
      item.load();
    }
    account=null;
    personal=[];
    favorites.clear();
    actionDisclosure.open=false;
    audio=radio;
    queueDisclosure.open=false;
    openingTrack=opener(previous);
    select(openingTrack);
    openCollection('featured');
  }

  setVolume(volume);
  select(openingTrack);
  renderLibrary();
  function openYandex() {
    root.dataset.musicEntry='yandex';
    openCollection('yandex');
  }

  return {start,beginSession,endSession,openYandex,closePreview,setAwardAudioActive,setVideoAudioActive};
}
