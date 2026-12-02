import { uiIcon } from '/web/astral.js';
import { TEAM_RGG, TEAM_RGG_DURATION, loadTeamRggSound, playTeamRggSound, teamRggForge } from '/web/achievement-team-rgg.js';

export const rarityLabels = {
  common:'Обычная', uncommon:'Необычная', rare:'Редкая', epic:'Эпическая',
  legendary:'Легендарная', mythic:'Мифическая', immortal:'Бессмертная'
};

export const conditionLabels = {
  level:'Уровень', visit_streak:'Дней подряд', gift_types:'Видов подарков',
  friends:'Подтверждённых друзей', years:'Лет с регистрации', manual:'Ручная выдача', founder:'Первые 100 регистраций',
  clan_membership:'Членство в клане SKYLON'
};

export const escapeText = value => String(value ?? '').replace(/[&<>"']/g,char=>({
  '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'
}[char]));

export function safeAchievementImage(value) {
  if (/^\/web\/achievements\/[a-z0-9_-]+\.(webp|png)$/.test(value || '')) return value;
  if (/^https:\/\/[a-z0-9.-]+(?::[0-9]+)?\/[^\s<>"#]+\.(webp|png)(?:\?[^\s<>"#]*)?$/i.test(value || '')) return value;
  return '';
}

const baseMedal = '/web/achievements/shield.webp';
const formattedDate = new Intl.DateTimeFormat('ru-RU',{dateStyle:'long'});
const number = new Intl.NumberFormat('ru-RU');
const rarity = medal => Object.hasOwn(rarityLabels,medal.rarity) ? medal.rarity : 'common';
const iconLock = `<span class="achievement-lock" role="img" aria-label="Заблокировано">${uiIcon('lock')}</span>`;

function medalArt(medal,loading='lazy') {
  const src = safeAchievementImage(medal.image) || (medal.unlocked_at ? baseMedal : '');
  return src ? `<img class="achievement-art" src="${escapeText(src)}" width="320" height="320"
    alt="" loading="${loading}" decoding="async">` : '<span class="achievement-veiled" aria-hidden="true">?</span>';
}

export function achievementShowcase(profile,progress,own) {
  const pins = Array.isArray(progress?.pinned) ? progress.pinned : [];
  const slots = [1,2,3,4].map(slot=>{
    const medal = pins.find(item=>item.slot===slot);
    if (!medal) return own
      ? '<button type="button" class="achievement-slot is-empty" data-achievements-page aria-label="Закрепить достижение">+</button>'
      : '<span class="achievement-slot is-empty" aria-hidden="true"></span>';
    return `<button type="button" class="achievement-slot" data-rarity="${rarity(medal)}"
      data-achievement-open="${escapeText(medal.id)}" aria-label="${escapeText(medal.title)}" title="${escapeText(medal.title)}">
      ${medalArt(medal)}</button>`;
  }).join('');
  return `<section class="profile-achievements" data-achievement-owner="${escapeText(profile.id)}">
    <div class="profile-section-heading"><h3>Достижения</h3>
      <button type="button" class="achievement-link" data-achievements-page>Смотреть все <span aria-hidden="true">›</span></button></div>
    <div class="achievement-slots">${slots}</div>
  </section>`;
}

function rewardText(medal) {
  const rewards = [];
  if (medal.reward_xp) rewards.push(`+${number.format(medal.reward_xp)} XP`);
  if (medal.reputation) rewards.push(`+${number.format(medal.reputation)} репутации`);
  return rewards.join(' · ') || 'Медаль профиля';
}

function medalProgress(medal) {
  if (medal.unlocked_at) return 'Получено';
  if (medal.condition==='clan_membership') return 'Для участников клана SKYLON';
  if (!medal.goal || medal.condition==='manual' || medal.condition==='founder') return 'Заблокировано';
  const unit = ['visit_streak','years'].includes(medal.condition) ? ' дн.' : '';
  return `${number.format(medal.progress)} / ${number.format(medal.goal)}${unit}`;
}

function rewardChime(context) {
  if (!context || context.state!=='running') return ()=>{};
  const start = context.currentTime+1.6;
  const tones = [261.63,392,523.25,659.25,783.99].map((hz,index)=>{
    const tone = context.createOscillator(), envelope = context.createGain();
    const at = start+index*.17;
    tone.type = 'sine';
    tone.frequency.value = hz;
    envelope.gain.setValueAtTime(.0001,at);
    envelope.gain.exponentialRampToValueAtTime(.075/(1+index*.12),at+.09);
    envelope.gain.exponentialRampToValueAtTime(.0001,at+.75);
    tone.connect(envelope).connect(context.destination);
    tone.onended = ()=>{tone.disconnect();envelope.disconnect();};
    tone.start(at);
    tone.stop(at+.8);
    return tone;
  });
  return ()=>tones.forEach(tone=>tone.stop(context.currentTime));
}

export function setupAchievements({client,root,detail,ceremony,user,appActive,navigate,openProfile,onProfile,onProgress,onTeamRggAudio=()=>{}}) {
  const cards = root.querySelector('[data-achievement-grid]');
  const status = root.querySelector('[data-achievement-status]');
  const stateFilter = root.querySelector('[data-state-filter]');
  const rarityFilter = root.querySelector('[data-rarity-filter]');
  const sound = root.querySelector('[data-achievement-sound]');
  const light = root.querySelector('[data-achievement-light]');
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  let session, subject, timer, revealTimer, audio, stopAudio, currentDetail;
  let medals = [], ownProfile = null, profileRequest = 0, statusRequest = 0, pending = false, pulsing = false, claiming = false;

  rarityFilter.insertAdjacentHTML('beforeend',Object.entries(rarityLabels)
    .map(([id,label])=>`<option value="${id}">${label}</option>`).join(''));
  sound.checked = localStorage.getItem('skylon-achievement-sound')!=='0';
  light.checked = (localStorage.getItem('skylon-achievement-light') ?? (navigator.deviceMemory<=3?'1':'0'))==='1';
  sound.onchange = ()=>localStorage.setItem('skylon-achievement-sound',sound.checked?'1':'0');
  light.onchange = ()=>localStorage.setItem('skylon-achievement-light',light.checked?'1':'0');

  const rpc = async (name,args)=>{
    const {data,error} = await client.rpc('skylon_achievement_'+name,args);
    if (error) throw Error(error.message);
    return data;
  };

  function render() {
    const matches = medals.filter(medal=>{
      const state = medal.unlocked_at ? 'earned' : 'locked';
      return (!stateFilter.value || state===stateFilter.value) && (!rarityFilter.value || rarity(medal)===rarityFilter.value);
    });
    cards.innerHTML = matches.map(medal=>`<button type="button" class="achievement-tile ${medal.unlocked_at?'':'is-locked'}"
      data-rarity="${rarity(medal)}" data-achievement-open="${escapeText(medal.id)}">
      ${medalArt(medal)}${medal.unlocked_at?'':iconLock}
      <strong>${escapeText(medal.title)}</strong><small>${rarityLabels[rarity(medal)]}</small>
      <span>${medalProgress(medal)}${medal.slot?' · Закреплено':''}</span></button>`).join('');
    status.textContent = matches.length ? '' : 'Здесь пока нет достижений.';
  }

  async function load(showLoading=true) {
    if (!user()) return;
    const request = ++statusRequest;
    if (showLoading) { cards.replaceChildren(); status.textContent = 'Загрузка…'; }
    try {
      const result = await rpc('list',{p_user:subject});
      if (request!==statusRequest) return;
      if (!Array.isArray(result)) throw Error('unavailable');
      medals = result;
      render();
    } catch {
      if (request===statusRequest && showLoading) status.textContent = 'Не удалось загрузить достижения. Попробуйте ещё раз.';
    }
  }

  async function fetchProfile(id) {
    try { return await rpc('profile',{p_user:id}); } catch { return null; }
  }

  function publishProfile(data,request) {
    if (request===profileRequest && data && JSON.stringify(data)!==JSON.stringify(ownProfile)) {
      ownProfile = data;
      onProfile(data);
    }
  }

  async function pulse() {
    if (!session || document.hidden || !appActive() || pulsing) return;
    pulsing = true;
    const active = session;
    try {
      const data = await rpc('tick');
      if (session!==active || !data) return;
      const request = ++profileRequest;
      const profile = await fetchProfile(active.id);
      if (session!==active) return;
      publishProfile(profile,request);
      pending = pending || !!data.unseen;
      if (data.unseen) void onProgress();
      if (root.classList.contains('active') && (!subject || subject===active.id)) void load(false);
      resume();
    } catch {
      // The profile remains available during database rollout or a temporary outage.
    } finally { if (session===active) pulsing = false; }
  }

  async function initAudio() {
    if (!sound.checked) return null;
    try {
      const Audio = window.AudioContext || window.webkitAudioContext;
      if (!Audio) return null;
      audio ||= new Audio();
      if (audio.state!=='running') await audio.resume();
      return audio.state==='running' ? audio : null;
    } catch { return null; }
  }

  function stopCeremonyAudio() {
    const stop = stopAudio;
    stopAudio = null;
    stop?.();
  }

  function finishAnimation() {
    clearTimeout(revealTimer);
    stopCeremonyAudio();
    ceremony.dataset.stage = 'result';
    ceremony.querySelector('[data-ceremony-result]').removeAttribute('aria-hidden');
    ceremony.querySelector('[data-continue]').hidden = false;
    ceremony.querySelector('[data-skip]').hidden = true;
  }

  function showCeremony(medal,replay=false) {
    const minimal = reduced.matches || document.body.classList.contains('v11reduce');
    const id = rarity(medal);
    const clanMedal = medal.id===TEAM_RGG;
    const assemble = clanMedal && !minimal;
    const audioSupported = !!(window.AudioContext || window.webkitAudioContext);
    const waitForSound = assemble && sound.checked && audioSupported;
    ceremony.dataset.scene = clanMedal?'team-rgg':'standard';
    ceremony.dataset.rarity = id;
    ceremony.dataset.light = String(light.checked || minimal);
    ceremony.dataset.stage = 'ready';
    const particles = light.checked || minimal ? 0 : assemble ? 22 : id==='immortal' ? 28 : 16;
    const art = medalArt(medal,'eager');
    ceremony.innerHTML = `<div class="achievement-cosmos" aria-hidden="true" ${waitForSound?'hidden':''}>
      ${assemble?'':'<div class="achievement-portal"></div><div class="achievement-wave"></div>'}
      ${Array.from({length:particles},(_,index)=>{
        const angle = index*2.399963, distance = 90+index*7;
        return `<i style="--dx:${Math.round(Math.cos(angle)*distance)}px;--dy:${Math.round(Math.sin(angle)*distance)}px;
          --h:${index*37%360};--particle-delay:${index%5*60}ms"></i>`;
      }).join('')}
      </div>
      ${waitForSound?`<section class="team-rgg-sound-gate">
        ${art}<h2>${escapeText(medal.title)}</h2>
        <p>Коснись кнопки, чтобы запустить церемонию со звуком.</p>
        <button type="button" class="btn bw" data-team-rgg-start autofocus>Запустить со звуком</button>
        <button type="button" class="achievement-link" data-team-rgg-silent>Смотреть без звука</button>
        <p role="status" data-team-rgg-status></p>
      </section>`:''}
      <div class="achievement-ceremony-body" ${waitForSound?'hidden':''}>${assemble?teamRggForge(art):art}
        <div class="achievement-ceremony-result" data-ceremony-result aria-hidden="true">
          <p>ДОСТИЖЕНИЕ РАЗБЛОКИРОВАНО</p><h2>${escapeText(medal.title)}</h2>
          <strong>${rarityLabels[id]}</strong><p>${rewardText(medal)}</p>
        </div>
        <div class="achievement-ceremony-actions">
          <button type="button" class="btn bo" data-skip ${waitForSound?'':'autofocus'}>Пропустить</button>
          <button type="button" class="btn bw" data-continue hidden>Продолжить</button>
          <button type="button" class="achievement-link" data-toggle-sound>${sound.checked?'Выключить звук':'Включить звук'}</button>
        </div>
      </div>`;
    ceremony.setAttribute('aria-label',replay?'Повтор анимации достижения':'Новое достижение');
    const scene = ceremony.querySelector('.achievement-ceremony-body');
    const cosmos = ceremony.querySelector('.achievement-cosmos');
    const skip = scene.querySelector('[data-skip]');
    const soundButton = scene.querySelector('[data-toggle-sound]');
    const gate = ceremony.querySelector('.team-rgg-sound-gate');
    const current = ()=>ceremony.open && ceremony.contains(scene);
    let soundOn = sound.checked;
    let startedAt, track;
    const labelSound = ()=>{ soundButton.textContent = soundOn?'Выключить звук':'Включить звук'; };

    async function prepareSound() {
      const context = await initAudio();
      if (!context || !assemble) return context;
      try {
        track = await loadTeamRggSound(context);
        return context.state==='running' ? context : null;
      } catch {
        return null;
      }
    }

    function startSound(context) {
      if (context?.state!=='running') return;
      stopCeremonyAudio();
      if (assemble) {
        const cancel = playTeamRggSound(context,track,performance.now()-startedAt);
        if (!cancel) return;
        onTeamRggAudio(true);
        stopAudio = ()=>{ cancel(); onTeamRggAudio(false); };
      } else {
        stopAudio = rewardChime(context);
      }
    }

    function begin(context,withSound=sound.checked) {
      if (!current() || ceremony.dataset.stage!=='ready') return;
      soundOn = withSound;
      labelSound();
      if (gate) gate.hidden = true;
      cosmos.hidden = false;
      scene.hidden = false;
      ceremony.dataset.stage = 'run';
      startedAt = performance.now();
      const revealArt = scene.querySelector('.achievement-art');
      if (!assemble && !minimal && !light.checked && revealArt?.animate) {
        revealArt.animate([
          {opacity:0,transform:'perspective(650px) rotateY(-80deg) scale(.3)',offset:0},
          {opacity:1,transform:'perspective(650px) rotateY(18deg) scale(1.13)',offset:.64},
          {opacity:1,transform:'perspective(650px) rotateY(0deg) scale(1)',offset:1}
        ],{delay:1500,duration:1350,fill:'both',easing:'cubic-bezier(.15,.55,.3,1)'});
      }
      if (minimal) finishAnimation();
      else {
        if (gate) skip.focus({preventScroll:true});
        revealTimer = setTimeout(finishAnimation,assemble?TEAM_RGG_DURATION:5000);
        if (soundOn) startSound(context);
      }
    }

    skip.onclick = ()=>{
      ceremony.getAnimations({subtree:true}).forEach(animation=>animation.cancel());
      finishAnimation();
      scene.querySelector('[data-continue]').focus();
    };
    scene.querySelector('[data-continue]').onclick = ()=>ceremony.close();
    soundButton.onclick = async ()=>{
      soundOn = !soundOn;
      sound.checked = soundOn;
      sound.onchange();
      labelSound();
      if (!soundOn) stopCeremonyAudio();
      else {
        const context = await prepareSound();
        if (assemble && soundOn && current() && ceremony.dataset.stage==='run') {
          if (context) startSound(context);
          else { soundOn = false; labelSound(); }
        }
      }
    };
    ceremony.showModal();
    if (gate) {
      const start = gate.querySelector('[data-team-rgg-start]');
      const note = gate.querySelector('[data-team-rgg-status]');
      const startWithSound = async ()=>{
        start.disabled = true;
        note.textContent = 'Запускаем звук…';
        const context = await prepareSound();
        if (!current() || ceremony.dataset.stage!=='ready') return;
        start.disabled = false;
        if (context) begin(context);
        else note.textContent = 'Звук недоступен. Можно попробовать ещё раз или продолжить без звука.';
      };
      gate.querySelector('[data-team-rgg-silent]').onclick = ()=>begin(null,false);
      start.onclick = startWithSound;
      if (replay || audio?.state==='running') void startWithSound();
    } else begin(audio,sound.checked && (!assemble || audio?.state==='running'));
  }

  const canReveal = ()=>session && appActive() && !document.hidden && document.hasFocus() &&
    !document.querySelector('dialog[open],.pm.show,#page-profile.active #rd-edit:not([hidden])');

  async function nextReveal() {
    if (!pending || claiming || !canReveal()) return;
    const active = session;
    claiming = true;
    try {
      const medal = await rpc('present');
      if (session!==active) return;
      if (!medal) { pending = false; return; }
      // A dialog opened during the request. Retain the claimed reveal until it closes.
      if (canReveal()) showCeremony(medal);
      else active.queued = medal;
    } catch {
      // Retry on the next heartbeat.
    } finally { if (session===active) claiming = false; }
  }

  function resume() {
    if (!canReveal()) return;
    if (session.queued) {
      const medal = session.queued;
      delete session.queued;
      showCeremony(medal);
    } else {
      void nextReveal();
    }
  }

  function openDetail(medal,owner) {
    const own = owner===user()?.id;
    const earned = !!medal.unlocked_at;
    currentDetail = {medal,owner};
    detail.dataset.rarity = rarity(medal);
    detail.innerHTML = `<div class="achievement-detail-inner">
      <button type="button" class="achievement-detail-close" aria-label="Закрыть" data-close-detail>×</button>
      ${medalArt(medal,'eager')}
      <p class="achievement-rarity">${rarityLabels[rarity(medal)]}</p>
      <h2>${escapeText(medal.title)}</h2><p>${escapeText(medal.description)}</p>
      ${earned ? `<p>Получено ${formattedDate.format(new Date(medal.unlocked_at))}</p>`
        : `<p>${iconLock} ${medalProgress(medal)}</p>`}
      ${!earned && medal.goal && !['manual','founder','clan_membership'].includes(medal.condition) ?
        `<progress value="${Number(medal.progress)}" max="${Number(medal.goal)}" aria-label="Прогресс достижения"></progress>` : ''}
      ${medal.reward_xp!=null ? `<p class="achievement-reward">${rewardText(medal)}</p>` : ''}
      ${earned && own ? `<div class="achievement-detail-actions">
        <button type="button" class="btn bw" data-pin-medal>${medal.slot?'Открепить':'Закрепить в профиле'}</button>
        <button type="button" class="btn bo" data-replay>Повторить анимацию</button>
      </div>` : ''}
      <p role="status" data-detail-status></p>
    </div>`;
    if (!detail.open) detail.showModal();
  }

  detail.addEventListener('click',async event=>{
    const button = event.target.closest('button');
    if (!button || !currentDetail) return;
    const {medal,owner} = currentDetail;
    if (button.hasAttribute('data-close-detail')) detail.close();
    if (button.hasAttribute('data-replay')) {
      detail.close();
      showCeremony(medal,true);
    }
    if (button.hasAttribute('data-pin-medal')) {
      button.disabled = true;
      const active = session;
      profileRequest++;
      try {
        const updated = await rpc('pin',{p_id:medal.id,p_pin:!medal.slot});
        if (session!==active) return;
        publishProfile(updated,++profileRequest);
        const slot = updated?.pinned?.find(item=>item.id===medal.id)?.slot ?? null;
        if (detail.open && currentDetail?.medal.id===medal.id) openDetail({...medal,slot},owner);
        if (root.classList.contains('active')) void load(false);
      } catch (error) {
        const message = detail.querySelector('[data-detail-status]');
        if (message) message.textContent = error.message.includes('pins_full')
          ? 'Сначала освободите одно из четырёх мест.' : 'Не удалось изменить витрину.';
      } finally { button.disabled = false; }
    }
  });

  function openCollection(owner=null) {
    if (!user()) return;
    subject = owner && owner!==user().id ? owner : null;
    stateFilter.value = '';
    rarityFilter.value = '';
    stateFilter.disabled = !!subject;
    navigate('achievements');
    void load();
  }

  document.addEventListener('click',async event=>{
    const button = event.target.closest('[data-achievements-page],[data-achievement-open]');
    if (!button) return;
    const owner = button.closest('[data-achievement-owner]')?.dataset.achievementOwner;
    if (button.hasAttribute('data-achievements-page')) { openCollection(owner); return; }
    if (!owner) {
      const medal = medals.find(entry=>entry.id===button.dataset.achievementOpen);
      if (medal) openDetail(medal,subject || user()?.id);
      return;
    }
    const medalId = button.dataset.achievementOpen;
    const current = owner===user()?.id ? ownProfile : await fetchProfile(owner);
    const medal = current?.pinned?.find(entry=>entry.id===medalId);
    if (medal && button.isConnected) openDetail(medal,owner);
  });

  root.querySelector('[data-achievement-back]').onclick = ()=>{
    const returning = subject;
    navigate('profile');
    if (returning) void openProfile(returning);
  };
  root.querySelector('[data-achievement-refresh]').onclick = ()=>void load();
  stateFilter.onchange = render;
  rarityFilter.onchange = render;
  document.addEventListener('pointerdown',initAudio,{passive:true});
  document.addEventListener('keydown',initAudio);
  document.addEventListener('click',initAudio,{capture:true});
  window.addEventListener('focus',resume);
  document.addEventListener('visibilitychange',()=>{ if (!document.hidden) { void pulse(); resume(); } });
  document.addEventListener('close',()=>setTimeout(resume,0),true);
  ceremony.addEventListener('close',()=>{
    clearTimeout(revealTimer);
    stopCeremonyAudio();
  });

  function stop() {
    clearInterval(timer);
    session = null;
    subject = null;
    medals = [];
    ownProfile = null;
    statusRequest++;
    pending = pulsing = claiming = false;
    if (detail.open) detail.close();
    if (ceremony.open) ceremony.close();
  }

  return {
    fetchProfile, resume, pulse, openCollection, stop,
    start(id) {
      stop();
      session = {id};
      timer = setInterval(pulse,60_000);
      void pulse();
    },
    async saveBanner(image) {
      const active = session;
      await rpc('banner',{p_image:image});
      if (active && session===active) {
        const request = ++profileRequest;
        const updated = await fetchProfile(active.id);
        if (session===active) publishProfile(updated,request);
      }
    }
  };
}

export async function encodeProfileBanner(file) {
  if (!file || !/^image\/(jpeg|png|webp)$/.test(file.type) || file.size>15*1024*1024) {
    throw Error('Выберите JPG, PNG или WebP до 15 МБ.');
  }
  const url = URL.createObjectURL(file);
  const image = new Image();
  try {
    await new Promise((resolve,reject)=>{
      image.onload = resolve;
      image.onerror = ()=>reject(Error('Не удалось открыть изображение.'));
      image.src = url;
    });
    const canvas = document.createElement('canvas');
    canvas.width = 960;
    canvas.height = 320;
    const width = Math.min(image.naturalWidth,image.naturalHeight*3);
    const height = width/3;
    const context = canvas.getContext('2d',{alpha:false});
    context.drawImage(image,(image.naturalWidth-width)/2,(image.naturalHeight-height)/2,width,height,0,0,960,320);
    const result = canvas.toDataURL('image/jpeg',.78);
    if (result.length>300000) throw Error('Изображение слишком большое.');
    return result;
  } finally { URL.revokeObjectURL(url); }
}
