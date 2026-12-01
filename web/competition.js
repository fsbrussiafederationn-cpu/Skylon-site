export const competitionPacks = [
  {tier:1,name:'Bronze',skin:'Five-Seven Competitive',price:50,color:'#d39a70'},
  {tier:2,name:'Silver',skin:'TEC-9 Restored',price:100,color:'#c7d9ee'},
  {tier:3,name:'Gold',skin:'AKR Storm',price:500,color:'#ffdb82'},
  {tier:4,name:'Elite Gold',skin:'M4 Storm',price:899,color:'#ffbd63'},
  {tier:5,name:'Diamond',skin:'Butterfly Storm',price:1999,color:'#a2e8ff'}
];
const number = new Intl.NumberFormat('ru-RU');
const errors = {
  PGRST202:'Покупка станет доступна после обновления сервера.',
  pack_balance:'Недостаточно Skycoin.',
  pack_closed:'Покупки приостановлены.',
  pack_order:'Сначала получите предыдущий набор.',
  pack_invalid:'Набор не найден.',
  pack_owned:'Этот набор уже получен.',
  pack_forbidden:'Покупка недоступна для этого аккаунта.',
  pack_operation_used:'Этот запрос уже обработан.'
};
const medal = tier=>`/web/skycases/medal-${tier}.webp`;

function prepareSound() {
  const Audio = window.AudioContext || window.webkitAudioContext;
  if (!Audio) return null;
  try {
    const audio = new Audio();
    void audio.resume().catch(()=>{});
    return audio;
  } catch {
    return null;
  }
}

function playAssembly(audio) {
  if (!audio || audio.state !== 'running') return;
  const start = audio.currentTime;
  const notes = [[.2,165,.35],[.43,247,.35],[.66,330,.4],[.88,392,.4],[1.13,523,.75],[1.13,659,.7],[1.16,784,.65]];
  for (const [offset,frequency,length] of notes) {
    const oscillator = audio.createOscillator();
    const volume = audio.createGain();
    const time = start + offset;
    oscillator.type = 'sine';
    oscillator.frequency.value = frequency;
    volume.gain.setValueAtTime(.001,time);
    volume.gain.exponentialRampToValueAtTime(.045,time+.04);
    volume.gain.exponentialRampToValueAtTime(.001,time+length);
    oscillator.connect(volume).connect(audio.destination);
    oscillator.start(time);
    oscillator.stop(time+length);
  }
}

export function setupCompetition(root,award,collection,client,{user,updateBalance}) {
  const status = root.querySelector('[data-pack-status]');
  const buttons = [...root.querySelectorAll('[data-buy-pack]')];
  let owned = new Set(), prices = {}, enabled = false, busy = false, version = 0, request = 0, audio;
  const keyFor = tier=>`skylon.competition.${user()?.id}.${tier}`;
  function pending(tier) {
    try { return sessionStorage.getItem(keyFor(tier)); } catch { return null; }
  }
  function stopSound() {
    if (audio) void audio.close().catch(()=>{});
    audio = null;
  }

  function render() {
    for (const button of buttons) {
      const tier = Number(button.dataset.buyPack);
      const canRetry = !!pending(tier);
      const purchased = owned.has(tier);
      const price = prices[tier] ?? competitionPacks[tier-1].price;
      button.disabled = busy || (!canRetry && (!enabled || purchased || (tier>1 && !owned.has(tier-1))));
      button.textContent = canRetry ? 'Проверить покупку' : purchased ? 'Набор получен' :
        tier>1 && !owned.has(tier-1) ? 'Сначала предыдущий набор' : `Купить за ${number.format(price)} SC`;
      button.closest('details').querySelector('[data-pack-price]').textContent = number.format(price)+' SC';
    }
    collection.hidden = owned.size===0;
    collection.querySelector('ul').innerHTML = competitionPacks.filter(pack=>owned.has(pack.tier))
      .map(pack=>`<li><img src="${medal(pack.tier)}" alt="" width="90" height="90"><strong>${pack.name}</strong></li>`).join('');
  }

  async function load() {
    const viewer = user()?.id, token = ++request;
    if (!viewer) return;
    const {data,error} = await client.rpc('skylon_competition');
    if (request!==token || user()?.id!==viewer) return;
    if (error || !Array.isArray(data?.owned)) {
      status.textContent = errors[error?.code] || 'Не удалось загрузить наборы.';
      return;
    }
    enabled = data.enabled===true;
    prices = data.prices || {};
    owned = new Set(data.owned);
    status.textContent = enabled ? '' : errors.pack_closed;
    render();
  }

  function reveal(pack) {
    award.style.setProperty('--pack-light',pack.color);
    const art = medal(pack.tier);
    award.innerHTML = `<div class="pack-award-stage">
      <div class="pack-award-halo" aria-hidden="true"></div>
      <div class="pack-medal" aria-hidden="true">
        ${Array.from({length:4},(_,i)=>`<img src="${art}" class="pack-piece" data-piece="${i}" alt="">`).join('')}
        <img src="${art}" class="pack-complete" alt="">
      </div>
      <div class="pack-award-copy"><p>Competition Pack получен</p><h2>${pack.name}</h2>
      <p>Медаль и ${pack.skin} добавлены в коллекцию.</p>
      <button type="button" class="btn bo" data-pack-close>Готово</button></div>
    </div>`;
    award.showModal();
    const sound = audio;
    if (sound) void sound.resume().then(()=>{
      if (audio===sound && award.open) playAssembly(sound);
    }).catch(()=>{});
  }

  async function buy(pack) {
    const viewer = user()?.id;
    if (!viewer || busy) return;
    let operation = pending(pack.tier);
    const price = prices[pack.tier];
    if (!operation && (!enabled || !Number.isSafeInteger(price))) return;
    stopSound();
    audio = prepareSound();
    if (!operation && !confirm(`Купить ${pack.name} за ${number.format(price)} SC?`)) {
      stopSound();
      return;
    }
    const key = keyFor(pack.tier), token = version;
    if (!operation) operation = crypto.randomUUID();
    try { sessionStorage.setItem(key,operation); } catch {}
    busy = true;
    render();
    status.textContent = 'Проверяем покупку…';
    try {
      const {data,error} = await client.rpc('skylon_buy_competition',{p_tier:pack.tier,p_operation:operation});
      if (token!==version || viewer!==user()?.id) return;
      if (error || data?.tier!==pack.tier) {
        const message = errors[error?.message] || errors[error?.code];
        if (message) try { sessionStorage.removeItem(key); } catch {}
        status.textContent = message || 'Ответ не получен. Нажмите «Проверить покупку», чтобы повторить запрос.';
        stopSound();
        if (error?.message==='pack_owned') void load();
        return;
      }
      try { sessionStorage.removeItem(key); } catch {}
      request++;
      owned.add(pack.tier);
      updateBalance(Number(data.balance));
      status.textContent = '';
      reveal(pack);
    } catch {
      if (token===version) {
        stopSound();
        status.textContent = 'Ответ не получен. Нажмите «Проверить покупку», чтобы повторить запрос.';
      }
    } finally {
      if (token===version) { busy = false; render(); }
    }
  }

  buttons.forEach(button=>button.addEventListener('click',()=>void buy(competitionPacks[Number(button.dataset.buyPack)-1])));
  award.addEventListener('click',event=>{ if (event.target.closest('[data-pack-close]')) award.close(); });
  award.addEventListener('close',stopSound);
  function clear() {
    version++;
    request++;
    busy = enabled = false;
    prices = {};
    owned.clear();
    status.textContent = '';
    if (award.open) award.close();
    stopSound();
    render();
  }
  return {load,clear};
}
