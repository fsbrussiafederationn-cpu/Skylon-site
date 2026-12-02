const prices = new Intl.NumberFormat('ru-RU');
const dates = new Intl.DateTimeFormat('ru-RU', { day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' });
const states = { queued: 'В очереди', reviewing: 'На разборе', done: 'Готово', refunded: 'SC возвращены' };
const supportedHost = /^(?:(?:www\.|m\.)?youtube\.com|youtu\.be|(?:www\.)?vkvideo\.ru|(?:www\.|m\.)?vk\.com|(?:www\.)?rutube\.ru|drive\.google\.com)$/i;

const messages = {
  review_input: 'Проверь ссылки и длину комментария.',
  review_active: 'У тебя уже есть разбор в очереди.',
  review_full: 'Все места в пилоте заняты.',
  review_closed: 'Приём заявок на паузе.',
  review_balance: 'На балансе недостаточно Skycoin.',
  review_forbidden: 'Эта операция недоступна для твоего аккаунта.',
  review_state: 'Заявку уже обновили. Обнови список.',
  review_profile_missing: 'Вернуть SC не удалось. Профиль игрока удалён.'
};
const message = error => messages[error?.message] ?? 'Не удалось связаться с сервисом. Попробуй ещё раз.';
const currency = amount => prices.format(amount) + ' SC';

function element(tag, value, className) {
  const node = document.createElement(tag);
  if (value) node.textContent = value;
  if (className) node.className = className;
  return node;
}

function safeClip(value) {
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && supportedHost.test(url.hostname) &&
      !url.port && !url.username && !url.password && url.pathname.length > 1 && !/[\s\\]/.test(value);
  } catch {
    return false;
  }
}

function reviewCard(order, title) {
  const card = element('article', null, 'match-order');
  const head = element('div', null, 'match-checkout-head');
  const heading = element('div');
  heading.append(element('h3', title), element('small', dates.format(new Date(order.created_at))));
  const state = element('span', states[order.state], 'match-state');
  state.dataset.state = order.state;
  head.append(heading, state);
  card.append(head);
  const links = element('div', null, 'match-clips');
  order.links.forEach((value, index) => {
    if (!safeClip(value)) return;
    const link = element('a', 'Эпизод ' + (index + 1));
    link.href = value;
    link.target = '_blank';
    link.rel = 'noopener noreferrer';
    links.append(link);
  });
  card.append(links);
  if (order.focus) card.append(element('p', order.focus, 'match-note'));
  if (order.feedback) {
    const feedback = element('div', null, 'match-feedback');
    feedback.append(element('strong', order.state === 'refunded' ? 'Комментарий к возврату' : 'Ответ тренера'),
      element('p', order.feedback));
    card.append(feedback);
  }
  return card;
}

export function setupMatchReviews(root, supabase, { user, topup, refreshBalance }) {
  const form = root.querySelector('[data-review-form]');
  const fields = [...form.querySelectorAll('[name=clip]')];
  const submit = root.querySelector('[data-review-buy]');
  const topupButton = root.querySelector('[data-review-topup]');
  const status = root.querySelector('[data-review-status]');
  const spots = root.querySelector('[data-review-spots]');
  const price = root.querySelector('[data-review-price]');
  const orders = root.querySelector('[data-review-orders]');
  let state, operation, draft, busy = false, generation = 0, loadRevision = 0;

  function render() {
    const active = state?.orders.some(order => ['queued', 'reviewing'].includes(order.state));
    const canOrder = !!(state?.accepting && state.remaining > 0 && !active);
    const enough = state ? Number(state.balance) >= state.price : false;
    submit.disabled = busy || !canOrder || !enough;
    topupButton.hidden = busy || !canOrder || enough;
    if (!state) return;
    const cost = currency(state.price);
    price.textContent = cost;
    submit.textContent = busy ? 'Оформляем…' : 'Оплатить ' + cost;
    spots.textContent = state.accepting ? `Места: ${state.remaining} из ${state.capacity}` : 'Приём на паузе';
    orders.replaceChildren(...state.orders.map(order => reviewCard(order, 'Разбор · ' + currency(order.price))));
    if (!state.orders.length) orders.append(element('p', 'Здесь появятся твои заявки и ответы тренера.'));
  }

  async function load() {
    const owner = user()?.id;
    if (!owner || busy) return;
    const revision = ++loadRevision;
    const { data, error } = await supabase.rpc('skylon_match_reviews');
    if (owner !== user()?.id || revision !== loadRevision) return;
    if (error || !data) {
      state = null;
      spots.textContent = 'Сервис недоступен';
      status.textContent = message(error);
      render();
      return;
    }
    state = data;
    const active = data.orders.some(order => ['queued', 'reviewing'].includes(order.state));
    status.textContent = active ? 'Статус заявки и ответ тренера появятся в «Моих разборах».' :
      data.accepting && data.remaining && Number(data.balance) < data.price
        ? `Баланс ${currency(Number(data.balance))}. Для заказа нужно ${currency(data.price)}.` : '';
    render();
  }

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (submit.disabled || busy || !user()) return;
    const links = [];
    for (const field of fields) {
      const link = field.value.trim();
      if (!link) continue;
      if (!safeClip(link) || links.includes(link)) {
        field.setCustomValidity(!safeClip(link) ? 'Укажи ссылку из списка под формой.' : 'Добавь другой эпизод.');
        field.reportValidity();
        return;
      }
      links.push(link);
    }
    const focus = form.elements.focus.value.trim();
    const signature = JSON.stringify([links, focus]);
    if (draft !== signature) operation = crypto.randomUUID();
    draft = signature;
    const current = generation;
    loadRevision++;
    busy = true;
    status.textContent = '';
    render();
    let result;
    try {
      result = await supabase.rpc('skylon_order_match_review', {
        p_operation: operation, p_links: links, p_focus: focus
      });
    } catch (error) {
      result = { error };
    }
    if (generation !== current) return;
    busy = false;
    if (result.data?.id) {
      form.reset();
      operation = draft = null;
      await load();
      if (generation !== current) return;
      if (state) status.textContent = 'Заявка оплачена. Тренер увидит её в очереди.';
      void refreshBalance();
      return;
    }
    await load();
    if (generation === current) status.textContent = message(result.error);
  });

  for (const field of fields) field.addEventListener('input', () => field.setCustomValidity(''));
  topupButton.addEventListener('click', topup);
  root.querySelector('[data-review-refresh]').addEventListener('click', () => void load());
  window.addEventListener('focus', () => { if (root.classList.contains('active')) void load(); });

  return { load, clear() {
    generation++;
    loadRevision++;
    state = operation = draft = null;
    busy = false;
    form.reset();
    fields.forEach(field => field.setCustomValidity(''));
    status.textContent = '';
    spots.textContent = 'Проверяем места…';
    orders.replaceChildren();
    render();
  } };
}

export function setupMatchReviewAdmin(root, supabase) {
  const status = root.querySelector('[data-review-status]');
  const spots = root.querySelector('[data-review-spots]');
  const list = root.querySelector('[data-review-orders]');
  const refresh = root.querySelector('[data-review-refresh]');
  const sales = root.querySelector('[data-review-sales]');
  let enabled = false, busy = false;

  async function run(p_action, params = {}) {
    if (busy) return;
    busy = true;
    refresh.disabled = sales.disabled = true;
    list.querySelectorAll('button').forEach(button => { button.disabled = true; });
    status.textContent = 'Загрузка…';
    try {
      const { data, error } = await supabase.rpc('skylon_admin_match_reviews', { p_action, ...params });
      if (error || !data) throw error || new Error();
      enabled = data.enabled;
      spots.textContent = `Свободно мест: ${data.remaining} из ${data.capacity}` +
        (enabled && !data.accepting ? ' · Техобслуживание' : '');
      sales.textContent = enabled ? 'Приостановить приём заявок' : 'Открыть приём заявок';
      sales.hidden = false;
      list.replaceChildren(...data.orders.map(order => {
        const title = [order.nickname, order.username && '@' + order.username].filter(Boolean).join(' ');
        const card = reviewCard(order, title || 'Игрок');
        if (!order.is_active) return card;
        const form = element('form', null, 'match-admin-actions');
        const label = element('label', 'Ответ тренера или причина возврата');
        const notes = element('textarea');
        notes.rows = 4;
        notes.maxLength = 4000;
        notes.placeholder = 'Таймкоды, замечания и упражнение';
        label.append(notes);
        form.append(label);

        const buttons = element('div', null, 'match-admin-buttons');
        const complete = element('button', 'Отправить разбор', 'match-primary');
        complete.type = 'submit';
        form.addEventListener('submit', event => {
          event.preventDefault();
          if (!notes.value.trim()) { notes.focus(); status.textContent = 'Добавь текст разбора.'; return; }
          void run('complete', { p_order: order.id, p_feedback: notes.value });
        });
        if (order.state === 'queued') {
          const start = element('button', 'Взять в работу', 'match-secondary');
          start.type = 'button';
          start.onclick = () => void run('start', { p_order: order.id });
          buttons.append(start);
        }
        const refund = element('button', 'Вернуть SC', 'match-secondary');
        refund.type = 'button';
        refund.onclick = () => {
          if (confirm('Вернуть игроку ' + currency(order.price) + '?')) {
            void run('refund', { p_order: order.id, p_feedback: notes.value });
          }
        };
        buttons.append(complete, refund);
        form.append(buttons);
        card.append(form);
        return card;
      }));
      if (!data.orders.length) list.append(element('p', 'Заявок пока нет.'));
      status.textContent = p_action === 'list' ? '' : 'Сохранено.';
    } catch (error) {
      status.textContent = message(error);
    } finally {
      busy = false;
      refresh.disabled = sales.disabled = false;
      list.querySelectorAll('button').forEach(button => { button.disabled = false; });
    }
  }

  refresh.onclick = () => void run('list');
  sales.onclick = () => void run('sales', { p_enabled: !enabled });
  return { load: () => run('list') };
}
