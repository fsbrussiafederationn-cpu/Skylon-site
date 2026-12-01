import { competitionPacks } from './competition.js';

export const art = '/web/skycases/';
const fragments = [
  ['uncommon-fragment', 'Uncommon Fragment', '82,118%'],
  ['rare-fragment', 'Rare Fragment', '12,62%'],
  ['epic-fragment', 'Epic Fragment', '4,73%'],
  ['legendary-fragment', 'Legendary Fragment', '0,47%'],
  ['arcane-fragment', 'Arcane Fragment', '0,06%'],
  ['nameless-fragment', 'Nameless Fragment', '0,002%']
];
const skins = [
  ['akr12-pixel-camouflage', 'AKR12 Pixel Camouflage', '', 'rare'],
  ['desert-eagle-blood', 'Desert Eagle Blood', '', 'uncommon'],
  ['desert-eagle-predator', 'Desert Eagle Predator', '', 'rare'],
  ['g22-nest', 'G22 Nest', '', 'arcane'],
  ['g22-pixel-camouflage', 'G22 Pixel Camouflage', '', 'common'],
  ['izobrazhenie_2026-07-22_180902774', 'Karambit Gold', '', 'nameless'],
  ['izobrazhenie_2026-07-28_223741701', 'G22 Relic', '', 'nameless'],
  ['izobrazhenie_2026-07-28_223832814', 'USP Genesis', '', 'nameless'],
  ['izobrazhenie_2026-07-28_224034774', 'AWM Sport V2', '', 'nameless'],
  ['izobrazhenie_2026-07-28_224049020', 'AWM Treasure Hunter', '', 'nameless'],
  ['izobrazhenie_2026-07-28_224154248', 'Charm Black Spot', '', 'nameless'],
  ['izobrazhenie_2026-07-28_224227021', 'Charm V2', '', 'nameless'],
  ['m9-bayonet-ancient', 'M9 Bayonet Ancient', '', 'arcane'],
  ['m9-bayonet-dragon-glass', 'M9 Bayonet Dragon Glass', '', 'arcane'],
  ['m9-bayonet-scratch', 'M9 Bayonet Scratch', '', 'arcane'],
  ['m9-bayonet-universe', 'M9 Bayonet Universe', '', 'arcane']
];
export const cases = [
  { code:'fragments', title:'Fragment Box', image:'fragment-box', tone:'gold', price:10, items:fragments },
  { code:'gift-box', title:'Gift Box', image:'gift-box', tone:'elite', price:100, items:skins }
];
const pct = new Intl.NumberFormat('ru-RU',{maximumFractionDigits:3});
const giftTiers = {common:'neutral',uncommon:'green',rare:'blue',arcane:'red',nameless:'amber'};
const competitionItems = competitionPacks.map(({tier,skin})=>['competition-'+(tier-1),skin,'','competition']);
const inventoryCases = [...cases, {code:'competition',items:competitionItems}];
export const tone = (odds,rarity) => {
  if (rarity) return giftTiers[rarity] || 'violet';
  const value = Number(odds.replace(',','.').replace('%',''));
  return value >= 10 ? 'blue' : value >= 4 ? 'violet' : value >= 1 ? 'pink' : value >= .1 ? 'amber' : 'red';
};
const errorMessages = {
  case_balance:'Недостаточно Gold.',
  case_closed:'Открытие кейсов временно недоступно.',
  case_config:'Кейс временно недоступен.',
  case_forbidden:'Открытие недоступно для этого аккаунта.',
  case_operation_used:'Этот запрос уже обработан.',
  PGRST202:'Открытие появится после обновления сервера.'
};
const renderItem = ([id,name,odds,rarity],showOdds=true) => `<li data-rarity="${tone(odds,rarity)}">
  <img src="${art}${id}.webp" width="200" height="100" alt="" ${showOdds?'loading="lazy"':''} decoding="async">
  <span>${name}</span>${showOdds && odds?`<b>${odds}</b>`:''}</li>`;

export function setupSkyCases(root,ownership,dialog,client,{user,updateBalance,inspectItem}) {
  let catalog = new Map(), generation = 0, loadRequest = 0, busy = false, animation;
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');
  const status = ownership.querySelector('[role=status]');
  const retry = ownership.querySelector('button');
  const grid = ownership.querySelector('ul');
  const advisory = (text) => {dialog.querySelector('[data-case-dialog-status]').textContent=text;};
  const keyFor = code => `skylon.case.${user()?.id}.${code}`;
  function products(caseItem) {
    const current = catalog.get(caseItem.code);
    return caseItem.items.map(([id,name,fallbackOdds,rarity])=>[id,name,
      !rarity && Number.isInteger(current?.items?.[id])?`${pct.format(current.items[id]/1000)}%`:fallbackOdds,rarity]);
  }

  function renderTiers(box,current) {
    return Object.keys(giftTiers).map(rarity=>{
      const items=products(box).filter(item=>item[3]===rarity);
      const oldWeight=items.every(([id])=>Number.isInteger(current?.items?.[id]))
        ? items.reduce((sum,[id])=>sum+current.items[id],0) : null;
      const weight=current?.rarities?.[rarity] ?? oldWeight;
      return `<section class="gift-box-tier" data-rarity="${giftTiers[rarity]}"><h3>${rarity}
        <span>${Number.isInteger(weight)?pct.format(weight/1000)+'%':'—'}</span></h3>
        <ul class="sky-case-rewards">${items.map(item=>renderItem(item)).join('')}</ul></section>`;
    }).join('');
  }

  function render() {
    const expanded = new Set([...root.querySelectorAll('details[open]')].map(e=>e.dataset.case));
    root.innerHTML = cases.map(box=>{
      const current = catalog.get(box.code);
      const price = Number.isSafeInteger(current?.price) && current.price>0 ? current.price : box.price;
      return `<details class="competition-tier sky-case" data-case="${box.code}" data-tone="${box.tone}" ${expanded.has(box.code)?'open':''}>
        <summary><img src="${art}${box.image}.webp" width="200" height="100" alt="" loading="lazy" decoding="async">
          <span><strong>${box.title}</strong><small>${price} G за открытие</small></span></summary>
        <div class="sky-case-action"><button type="button" class="btn bw" data-open-case="${box.code}" ${current?.enabled?'':'disabled'}>Открыть за ${price} G</button>
          ${current?.enabled?'':'<p>Открытие пока недоступно.</p>'}</div>
        ${box.code==='gift-box'?renderTiers(box,current):
          `<ul class="sky-case-rewards">${products(box).map(item=>renderItem(item)).join('')}</ul>`}
      </details>`;
    }).join('');
  }

  function renderInventory(inventory) {
    const owned = inventory.flatMap(({case_code,item_code,quantity})=>{
      const box = inventoryCases.find(entry=>entry.code===case_code);
      const item = box && products(box).find(([id])=>id===item_code);
      return item && Number.isSafeInteger(quantity) && quantity>0 ? [[box.code,item,quantity]] : [];
    });
    grid.innerHTML = owned.map(([caseCode,[id,name,odds,rarity],quantity])=>`
      <li class="inventory-item" data-rarity="${tone(odds,rarity)}"><button type="button" class="inventory-inspect" data-box="${caseCode}" data-item="${id}">
        <img src="${caseCode==='competition'?'/web/competition/skin-'+(Number(id.slice(12))+1):art+id}.webp" width="200" height="100" alt="" loading="lazy" decoding="async">
        ${quantity>1?`<span class="inventory-quantity" aria-label="Количество: ${quantity}">×${quantity}</span>`:''}
        <span class="inventory-name">${name}</span></button>
      </li>`).join('');
    status.textContent = owned.length ? '' : 'Нет предметов';
  }

  async function load() {
    const viewer=user()?.id, current=generation, request=++loadRequest;
    if (!viewer) return;
    if (!grid.children.length) status.textContent='Загрузка инвентаря…';
    retry.hidden=true;
    const {data,error}=await client.rpc('skylon_web_cases');
    if(current!==generation || user()?.id!==viewer || request!==loadRequest)return;
    if(error || !Array.isArray(data?.catalog) || !Array.isArray(data?.inventory)) {
      status.textContent='Не удалось загрузить инвентарь.';
      retry.hidden=false;
      return;
    }
    catalog = new Map(data.catalog.map(row=>[row.code,row]));
    render();
    renderInventory(data.inventory);
  }
  grid.addEventListener('click',event=>{
    const item=event.target.closest('button[data-item]');
    if(item)inspectItem(item.dataset.box,item.dataset.item);
  });
  retry.addEventListener('click',()=>void load());

  function clear() {
    generation++;
    busy=false;
    animation?.cancel();
    animation=null;
    if(dialog.open)dialog.close();
    catalog.clear();
    grid.replaceChildren();
    status.textContent='Загрузка инвентаря…';
    retry.hidden=true;
    render();
  }

  async function roll(box,prize) {
    if(reduce.matches || document.body.classList.contains('v11reduce'))return;
    const reel=dialog.querySelector('.case-reel');
    const items=products(box);
    const stop=36, visible=stop+5;
    const itemsOnReel=Array.from({length:visible},(_,i)=>i===stop?prize:items[Math.floor(Math.random()*items.length)]);
    reel.innerHTML=itemsOnReel.map(item=>renderItem(item,false)).join('');
    const viewport=reel.parentElement;
    viewport.hidden=false;
    const position=i=>viewport.clientWidth/2-reel.children[i].offsetLeft-reel.children[i].offsetWidth/2;
    const from=position(2), to=position(stop);
    const translate=x=>`translate3d(${x}px,0,0)`;
    const rolling=animation=reel.animate([
      {transform:translate(from),easing:'cubic-bezier(.12,.75,.22,1)'},
      {transform:translate(to),easing:'linear'}
    ],{duration:5150,fill:'forwards'});
    dialog.querySelector('[data-skip-case]').hidden=false;
    try{await rolling.finished;}catch{}
    if(animation===rolling)animation=null;
  }

  async function open(box) {
    if(busy || !catalog.get(box.code)?.enabled)return;
    const current=++generation;
    busy=true;
    const key=keyFor(box.code);
    let operation=crypto.randomUUID();
    try {operation=sessionStorage.getItem(key) || operation;sessionStorage.setItem(key,operation);} catch {}
    dialog.innerHTML=`<div class="case-dialog-body">
      <header><h2>${box.title}</h2><button class="btn bo" type="button" data-close-case aria-label="Закрыть">×</button></header>
      <p data-case-dialog-status role="status">Получаем результат…</p>
      <div class="case-window" hidden><div class="case-marker" aria-hidden="true"></div><ul class="case-reel"></ul></div>
      <button class="btn bo case-skip" type="button" data-skip-case hidden>Показать результат</button>
      <section class="case-reveal" data-case-reveal hidden></section>
    </div>`;
    dialog.showModal();
    try {
      const {data,error}=await client.rpc('skylon_web_open_case',{p_case:box.code,p_operation:operation});
      if(current!==generation)return;
      if(error){
        const code=Object.hasOwn(errorMessages,error.message)?error.message:error.code;
        if(Object.hasOwn(errorMessages,code))try{sessionStorage.removeItem(key);}catch{}
        advisory(errorMessages[code] || 'Не удалось получить результат. Повторите открытие, чтобы проверить тот же запрос.');
        return;
      }
      const prize=products(box).find(([id])=>id===data?.item);
      if(!prize){advisory('Результат недоступен. Повторите запрос.');return;}
      try{sessionStorage.removeItem(key);}catch{}
      updateBalance(data.balance);
      void load();
      advisory('Открываем кейс…');
      await roll(box,prize);
      if(current!==generation || !dialog.open)return;
      dialog.querySelector('.case-window').hidden=true;
      dialog.querySelector('[data-skip-case]').hidden=true;
      advisory('Предмет добавлен в коллекцию.');
      const reveal=dialog.querySelector('[data-case-reveal]');
      reveal.innerHTML=`<img class="case-prize-art" src="${art}${prize[0]}.webp" alt="" width="200" height="100"><h3>${prize[1]}</h3><span>${prize[3]?'Редкость · '+prize[3]:'Шанс выпадения '+prize[2]}</span>`;
      reveal.dataset.rarity=tone(prize[2],prize[3]);
      reveal.hidden=false;
    } catch { if(current===generation)advisory('Связь прервалась. Повторите запрос, чтобы получить результат.'); }
    finally {if(current===generation)busy=false;}
  }

  root.addEventListener('click',event=>{
    const code=event.target.closest('[data-open-case]')?.dataset.openCase;
    const box=cases.find(item=>item.code===code);
    if(box)void open(box);
  });
  dialog.addEventListener('click',event=>{
    if(event.target.closest('[data-close-case]'))dialog.close();
    if(event.target.closest('[data-skip-case]'))animation?.finish();
  });
  dialog.addEventListener('close',()=>{
    generation++;
    busy=false;
    animation?.cancel();
    animation=null;
    void load();
  });
  render();
  return {load,clear};
}
