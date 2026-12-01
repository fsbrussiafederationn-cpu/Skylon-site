const money = new Intl.NumberFormat('ru-RU');
const names = {black:'Bronze',platinum:'Silver',premium:'Gold',elite:'Elite Gold',diamond:'Diamond',game:'Sky Game'};
const states = {pending:'На рассмотрении',active:'К погашению',rejected:'Отклонён',paid:'Погашен'};
const messages = {
  bank_forbidden:'Доступ к банку закрыт.',
  bank_locked:'Время банковской сессии истекло. Войдите снова.',
  bank_rate_limited:'Слишком много попыток. Попробуйте через 15 минут.',
  bank_password_length:'Нужен пароль из 10 символов или больше, объёмом до 72 байт.',
  bank_invalid_password:'Неверный банковский пароль.',
  bank_already_configured:'Пароль уже установлен. Откройте банк снова.',
  bank_setup_required:'Сначала установите банковский пароль.',
  bank_maintenance:'Операции временно приостановлены.',
  bank_card_required:'Выберите свою активную карту.',
  bank_card_blocked:'Карта заблокирована до погашения кредита.',
  bank_recipient:'Получатель по этому username недоступен.',
  bank_balance:'Недостаточно Skycoin.',
  bank_amount:'Укажите целую сумму Skycoin больше нуля.',
  bank_open_loan:'У вас уже есть открытый кредит или заявка.',
  bank_email:'Укажите подтверждённую почту своего аккаунта.',
  bank_application:'Укажите цель кредита и отметьте галочку.',
  bank_loan_state:'Заявка уже обработана или недоступна.',
  bank_request_used:'Этот запрос уже обработан. Обновите банк.',
  PGRST202:'Банк откроется после обновления сервера.'
};
const message = code => messages[code] || 'Операцию не удалось завершить. Попробуйте снова.';
const esc = value => String(value ?? '').replace(/[&<>"']/g, char => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
const format = value => money.format(BigInt(value ?? 0));
const balance = value => `${format(value)} SC`;
const notice = '<p class="bank-status" data-status role="status"></p>';
const amountInput = '<label>Сумма в Skycoin<input name="amount" inputmode="numeric" pattern="[1-9][0-9]{0,15}" required></label>';
const cardName = kind => names[kind] || 'Карта SKYLON';

export function setupBank(root, client, {user, cardArt, updateBalance}) {
  let token = null, generation = 0, pending = new Map(), expiry, busy = false;
  const rpc = (action, data = {}, credential = token) => client.rpc('skylon_web_bank',{
    p_action:action,p_token:credential,p_values:data
  });

  function leave() {
    generation++;
    busy=false;
    clearTimeout(expiry);
    const previous = token;
    token = null;
    root.replaceChildren();
    pending.clear();
    if (previous) void rpc('lock',{},previous);
  }

  async function enter() {
    leave();
    const current = generation;
    root.innerHTML = '<div class="bank-access"><p role="status">Подключение к банку…</p></div>';
    const {data,error} = await rpc('status');
    if (current !== generation) return;
    if (error || data?.error) {
      root.querySelector('p').textContent = message(data?.error || error?.code);
      return;
    }
    const setup = !data.configured;
    root.innerHTML = `<form class="bank-access" data-action="${setup?'setup':'unlock'}">
      <span class="bank-mark" aria-hidden="true">S</span>
      <h2>${setup?'Установите пароль банка':'Введите пароль банка'}</h2>
      <p>${setup?'Используйте отдельный пароль для карт и операций. Минимум 10 символов.':'Защищённый доступ к картам и операциям.'}</p>
      <label>Пароль банка<input name="password" type="password" autocomplete="${setup?'new-password':'current-password'}" ${setup?'minlength="10"':''} maxlength="72" required></label>
      ${setup?'<label>Повторите пароль<input name="confirmation" type="password" autocomplete="new-password" minlength="10" maxlength="72" required></label>':''}
      <button class="btn bw">${setup?'Установить и войти':'Войти в банк'}</button>
      ${notice}</form>`;
    root.querySelector('input').focus({preventScroll:true});
  }

  function render(data, success='') {
    const cards = data.cards || [];
    const usable = cards.filter(card=>!card.blocked);
    const loans = data.loans || [];
    const openLoan = loans.some(loan=>['pending','active'].includes(loan.state));
    root.innerHTML = `<div class="bank-dashboard">
      <div class="bank-balance"><div><span>Доступно</span><strong>${balance(data.balance)}</strong></div><button class="btn bo" type="button" data-lock>Закрыть доступ</button></div>
      <p class="bank-status" data-dashboard-status role="status">${esc(success)}</p>
      <section><h2>Мои карты</h2><div class="bank-cards">
      ${cards.map(card=>`<article class="bank-card" data-tone="${esc(card.kind)}">${cardArt(card.kind)}
        <h3>${cardName(card.kind)}</h3><span class="bank-number">SK ${esc(card.number.match(/.{4}/g)?.join(' '))}</span>
        ${card.blocked?'<p class="bank-blocked">Карта заблокирована</p>':`<form data-action="renumber">
        <input type="hidden" name="kind" value="${esc(card.kind)}"><input type="hidden" name="previous" value="${esc(card.number)}"><button class="btn bo">Сменить номер</button>${notice}</form>`}</article>`).join('')
        || '<p>У вас пока нет карт.</p>'}
      </div><button class="btn bo bank-catalog" type="button" onclick="switchPage('black',null)">Каталог карт</button></section>
      <div class="bank-tools">
        <section><h2>Перевод по username</h2>${usable.length?`<form data-action="transfer">
          <label>Карта отправителя<select name="kind">${usable.map(card=>`<option value="${esc(card.kind)}">${cardName(card.kind)} · ${esc(card.number.slice(-4))}</option>`).join('')}</select></label>
          <label>Username получателя<input name="username" placeholder="@username" autocomplete="off" pattern="@?[A-Za-z0-9_]{5,32}" required></label>
          ${amountInput}<button class="btn bw">Перевести Skycoin</button>${notice}</form>`:'<p>Для перевода нужна активная карта.</p>'}</section>
        <section><h2>Кредит в Skycoin</h2>${openLoan?'<p>Новая заявка доступна после закрытия текущей.</p>':`<form data-action="apply">
          ${amountInput}<label>На что нужен кредит?<textarea name="purpose" minlength="5" maxlength="500" required></textarea></label>
          <label>Почта аккаунта<input name="email" type="email" autocomplete="email" maxlength="254" value="${esc(user()?.email)}" required></label>
          <p>Администратор решает, одобрить ли заявку. К погашению — выданная сумма, без процентов.</p>
          <label class="bank-agreement"><input type="checkbox" name="agreed" required><span>Я согласен продать своё очко админу если не закрою кредит <small>Шутка</small></span></label>
          <button class="btn bw">Отправить заявку</button>${notice}</form>`}</section>
      </div>
      ${loans.length?`<section class="bank-loans"><h2>Мои заявки</h2>${loans.map(loan=>`
        <article><div><strong>${balance(loan.amount)}</strong><span>${states[loan.state] || ''}</span></div>
        ${loan.state==='active'?`<form data-action="repay"><input type="hidden" name="loan" value="${esc(loan.id)}">
          <button class="btn bo">Погасить полностью</button>${notice}</form>`:''}</article>`).join('')}</section>`:''}
    </div>`;
  }

  root.addEventListener('click', event => { if (event.target.closest('[data-lock]')) void enter(); });
  root.addEventListener('submit',async event => {
    const form = event.target;
    const action = form.dataset.action;
    if (!action) return;
    event.preventDefault();
    const button = form.querySelector('button'), status = form.querySelector('[data-status]');
    if (button.disabled || busy) return;
    const fields = Object.fromEntries(new FormData(form));
    const current = generation;
    if (action==='setup' && fields.password!==fields.confirmation) {
      status.textContent = 'Пароли не совпадают.';
      return;
    }
    if (action==='apply') fields.agreed = form.elements.agreed.checked;
    if (['transfer','apply'].includes(action)) {
      const signature = JSON.stringify(fields);
      let operation = pending.get(action);
      if (operation?.signature !== signature) {
        operation = {signature,id:crypto.randomUUID()};
        pending.set(action,operation);
      }
      fields.operation = operation.id;
    }
    if (action==='transfer' && !confirm(`Перевести ${balance(fields.amount)} пользователю ${fields.username}?`)) return;
    if (action==='repay' && !confirm('Погасить кредит полностью?')) return;
    if (action==='renumber' && !confirm('Заменить текущий номер карты новым?')) return;
    button.disabled = true;
    busy=true;
    status.textContent = 'Обработка…';
    try {
      const auth = action==='setup' || action==='unlock';
      const {data,error} = await rpc(action,auth?{password:fields.password}:fields);
      if (current !== generation) return;
      if (auth) form.reset();
      if (data?.error==='bank_locked') { await enter(); root.querySelector('[data-status]')?.append(message('bank_locked')); return; }
      if (error || data?.error) {status.textContent=message(data?.error || error?.code || error?.message);return;}
      if (auth) {
        token = data.token;
        expiry = setTimeout(()=>{if (current===generation) void enter();},15*60*1000);
        const snapshot = await rpc('dashboard');
        if (current !== generation) return;
        if (snapshot.error || snapshot.data?.error) {status.textContent=message(snapshot.data?.error || snapshot.error?.code);return;}
        render(snapshot.data);
      } else {
        pending.delete(action);
        render(data,({transfer:'Перевод выполнен.',apply:'Заявка отправлена администратору.',repay:'Кредит погашен.',renumber:'Номер карты изменён.'})[action]);
        if (action==='transfer' || action==='repay') updateBalance();
      }
    } catch { if (current===generation) status.textContent=message(); }
    finally {if(current===generation)busy=false;button.disabled=false;}
  });
  return {enter,leave};
}

export function setupBankAdmin(root,client) {
  const request = (action,loan=null,kind=null) => client.rpc('skylon_web_bank_admin',{p_action:action,p_loan:loan,p_kind:kind});
  const list = root.querySelector('[data-bank-requests]');
  const status = root.querySelector('[data-status]');
  let generation = 0;

  async function load() {
    const current = ++generation;
    root.hidden = false;
    list.textContent = 'Загрузка заявок…';
    const {data,error} = await request('list');
    if (current!==generation) return;
    if (error || !Array.isArray(data)) {list.textContent=message(error?.code);return;}
    list.innerHTML = data.map(loan=>`<article class="bank-admin-loan">
      <h3>${balance(loan.amount)} · ${esc(states[loan.state])}</h3>
      <p>${loan.username?'@'+esc(loan.username)+' · ':''}${esc(loan.email)}</p><p>${esc(loan.purpose)}</p>
      <div class="bank-admin-actions">
      ${loan.state==='pending'?`<button data-review="approve" data-id="${esc(loan.id)}">Одобрить</button>
        <button data-review="reject" data-id="${esc(loan.id)}">Отклонить</button>`:''}
      ${loan.state==='active'?(loan.cards||[]).map(card=>`<button data-review="${card.blocked?'unblock':'block'}" data-id="${esc(loan.id)}" data-kind="${esc(card.kind)}">
        ${card.blocked?'Разблокировать':'Заблокировать'} ${cardName(card.kind)}</button>`).join(''):''}</div></article>`).join('') || 'Заявок пока нет.';
  }
  root.addEventListener('click',async event=>{
    const button = event.target.closest('button');
    if (!button || button.disabled) return;
    if (button.hasAttribute('data-refresh')) {await load();return;}
    const {review,id,kind} = button.dataset;
    if (!review || !confirm(button.textContent.trim()+'?')) return;
    const current = generation;
    button.disabled = true;
    status.textContent = 'Обработка…';
    try {
      const {data,error} = await request(review,id,kind || null);
      if(current!==generation)return;
      status.textContent=error || data?.error?message(data?.error || error?.code):'Действие выполнено.';
      if (!error && !data?.error) await load();
    } finally {button.disabled=false;}
  });
  return {load,hide(){ generation++;root.hidden=true;list.replaceChildren();status.textContent=''; }};
}
