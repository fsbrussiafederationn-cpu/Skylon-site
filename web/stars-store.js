const number=new Intl.NumberFormat('ru-RU');
const endpoint='/api/telegram-stars';
const states={pending:'Ожидает оплаты',checkout:'Ожидает подтверждения',paid:'Skycoin начислены',expired:'Срок заказа истёк'};
const uuid='[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}';
const linkPattern=new RegExp('^https://t[.]me/[a-z][a-z0-9_]{1,28}bot[?]start=sc_'+uuid+'$','i');

export function setupStarsStore(root,{getAccessToken,refreshBalance}) {
  const panel=root.closest('.pg');
  const status=root.querySelector('[data-stars-status]');
  const choices=root.querySelector('[data-stars-packs]');
  const history=root.querySelector('[data-stars-orders]');
  const openLink=root.querySelector('[data-stars-link]');
  const returnedOrder=new URLSearchParams(location.search).get('order');
  let generation=0, timer=0, loading=false, busy=false, signature='', lastPaid;

  function visible() {
    return panel.classList.contains('active') && !!panel.closest('.app.active') && !document.hidden;
  }

  async function request(options={}) {
    const token=await getAccessToken();
    if (!token) throw new Error('Войдите в аккаунт SKYLON.');
    const unavailable='Оплата Stars временно недоступна.';
    const response=await fetch(endpoint,{
      ...options,
      headers:{authorization:'Bearer '+token,'content-type':'application/json'},
      signal:AbortSignal.timeout(9000)
    }).catch(()=>{throw new Error(unavailable);});
    if (response.status===401) throw new Error('Войдите в аккаунт SKYLON.');
    if (response.status===429) throw new Error('Есть несколько незавершённых заказов. Откройте один из них в истории.');
    if (!response.ok) throw new Error(unavailable);
    return response.json().catch(()=>{throw new Error(unavailable);});
  }

  function render(packs,orders) {
    choices.replaceChildren();
    history.replaceChildren();
    for (const pack of packs) {
      const button=document.createElement('button');
      button.type='button';
      button.className='stars-pack';
      const amount=document.createElement('strong');
      amount.textContent=number.format(pack.sc)+' SC';
      const price=document.createElement('span');
      price.textContent=number.format(pack.stars)+' ⭐';
      button.append(amount,price);
      button.disabled=busy;
      button.addEventListener('click',()=>void create(pack.sc));
      choices.append(button);
    }
    for (const order of orders) {
      const row=document.createElement('li');
      if (order.id===returnedOrder) row.classList.add('stars-order-return');
      const caption=document.createElement('strong');
      caption.textContent=number.format(order.sc)+' SC · '+number.format(order.stars)+' ⭐';
      const state=document.createElement('span');
      state.textContent=states[order.state];
      const id=document.createElement('small');
      id.textContent='Заказ '+order.id;
      row.append(caption,state,id);
      if (linkPattern.test(order.url||'')) {
        const link=document.createElement('a');
        link.href=order.url;
        link.textContent='Открыть в Telegram';
        row.append(link);
      }
      history.append(row);
    }
    history.hidden=!orders.length;
    const paid=orders.find(order=>order.state==='paid')?.id;
    if (paid && paid!==lastPaid) void refreshBalance();
    lastPaid=paid;
  }

  async function load() {
    clearTimeout(timer);
    if (!visible() || loading || busy) return;
    loading=true;
    const current=generation;
    try {
      const data=await request();
      if (current!==generation || busy) return;
      if (!data.available) throw new Error('Оплата Stars пока недоступна.');
      const nextSignature=JSON.stringify(data);
      if (nextSignature!==signature) {
        signature=nextSignature;
        render(data.packs,data.orders);
        status.textContent='Выберите пакет. Счёт придёт в Telegram.';
      }
      if (visible() && data.orders.some(order=>['pending','checkout'].includes(order.state))) {
        timer=setTimeout(()=>void load(),6500);
      }
    } catch (error) {
      if (current!==generation) return;
      status.textContent=error.message;
      choices.replaceChildren();
      signature='';
    } finally {
      if (current===generation) loading=false;
    }
  }

  async function create(sc) {
    if (busy) return;
    busy=true;
    const current=generation;
    choices.querySelectorAll('button').forEach(button=>{button.disabled=true;});
    openLink.hidden=true;
    status.textContent='Создаём заказ…';
    try {
      const order=await request({method:'POST',body:JSON.stringify({sc})});
      if (current!==generation) return;
      if (!linkPattern.test(order.url||'')) throw new Error('Не удалось получить ссылку на счёт.');
      openLink.href=order.url;
      openLink.hidden=false;
      status.textContent='Открываем Telegram…';
      location.assign(order.url);
    } catch (error) {
      if (current===generation) status.textContent=error.message;
    } finally {
      if (current===generation) {
        busy=false;
        choices.querySelectorAll('button').forEach(button=>{button.disabled=false;});
        if (!openLink.hidden && visible()) timer=setTimeout(()=>void load(),6500);
      }
    }
  }

  function leave() {
    generation++;
    clearTimeout(timer);
    loading=busy=false;
    signature='';
    lastPaid=null;
    status.textContent='Проверяем доступность оплаты…';
    openLink.hidden=history.hidden=true;
    openLink.removeAttribute('href');
    history.replaceChildren();
    choices.replaceChildren();
  }

  for (const type of ['focus','pageshow']) window.addEventListener(type,()=>void load());
  document.addEventListener('visibilitychange',()=>void load());
  return {load,leave};
}
