const orderUrl = /^https:\/\/t\.me\/[a-z][a-z0-9_]{1,28}bot\?start=pc_[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const orderStates = {
  pending:'Ожидает оплаты', checkout:'Проверяем оплату', paid:'Промокод выдан',
  expired:'Срок оплаты истёк', refund_pending:'Оформляем возврат', refunded:'99 ⭐ возвращены'
};
const localDate = new Intl.DateTimeFormat('ru-RU',{dateStyle:'medium',timeStyle:'short'});

function node(tag,text,className) {
  const item=document.createElement(tag);
  if (text) item.textContent=text;
  if (className) item.className=className;
  return item;
}

export function setupPromoStore(root,{accessToken,openInbox,onUpdate}) {
  const buy=root.querySelector('[data-promo-buy]');
  const link=root.querySelector('[data-promo-link]');
  const status=root.querySelector('[data-promo-status]');
  const count=root.querySelector('[data-promo-remaining]');
  const orders=root.querySelector('[data-promo-orders]');
  const history=orders.closest('section');
  let generation=0,timer,state,busy=false,loading=false,lastOrderState;

  async function request(method) {
    const token=await accessToken();
    if (!token) throw new Error('Войди в SKYLON, чтобы купить промокод.');
    const response=await fetch('/api/promo-store',{
      method,headers:{authorization:'Bearer '+token},signal:AbortSignal.timeout(9000)
    });
    const data=await response.json().catch(()=>({}));
    if (data.error==='sold_out') throw new Error('Свободные промокоды закончились.');
    if (data.error==='checkout') throw new Error('У тебя уже есть заказ, который ожидает подтверждения.');
    if (!response.ok || (method==='GET' && data.available!==true)) throw new Error('Промокоды пока недоступны.');
    return data;
  }

  function render() {
    buy.disabled=busy || !state?.remaining;
    if (!state) return;
    if (state.remaining===0) count.textContent='Нет в наличии';
    else count.textContent='В наличии: '+state.remaining;
    history.hidden=state.orders.length===0;
    orders.replaceChildren(...state.orders.map(order=>{
      const row=node('li',null,'promo-order');
      const labels=node('div');
      labels.append(node('strong',orderStates[order.state]),node('small','Заказ '+order.id));
      row.append(labels);
      if (order.state==='paid') {
        const open=node('button','Уведомления','promo-secondary');
        open.type='button';
        open.onclick=openInbox;
        row.append(open);
      } else if (orderUrl.test(order.url||'')) {
        const resume=node('a','Продолжить','promo-secondary');
        resume.href=order.url;
        row.append(resume);
      }
      return row;
    }));
    const first=state.orders[0];
    const current=first && first.id+first.state;
    if (current!==lastOrderState && first?.state==='paid') void onUpdate();
    lastOrderState=current;
  }

  async function load() {
    clearTimeout(timer);
    if (!root.classList.contains('active') || document.hidden || loading || busy) return;
    const active=generation;
    loading=true;
    try {
      const data=await request('GET');
      if (active!==generation || busy) return;
      state=data;
      status.textContent='';
      render();
      if (state.orders.some(order=>['pending','checkout','refund_pending'].includes(order.state))) {
        timer=setTimeout(()=>void load(),6000);
      }
    } catch (error) {
      if (active===generation) {
        count.textContent='Недоступно';
        status.textContent=error.message==='Failed to fetch'?'Не удалось загрузить магазин. Попробуй ещё раз.':error.message;
        state=null;
        render();
      }
    } finally { if (active===generation) loading=false; }
  }

  buy.onclick=async()=>{
    if (buy.disabled) return;
    const active=generation;
    busy=true;
    render();
    status.textContent='Готовим счёт…';
    link.hidden=true;
    try {
      const order=await request('POST');
      if (active!==generation) return;
      if (!orderUrl.test(order.url||'')) throw new Error('Не удалось получить ссылку на счёт.');
      link.href=order.url;
      link.hidden=false;
      status.textContent='Открываем Telegram…';
      location.assign(order.url);
    } catch (error) {
      if (active===generation) status.textContent=error.message;
    } finally {
      if (active===generation) {
        busy=false;
        render();
        timer=setTimeout(()=>void load(),6000);
      }
    }
  };
  window.addEventListener('focus',()=>void load());
  document.addEventListener('visibilitychange',()=>void load());
  root.querySelector('[data-promo-refresh]').onclick=()=>void load();

  return {load,leave(){
    generation++;
    clearTimeout(timer);
    state=lastOrderState=null;
    busy=loading=false;
    link.hidden=history.hidden=true;
    link.removeAttribute('href');
    status.textContent='';
    count.textContent='Проверяем наличие…';
    orders.replaceChildren();
    render();
  }};
}

export function renderPromoInbox(root,codes,copy) {
  const list=root.querySelector('[data-promo-codes]');
  list.replaceChildren(...codes.map(order=>{
    const row=node('article',null,'promo-message');
    const subtitle=node('div',null,'promo-message-title');
    subtitle.append(node('strong','Промокод Standoff 2'),node('small',localDate.format(new Date(order.paid_at))));
    const content=node('div',null,'promo-message-code');
    const code=node('code',order.code);
    const button=node('button','Копировать','promo-secondary');
    button.type='button';
    button.onclick=()=>copy(order.code);
    content.append(code,button);
    row.append(subtitle,content);
    return row;
  }));
  root.hidden=codes.length===0;
}

export function setupPromoAdmin(root,supabase) {
  const input=root.querySelector('textarea');
  const status=root.querySelector('[data-promo-admin-status]');
  const counts=root.querySelector('[data-promo-counts]');
  const buttons=[...root.querySelectorAll('[data-promo-action]')];
  let busy=false;

  async function run(action) {
    if (busy) return;
    const codes=input.value.trim().split(/[\s,;]+/).filter(Boolean);
    if (action!=='summary' && (!codes.length || codes.length>500 || codes.some(code=>!/^[a-z0-9]{6,32}$/i.test(code)))) {
      status.textContent='Вставь до 500 кодов. Каждый код должен содержать 6–32 буквы латиницы или цифры.';
      return;
    }
    if (action==='import' && !root.querySelector('[data-promo-confirm]').checked) {
      status.textContent='Подтверди, что партию можно продавать.';
      return;
    }
    if (action==='disable' && !confirm('Снять эти промокоды с продажи?')) return;
    busy=true;
    buttons.forEach(button=>{button.disabled=true;});
    status.textContent='Загрузка…';
    try {
      const {data,error}=await supabase.rpc('skylon_admin_promo_stock',{
        p_action:action,p_codes:action==='summary'?null:codes
      });
      if (error || !data) throw error || new Error();
      counts.textContent=`Доступно: ${data.remaining} · В оплате: ${data.reserved} · Выдано: ${data.issued}`;
      status.textContent=action==='import'? `Добавлено: ${data.affected}. Дубликатов или ранее загруженных кодов: ${codes.length-data.affected}.` :
        action==='disable'? `Снято с продажи: ${data.affected}.` : '';
      if (action!=='summary') {
        input.value='';
        root.querySelector('[data-promo-confirm]').checked=false;
      }
    } catch (error) {
      status.textContent=error.code==='PGRST202'?'Магазин ждёт подключения базы.':'Не удалось обновить склад. Попробуй ещё раз.';
    } finally {
      busy=false;
      buttons.forEach(button=>{button.disabled=false;});
    }
  }
  for (const button of buttons) button.onclick=()=>void run(button.dataset.promoAction);
  return {load:()=>run('summary')};
}
