import { art, cases, tone } from './skycases.js';
import { competitionPacks } from './competition.js';

const references = {
  'akr12-pixel-camouflage':70,'desert-eagle-blood':28,'desert-eagle-predator':74.99,'g22-nest':700,
  'g22-pixel-camouflage':12.35,'izobrazhenie_2026-07-22_180902774':155000,'izobrazhenie_2026-07-28_223741701':28952,
  'izobrazhenie_2026-07-28_223832814':44000,'izobrazhenie_2026-07-28_224034774':83869.9,
  'izobrazhenie_2026-07-28_224049020':114947,'izobrazhenie_2026-07-28_224154248':13885,'izobrazhenie_2026-07-28_224227021':10998,
  'm9-bayonet-ancient':9000,'m9-bayonet-dragon-glass':53699,'m9-bayonet-scratch':38000,'m9-bayonet-universe':31000,
  'uncommon-fragment':.04,'rare-fragment':.21,'epic-fragment':1.09,'legendary-fragment':8.48,'arcane-fragment':64,'nameless-fragment':8267
};
const items = cases.flatMap(box=>box.items.map(([id,name,odds,rarity])=>({
  id,name,box:box.code,collection:box.title,image:art+id+'.webp',rarity:tone(odds,rarity),reference:references[id]
})));
competitionPacks.forEach(({tier,skin})=>{
  items.push({id:'competition-'+(tier-1),name:skin,box:'competition',collection:'Competition Pack',image:`/web/competition/skin-${tier}.webp`,rarity:'violet'});
});
const keyOf = (box,id)=>box+'/'+id;
const byKey = new Map(items.map(item=>[keyOf(item.box,item.id),item]));
const money = new Intl.NumberFormat('ru-RU',{maximumFractionDigits:2});
const fmt = value => money.format(Number(value));
const artFor = item => `<img src="${item.image}" alt="" width="200" height="100" loading="lazy" decoding="async">`;
const cover = item => `<div class="market-cover" data-rarity="${item.rarity}">${artFor(item)}<strong>${item.name}</strong></div>`;
const labels = {active:'Выставлен',sold:'Продан',cancelled:'Снят'};
const errors = {
  PGRST202:'Торговля появится после обновления сервера.',
  market_balance:'Недостаточно Gold.',
  market_unavailable:'Предложение уже недоступно.',
  market_no_item:'Нет свободных экземпляров для продажи.',
  market_closed:'Рынок временно закрыт на обслуживание.',
  market_invalid:'Проверьте параметры сделки.',
  market_buyback_price:'Цена выше лимита выкупа SKYLON.'
};
const message = error=>errors[error?.message] || errors[error?.code] || 'Не удалось выполнить запрос. Попробуйте снова.';
const empty = text => `<p class="market-empty">${text}</p>`;

export function setupSkinMarket(root,dialog,client,{user,navigate,onTrade}) {
  const panel=root.querySelector('[data-market-panel]');
  const filters=root.querySelector('[data-market-filters]');
  const status=root.querySelector('[data-market-status]');
  let tab='catalog', selected, snapshot, request=0, busy=false, pending;
  let loadError=false;

  async function load() {
    const current=++request, viewer=user()?.id;
    if(!viewer)return;
    const {data,error}=await client.rpc('skylon_skin_market',{
      p_case:selected?.box ?? null,p_item:selected?.id ?? null
    });
    if(current!==request || user()?.id!==viewer)return;
    loadError=!!error;
    status.textContent=error ? message(error) : '';
    snapshot=error ? null : data;
    render();
  }

  function render() {
    filters.hidden=tab!=='catalog' || !!selected;
    root.querySelectorAll('[data-market-tab]').forEach(button=>button.setAttribute('aria-pressed',String(tab===button.dataset.marketTab)));
    if(tab==='catalog' && !selected) {
      const byItem=new Map((snapshot?.catalog || []).map(row=>[keyOf(row.case_code,row.item_code),row]));
      const query=filters.elements.query.value.trim().toLowerCase();
      const category=filters.elements.category.value;
      const sort=filters.elements.sort.value;
      const results=items.filter(item=>(!category || item.box===category) && item.name.toLowerCase().includes(query));
      const price=item=>byItem.get(keyOf(item.box,item.id))?.price;
      if(sort==='price')results.sort((a,b)=>(price(a)??Infinity)-(price(b)??Infinity));
      if(sort==='reference')results.sort((a,b)=>(b.reference??-1)-(a.reference??-1));
      panel.innerHTML=results.length?`<div class="market-grid">${results.map(item=>{
        const row=byItem.get(keyOf(item.box,item.id));
        return `<button type="button" class="market-tile" data-item="${keyOf(item.box,item.id)}">${cover(item)}
          <span class="market-quote">${row?`<b>от ${fmt(row.price)} G</b><small>Лотов: ${fmt(row.offers)}</small>`:'<small>Нет лотов</small>'}</span>
          <span class="market-reference">${item.reference==null?'Цена SO2 не подтверждена':`SO2 · ${fmt(item.reference)} G`}</span></button>`;
      }).join('')}</div>`:empty('Подходящих предметов нет.');
      return;
    }
    if(tab==='catalog') {
      const offers=snapshot?.offers || [];
      panel.innerHTML=`<button class="btn bo market-back" type="button" data-back>К каталогу</button>
        <div class="market-detail"><div>${cover(selected)}<p>${selected.collection}</p>
          <p>${selected.reference==null?'Цена Standoff 2 не подтверждена':`Ориентир Standoff 2: ${fmt(selected.reference)} G`}</p>
          ${snapshot?.available>0?`<button type="button" class="btn bw" data-sell>Выставить на продажу</button><small>Доступно: ${fmt(snapshot.available)}</small>`:''}</div>
          <div><h2>Предложения SKYLON</h2>${offers.map(offer=>`<div class="market-offer"><b>${fmt(offer.price)} G</b>
          ${offer.mine?'<span>Ваш лот</span>':`<button class="btn bo" type="button" data-buy="${offer.id}" data-price="${offer.price}">Купить</button>`}</div>`).join('')
            ||empty(loadError?'Предложения недоступны.':snapshot?'Нет предложений.':'Загрузка предложений…')}</div></div>`;
      return;
    }
    const rows=(snapshot?.mine || []).filter(row=>tab==='mine'?row.state==='active':row.state!=='active');
    panel.innerHTML=rows.map(row=>{
      const item=byKey.get(keyOf(row.case_code,row.item_code));
      if(!item)return '';
      return `<article class="market-list-row">${artFor(item)}<div><strong>${item.name}</strong><small>${row.bought_by_skylon?'Выкуплен SKYLON':row.purchased?'Куплен':labels[row.state] || ''}</small>${row.state==='active' && row.buyback_at?`<small>Выкуп возможен с ${new Date(row.buyback_at).toLocaleString('ru-RU',{dateStyle:'short',timeStyle:'short'})}</small>`:''}</div>
        <b>${fmt(row.price)} G</b>${row.state==='active'?`<button type="button" class="btn bo" data-cancel="${row.id}">Снять</button>`:''}</article>`;
    }).join('') || empty(loadError?'Данные рынка недоступны.':!snapshot?'Загрузка…':tab==='mine'?'У вас нет активных лотов.':'История сделок пуста.');
  }

  function select(item) {
    selected=item;tab='catalog';snapshot=null;loadError=false;
    render();void load();
  }
  function inspect(box,id) {
    const item=byKey.get(keyOf(box,id));
    if(!item)return;
    dialog.innerHTML=`<h2>${item.name}</h2>${cover(item)}
      <button class="btn bw" type="button" data-find="${keyOf(box,id)}">Найти на рынке</button>
      <button class="btn bo" type="button" data-close>Закрыть</button>`;
    dialog.showModal();
  }
  function showSale() {
    dialog.innerHTML=`<h2>Выставить на продажу</h2>${cover(selected)}
      <form data-sale><label>Цена в Gold SKYLON<input name="price" inputmode="numeric" pattern="[1-9][0-9]{0,15}" required></label>
      <p>Вы получите указанную цену целиком.</p>
      ${snapshot?.buyback_limit>0?`<label class="skin-buyback"><input name="auto" type="checkbox">
        <span>Разрешить выкуп SKYLON<small>Цена до ${fmt(snapshot.buyback_limit)} G. Через 24 часа лот попадает в очередь. До 5 выкупов за сутки на игрока.</small></span></label>`:''}
      <p role="status" data-sale-status></p>
      <button class="btn bw">Выставить лот</button></form>
      <button type="button" class="btn bo" data-close>Закрыть</button>`;
    dialog.showModal();
    dialog.querySelector('input').focus();
  }
  async function trade(action,id,price,item,auto=false) {
    if(busy)return;
    busy=true;
    const viewer=user()?.id;
    const saleStatus=dialog.querySelector('[data-sale-status]');
    const button=dialog.querySelector('form button');
    if(button)button.disabled=true;
    try {
      const {data,error}=await (auto
        ? client.rpc('skylon_skin_list',{p_id:id,p_case:item.box,p_item:item.id,p_price:price,p_auto:true})
        : client.rpc('skylon_skin_trade',{
          p_action:action,p_id:id,p_price:price ?? null,p_case:item?.box ?? null,p_item:item?.id ?? null
        }));
      if(user()?.id!==viewer)return;
      if(error) {
        (saleStatus || status).textContent=message(error);
        return;
      }
      pending=null;
      if(action==='list' && dialog.open)dialog.close();
      onTrade(data.balance);
      await load();
      if(user()?.id===viewer)status.textContent=({list:'Лот выставлен.',buy:'Предмет добавлен в инвентарь.',cancel:'Лот снят.'})[action];
    } finally {busy=false;if(button)button.disabled=false;}
  }

  filters.addEventListener('input',render);
  filters.addEventListener('submit',event=>event.preventDefault());
  root.addEventListener('click',event=>{
    const button=event.target.closest('button');
    if(!button || busy)return;
    const {item,marketTab,buy,price,cancel}=button.dataset;
    if(item)select(byKey.get(item));
    else if(marketTab) {tab=marketTab;selected=null;snapshot=null;render();void load();}
    else if(button.hasAttribute('data-back'))select(undefined);
    else if(button.hasAttribute('data-sell'))showSale();
    else if(buy && confirm(`Купить за ${fmt(price)} G?`))void trade('buy',buy,price);
    else if(cancel && confirm('Снять лот с продажи?'))void trade('cancel',cancel);
  });
  dialog.addEventListener('click',event=>{
    const button=event.target.closest('button');
    if(button?.hasAttribute('data-close'))dialog.close();
    if(button?.dataset.find) {
      dialog.close();navigate();select(byKey.get(button.dataset.find));
    }
  });
  dialog.addEventListener('submit',event=>{
    event.preventDefault();
    if(busy || !selected)return;
    const price=event.target.elements.price.value;
    if(!Number.isSafeInteger(Number(price)) || Number(price)<=0)return;
    const auto=event.target.elements.auto?.checked ?? false;
    if(auto && Number(price)>snapshot?.buyback_limit) {
      dialog.querySelector('[data-sale-status]').textContent=message({message:'market_buyback_price'});
      return;
    }
    const signature=keyOf(selected.box,selected.id)+'/'+price+'/'+auto;
    if(pending?.signature!==signature)pending={signature,id:crypto.randomUUID()};
    void trade('list',pending.id,price,selected,auto);
  });
  return {inspect,enter(){select(undefined);},clear(){
    request++;snapshot=null;pending=null;selected=null;tab='catalog';status.textContent='';render();
    if(dialog.open)dialog.close();
  }};
}
