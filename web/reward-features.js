import { playGameCue, startGameCue } from './game-sound.js';

const tiers = {
  bronze:{label:'Бронза',level:'«Бронза»'},
  silver:{label:'Серебро',level:'«Серебро»'},
  gold:{label:'Золото',level:'«Золото»'},
  brilliant:{label:'Бриллиант',level:'«Бриллиант»'}
};
const orbitNames={lunar:'Лунная орбита',solar:'Солнечная орбита'};
const knownTier=tier=>Object.hasOwn(tiers,tier);
export const helperArt=tier=>knownTier(tier)?`/web/medals/helper-${tier}.webp`:'';
const esc=value=>String(value??'').replace(/[&<>"']/g,char=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
const errors={reward_username:'Пользователь не найден.',reward_forbidden:'Недостаточно прав.',
  orbit_balance:'Для хода нужно 0,05 G.',orbit_closed:'Игра приостановлена.',
  orbit_wait:'Подождите секунду перед следующим ходом.',PGRST202:'Функция появится после обновления сервера.'};
const describe=error=>errors[error?.message] || errors[error?.code] || 'Не удалось выполнить запрос. Попробуйте снова.';
const closeButton='<button type="button" class="btn bo" data-reward-close>Закрыть</button>';
function medalTiles(entries) {
  return `<div class="reward-medal-grid">${entries.map(entry=>`<button type="button" class="btn bo" data-reward-pick="${entry.key}">
    <img src="${entry.art}" alt="" width="140" height="100"><span>${esc(entry.label)}</span></button>`).join('')}</div>`;
}
const helperEntry=tier=>({key:tier,art:helperArt(tier),label:tiers[tier].label});

export function setupHelperAdmin(trigger,dialog,client) {
  let selected, busy=false;
  function choices() {
    selected=null;
    dialog.innerHTML='<h2>Выдать медаль Помощника</h2>'+medalTiles(Object.keys(tiers).map(helperEntry))+closeButton;
  }
  trigger.addEventListener('click',()=>{choices();dialog.showModal();});
  dialog.addEventListener('click',event=>{
    if(busy)return;
    const button=event.target.closest('button');
    if(button?.hasAttribute('data-reward-close'))dialog.close();
    if(button?.hasAttribute('data-reward-back'))choices();
    const tier=button?.dataset.rewardPick;
    if(!knownTier(tier))return;
    selected=tier;
    dialog.innerHTML=`<h2>Выдать медаль · ${tiers[tier].label}</h2><img class="reward-selected" src="${helperArt(tier)}" alt="">
      <form><label>Введите Юзернейм<input name="username" placeholder="@username" autocomplete="off" pattern="@?[A-Za-z0-9_]{5,32}" required></label>
      <p role="status"></p><button class="btn bw">Выдать медаль</button></form>
      <button type="button" class="btn bo" data-reward-back>К медалям</button>${closeButton}`;
    dialog.querySelector('input').focus();
  });
  dialog.addEventListener('submit',async event=>{
    event.preventDefault();
    if(busy || !selected)return;
    const form=event.target, status=form.querySelector('[role=status]'), button=form.querySelector('button');
    busy=button.disabled=true;
    try {
      const {data,error}=await client.rpc('skylon_grant_helper_medal',{
        p_username:form.elements.username.value,p_tier:selected
      });
      status.textContent=error?describe(error):data?.granted?'Медаль выдана.':'У игрока уже есть эта медаль.';
      if(data?.granted)form.reset();
    } finally {busy=button.disabled=false;}
  });
}

export function setupPlayerRewards({client,user,profile,collection,award,game,onChange,legacy,legacyEquip}) {
  let state={medals:[],equipped:null,cents:0}, timer, version=0, polling=false, playing=false, currentAward, candidate, pending, equipping=false, acknowledging=false;
  const status=game.querySelector('[role=status]');
  const choices=[...game.querySelectorAll('[data-orbit]')];
  const submit=game.querySelector('[data-play-orbit]');
  let selectedOrbit;
  function selectOrbit(choice) {
    selectedOrbit=choice;
    if(choice) game.dataset.selected=choice;
    else delete game.dataset.selected;
    choices.forEach(button=>button.setAttribute('aria-pressed',String(button.dataset.orbit===choice)));
    if(submit)submit.disabled=playing || !choice;
  }

  function showAward() {
    if(document.hidden || award.open || acknowledging)return;
    const medal=state.medals.find(item=>item.unseen && knownTier(item.tier));
    if(!medal)return;
    currentAward=medal.tier;
    const nickname=profile()?.nickname || user()?.user_metadata?.nickname || 'участник SKYLON';
    award.dataset.tier=medal.tier;
    const shards=medal.tier==='brilliant'?Array.from({length:14},(_,i)=>
      `<i style="--angle:${i*360/14}deg;--delay:${i*32}ms;--distance:${105+i%4*22}px"></i>`).join(''):'';
    award.innerHTML=`<div class="award-stage"><div class="award-shards" aria-hidden="true">${shards}</div>
      <p>Вам выдана медаль помощника уровня</p><h2>${tiers[medal.tier].level}</h2>
      <img src="${helperArt(medal.tier)}" alt="Медаль ${tiers[medal.tier].label}" width="300" height="240">
      <p class="award-thanks">Спасибо Вам за поддержку, ${esc(nickname)}!</p>
      <button type="button" class="btn bw" data-reward-close>Закрыть</button></div>`;
    award.showModal();
  }

  async function load() {
    const viewer=user()?.id, token=version;
    if(!viewer || document.hidden || polling || playing || equipping || acknowledging)return;
    polling=true;
    try{
      const {data,error}=await client.rpc('skylon_player_rewards');
      if(token!==version || user()?.id!==viewer || error || !Array.isArray(data?.medals))return;
      const changed=data.cents!==state.cents || data.equipped!==state.equipped || data.medals.length!==state.medals.length;
      state=data;
      if(changed)onChange();
      showAward();
    }finally{polling=false;}
  }

  function stop(){
    version++;clearInterval(timer);timer=null;
    state={medals:[],equipped:null,cents:0};
    pending=null;currentAward=null;candidate=null;status.textContent='';selectOrbit(undefined);
    delete game.dataset.landed;
    delete game.dataset.outcome;
    if(collection.open)collection.close();
    if(award.open)award.close();
  }
  function start(){
    if(!timer)timer=setInterval(()=>void load(),8000);
    void load();
  }
  document.addEventListener('visibilitychange',()=>{if(timer && !document.hidden)void load();});

  award.addEventListener('click',event=>{if(event.target.closest('[data-reward-close]'))award.close();});
  award.addEventListener('close',async()=>{
    const tier=currentAward, viewer=user()?.id, token=version;
    currentAward=null;
    if(!tier || !viewer)return;
    acknowledging=true;
    const entry=state.medals.find(item=>item.tier===tier);
    if(entry)entry.unseen=false;
    const {error}=await client.rpc('skylon_helper_medal_state',{p_action:'seen',p_tier:tier});
    acknowledging=false;
    if(token!==version || user()?.id!==viewer)return;
    if(error && entry)entry.unseen=true;
    if(!error)showAward();
  });

  function showCollection(){
    candidate=null;
    const items=[...state.medals.filter(item=>knownTier(item.tier)).map(item=>helperEntry(item.tier)),...legacy()];
    collection.innerHTML=`<h2>Мои медали</h2><p>Медалей: ${items.length}</p>${items.length?medalTiles(items):'<p>Пока нет медалей.</p>'}${closeButton}`;
    if(!collection.open)collection.showModal();
  }
  collection.addEventListener('click',async event=>{
    const button=event.target.closest('button');
    if(!button || equipping || playing)return;
    if(button.hasAttribute('data-reward-close'))collection.close();
    if(button.hasAttribute('data-reward-back'))showCollection();
    const key=button.dataset.rewardPick;
    if(key) {
      const item=knownTier(key)?helperEntry(key):legacy().find(entry=>entry.key===key);
      if(!item)return;
      candidate=item;
      collection.innerHTML=`<h2>${esc(item.label)}</h2><img class="reward-selected" src="${item.art}" alt="">
        <p role="status"></p><button type="button" class="btn bw" data-reward-equip>Надеть</button>
        <button type="button" class="btn bo" data-reward-back>К списку медалей</button>${closeButton}`;
    }
    if(!button.hasAttribute('data-reward-equip') || !candidate)return;
    const viewer=user()?.id, token=++version;
    equipping=button.disabled=true;
    const tier=knownTier(candidate.key)?candidate.key:null;
    const result=collection.querySelector('[role=status]');
    try {
      if(!tier)await legacyEquip(candidate.key);
      if(token!==version || user()?.id!==viewer)return;
      if(tier || state.equipped) {
        const {error}=await client.rpc('skylon_helper_medal_state',{p_action:tier?'equip':'unequip',p_tier:tier});
        if(error)throw error;
      }
      if(token!==version || user()?.id!==viewer)return;
      state.equipped=tier;
      onChange();
      if(collection.open)collection.close();
    }catch(error){result.textContent=describe(error);}
    finally{equipping=button.disabled=false;}
  });

  game.addEventListener('click',async event=>{
    const page=game.closest('.pg');
    const orbit=event.target.closest('button[data-orbit]')?.dataset.orbit;
    if(orbit && !playing) {
      selectOrbit(orbit);
      delete game.dataset.outcome;
      status.textContent=`Выбрана ${orbitNames[orbit].toLowerCase()}.`;
      startGameCue(page,orbit);
      return;
    }
    if(!event.target.closest('[data-play-orbit]'))return;
    const choice=selectedOrbit, viewer=user()?.id;
    if(!viewer || playing || equipping || !Object.hasOwn(orbitNames,choice))return;
    const pendingKey='skylon.orbit.'+viewer;
    if(!pending){
      try{pending=JSON.parse(sessionStorage.getItem(pendingKey));}catch{}
      if(!pending || !Object.hasOwn(orbitNames,pending.choice) || typeof pending.id!=='string') {
        pending={choice,id:crypto.randomUUID()};
        try{sessionStorage.setItem(pendingKey,JSON.stringify(pending));}catch{}
      }
    }
    const finishRound=()=>{pending=null;try{sessionStorage.removeItem(pendingKey);}catch{}};
    if(pending.choice!==choice){status.textContent='Чтобы проверить прошлый ход, выберите ту же орбиту.';return;}
    const token=++version;
    playing=true;
    choices.forEach(button=>button.disabled=true);
    if(submit)submit.disabled=true;
    delete game.dataset.landed;
    game.dataset.spinning='true';
    const started=performance.now();
    status.textContent='Орбита выбирается…';
    startGameCue(page,'orbit');
    try {
      const {data,error}=await client.rpc('skylon_play_orbit',{p_choice:choice,p_operation:pending.id});
      if(token!==version || user()?.id!==viewer)return;
      if(error){
        if(['22023','42501','55000','PGRST202'].includes(error.code))finishRound();
        status.textContent=describe(error);return;
      }
      if(!matchMedia('(prefers-reduced-motion: reduce)').matches && !document.body.classList.contains('v11reduce')){
        await new Promise(resolve=>setTimeout(resolve,Math.max(0,650-(performance.now()-started))));
      }
      if(token!==version || user()?.id!==viewer)return;
      finishRound();
      const won=data.landed===choice;
      game.dataset.landed=data.landed;
      game.dataset.outcome=won?'win':'loss';
      state.cents=data.cents;
      onChange(data.gold);
      playGameCue(page,won?'reward':'settled');
      status.textContent=won
        ? `${orbitNames[data.landed]} · Выплата 0,10 G, чистый выигрыш 0,05 G.`
        : `${orbitNames[data.landed]} · Списана ставка 0,05 G.`;
    }finally{playing=false;delete game.dataset.spinning;choices.forEach(button=>button.disabled=false);if(submit)submit.disabled=!selectedOrbit;}
  });

  return {start,stop,showCollection,cents:()=>state.cents,equipped:()=>state.equipped,count:()=>state.medals.length};
}
