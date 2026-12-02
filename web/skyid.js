const options = {
  login: { title: 'Вход по SkyID', password: 'current-password', minimum: 6 },
  register: { title: 'Создать аккаунт по SkyID', password: 'new-password', minimum: 8 },
  link: { title: 'Привязать Telegram к SkyID' }
};
const messages = {
  invalid: 'Проверь SkyID, пароль и код.',
  unlinked: 'Для существующего аккаунта войди по почте и привяжи Telegram в Privacy Center. Если аккаунта ещё нет, выбери «Регистрация».',
  taken: 'Этот SkyID уже занят. Выбери другой или войди в существующий аккаунт.',
  expired: 'Этот код уже использован или истёк. Запроси новый.',
  locked: 'Слишком много неверных кодов. Запроси новый.',
  limited: 'Слишком много запросов. Попробуй через несколько минут.',
  waiting: 'Открой бота по ссылке и нажми «Запустить».',
  code: 'Код неверный. Проверь сообщение от бота.',
  credentials: 'Пароль неверный. Проверь его и запроси новый код.',
  auth: 'Сначала войди в свой аккаунт.',
  registration: 'Не удалось завершить регистрацию. Если аккаунт уже создался, попробуй войти по SkyID.'
};
const botLink = /^https:\/\/t\.me\/[a-z][a-z0-9_]{1,28}bot\?start=sid_[0-9a-f-]{36}$/i;

export function setupSkyId({ dialog, signIn, link, client, accessToken, onEnter, onLinked }) {
  const form = dialog.querySelector('form');
  const title = dialog.querySelector('h2');
  const modes = dialog.querySelector('[data-skyid-modes]');
  const credentials = form.querySelector('[data-skyid-credentials]');
  const verify = form.querySelector('[data-skyid-verify]');
  const telegram = verify.querySelector('a');
  const status = form.querySelector('[role=status]');
  const submit = form.querySelector('[type=submit]');
  const back = form.querySelector('[data-skyid-back]');
  const { skyid, password, code } = form.elements;
  let mode = 'login';
  let challenge;
  let busy = false;

  function update() {
    const linking = mode === 'link';
    const confirming = Boolean(challenge);
    title.textContent = options[mode].title;
    modes.hidden = linking || confirming;
    for (const button of modes.querySelectorAll('button')) button.setAttribute('aria-pressed', String(button.dataset.mode === mode));
    credentials.hidden = linking || confirming;
    credentials.disabled = credentials.hidden || busy;
    if (!linking) {
      password.autocomplete = options[mode].password;
      password.minLength = options[mode].minimum;
    }
    verify.hidden = !confirming;
    verify.disabled = verify.hidden || busy;
    submit.disabled = back.disabled = busy;
    submit.textContent = busy ? 'Проверяем…' : confirming ? 'Подтвердить код' : 'Получить код в Telegram';
    back.textContent = confirming ? 'Начать заново' : 'Закрыть';
  }

  function reset() {
    challenge = null;
    form.reset();
    telegram.removeAttribute('href');
    status.textContent = '';
    update();
  }

  function open(next) {
    if (busy || dialog.open) return;
    mode = next;
    reset();
    dialog.showModal();
    (mode === 'link' ? submit : skyid).focus();
  }

  async function send(body) {
    const headers = { 'content-type': 'application/json' };
    if (mode === 'link') {
      const token = await accessToken();
      if (!token) throw new Error('auth');
      headers.authorization = `Bearer ${token}`;
    }
    const response = await fetch('/api/skyid', {
      method: 'POST', headers, body: JSON.stringify({ mode, ...body })
    });
    const result = await response.json();
    if (!response.ok) throw new Error(result.error);
    return result;
  }

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (busy) return;
    const body = challenge
      ? { action: 'finish', ticket: challenge.ticket, proof: challenge.proof, code: code.value, ...(mode !== 'link' && { password: password.value }) }
      : { action: 'start', skyid: skyid.value.trim() };
    busy = true;
    status.textContent = '';
    update();
    let nextFocus;
    try {
      const data = await send(body);
      if (data.linked && mode === 'link') {
        dialog.close();
        onLinked();
        return;
      }
      if (challenge) {
        const session = await client.auth.setSession({ access_token: data.access_token, refresh_token: data.refresh_token });
        if (session.error || !session.data?.user) throw new Error('expired');
        dialog.close();
        void onEnter(session.data.user, data.skyid);
        return;
      }
      if (typeof data.ticket !== 'string' || typeof data.proof !== 'string' || !botLink.test(data.url || '')) throw new Error('unavailable');
      challenge = data;
      telegram.href = data.url;
      nextFocus = telegram;
    } catch (error) {
      if (['expired','locked','credentials','registration','taken'].includes(error.message) && challenge) reset();
      if (error.message === 'code') { code.value = ''; nextFocus = code; }
      status.textContent = messages[error.message] || 'SkyID временно недоступен. Попробуй ещё раз.';
    } finally {
      busy = false;
      update();
      nextFocus?.focus();
    }
  });

  modes.onclick = event => {
    const button = event.target.closest('button[data-mode]');
    if (!button || busy || mode === button.dataset.mode) return;
    mode = button.dataset.mode;
    reset();
    skyid.focus();
  };
  back.onclick = () => {
    if (!challenge) return dialog.close();
    reset();
    (mode === 'link' ? submit : skyid).focus();
  };
  dialog.addEventListener('cancel', event => { if (busy) event.preventDefault(); });
  dialog.addEventListener('close', reset);
  signIn.onclick = () => open('login');
  link.onclick = () => open('link');
}
