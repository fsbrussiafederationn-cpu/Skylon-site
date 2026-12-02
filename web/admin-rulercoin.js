const number = new Intl.NumberFormat('ru-RU');
const uuid = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;
const messages = {
  ruler_credit_forbidden: 'Права администратора не подтверждены.',
  mfa_required: 'Для начисления подтвердите вход кодом 2FA.',
  ruler_credit_invalid: 'Проверьте сумму и причину начисления.',
  ruler_credit_order: 'Номер заказа, игрок или сумма RC не совпадают.',
  ruler_credit_handled: 'Этот заказ уже обработан.',
  ruler_credit_profile: 'Аккаунт игрока не найден.',
  ruler_credit_conflict: 'Операция уже использована для другого начисления.'
};

export function setupRulerCredit(dialog, client) {
  const form = dialog.querySelector('form');
  const target = dialog.querySelector('[data-ruler-target]');
  const status = dialog.querySelector('[role=status]');
  const submit = dialog.querySelector('[type=submit]');
  const close = dialog.querySelector('[data-close-ruler-credit]');
  const fields = form.querySelector('fieldset');
  const { amount, reason, order } = form.elements;
  const pending = new Map();
  let player, key, busy = false, completed = false;

  function updateControls() {
    const retry = pending.has(key);
    fields.disabled = busy || retry || completed;
    submit.disabled = busy || completed;
    close.disabled = busy;
    submit.textContent = busy ? 'Проверяем…' : completed ? 'Начислено' : retry ? 'Проверить начисление' : 'Начислить RC';
  }
  function open(actor, user) {
    if (busy || dialog.open || !actor) return;
    player = user;
    key = `${actor}:${user.id}`;
    completed = false;
    form.reset();
    const queued = pending.get(key);
    if (queued) {
      amount.value = queued.p_amount;
      reason.value = queued.p_reason;
      order.value = queued.p_order || '';
    }
    target.textContent = `${user.nickname || 'Без ника'} · ID ${user.custom_id || user.display_id || '—'}`;
    status.textContent = queued ? 'Проверьте результат предыдущей операции.' : '';
    updateControls();
    dialog.showModal();
    (queued ? submit : amount).focus();
  }

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (busy || completed || !player) return;
    let credit = pending.get(key);
    if (!credit) {
      const quantity = amount.valueAsNumber;
      const note = reason.value.trim();
      const orderId = order.value.trim();
      if (!Number.isInteger(quantity) || quantity<1 || quantity>2147483647 || note.length<3 || note.length>300
        || (orderId && !uuid.test(orderId))) {
        status.textContent = 'Укажите целую сумму, причину и действительный номер заказа, если он есть.';
        return;
      }
      if (!confirm(`Начислить ${number.format(quantity)} RC игроку «${player.nickname || player.display_id || player.id}»?`)) return;
      credit = { p_user: player.id, p_amount: quantity, p_reason: note, p_operation: crypto.randomUUID(), p_order: orderId || null };
      pending.set(key, credit);
    }
    busy = true;
    status.textContent = '';
    updateControls();
    try {
      const { data, error } = await client.rpc('skylon_admin_credit_rulercoin', credit);
      if (error && (Object.hasOwn(messages, error.message) || ['PGRST202','42501'].includes(error.code))) {
        pending.delete(key);
        status.textContent = messages[error.message] || (error.code==='PGRST202'
          ? 'Начисление RC станет доступно после обновления Supabase.' : messages.ruler_credit_forbidden);
      } else {
        if (error || data?.amount !== credit.p_amount || !Number.isSafeInteger(data.balance)) throw error || new Error('Invalid credit response');
        pending.delete(key);
        completed = true;
        status.textContent = `Начислено ${number.format(data.amount)} RC. Баланс после начисления — ${number.format(data.balance)} RC.`;
      }
    } catch {
      status.textContent = 'Ответ сервера не получен. Нажмите «Проверить начисление», чтобы повторить тот же запрос.';
    } finally {
      busy = false;
      updateControls();
    }
  });
  close.onclick = () => { if (!busy) dialog.close(); };
  dialog.addEventListener('cancel', event => { if (busy) event.preventDefault(); });
  return { open };
}
