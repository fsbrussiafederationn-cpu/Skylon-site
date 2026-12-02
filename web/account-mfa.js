function element(tag, text, attributes = {}) {
  const node = document.createElement(tag);
  if (text) node.textContent = text;
  for (const [name, value] of Object.entries(attributes)) node.setAttribute(name, value);
  return node;
}

const button = (text, type = 'button') => element('button', text, { type, class: 'btn bo' });

function dialog(title) {
  const box = element('dialog', '', { class: 'account-mfa-dialog', 'aria-label': title });
  document.body.append(box);
  function close() {
    if (box.open) box.close();
    box.remove();
  }
  return { box, close };
}

async function factors(mfa) {
  const { data, error } = await mfa.listFactors();
  if (error) throw error;
  return data.totp.filter(factor => factor.status === 'verified');
}

function verify(mfa, available, { title, intro, setup, onCancel }) {
  const { box, close } = dialog(title);
  const form = element('form');
  form.append(element('h2', title), element('p', intro));
  if (setup) {
    form.append(element('img', '', { src: setup.qr_code, alt: 'QR-код для приложения-аутентификатора', width: '208', height: '208' }));
    const manual = element('details');
    manual.append(element('summary', 'Ввести ключ вручную'), element('code', setup.secret));
    form.append(manual);
  }
  const picker = element('select', '', { 'aria-label': 'Приложение-аутентификатор' });
  for (const factor of available) picker.append(element('option', factor.friendly_name || 'Аутентификатор', { value: factor.id }));
  if (available.length > 1) form.append(picker);
  const code = element('input', '', {
    'aria-label': 'Шестизначный код', placeholder: '000000', autocomplete: 'one-time-code',
    inputmode: 'numeric', maxlength: '6', pattern: '[0-9]{6}', required: ''
  });
  const status = element('p', '', { role: 'status' });
  const submit = button('Подтвердить', 'submit');
  const cancel = button(setup ? 'Отмена' : 'Вернуться ко входу');
  const actions = element('div', '', { class: 'account-mfa-actions' });
  actions.append(submit, cancel);
  form.append(code, actions, status);
  box.append(form);
  return new Promise(resolve => {
    let busy = false;
    async function cancelPrompt() {
      if (busy) return;
      busy = cancel.disabled = submit.disabled = true;
      try {
        await onCancel();
        close();
        resolve(false);
      } catch {
        status.textContent = 'Не удалось завершить. Попробуйте ещё раз.';
        busy = cancel.disabled = submit.disabled = false;
      }
    }
    box.addEventListener('cancel', event => { event.preventDefault(); void cancelPrompt(); });
    cancel.onclick = cancelPrompt;
    form.onsubmit = async event => {
      event.preventDefault();
      if (busy) return;
      busy = cancel.disabled = submit.disabled = true;
      status.textContent = '';
      try {
        const { error } = await mfa.challengeAndVerify({ factorId: picker.value, code: code.value });
        if (error) {
          status.textContent = ['mfa_verification_failed', 'mfa_challenge_expired', 'validation_failed'].includes(error.code)
            ? 'Код неверный или устарел. Введите текущий код.' : 'Проверка кода не удалась. Попробуйте ещё раз.';
          code.value = '';
          code.focus();
          return;
        }
        close();
        resolve(true);
      } catch {
        status.textContent = 'Нет связи с сервером. Попробуйте ещё раз.';
      } finally { busy = cancel.disabled = submit.disabled = false; }
    };
    box.showModal();
    code.focus();
  });
}

function retryPrompt() {
  const { box, close } = dialog('Проверка безопасности');
  const retry = button('Повторить');
  box.append(element('h2', 'Проверка безопасности'), element('p', 'Не удалось проверить настройки входа.'), retry);
  return new Promise(resolve => {
    retry.onclick = () => { close(); resolve(); };
    box.addEventListener('cancel', event => event.preventDefault());
    box.showModal();
  });
}

export function setupMfaGate(client) {
  let pending;
  async function check() {
    for (;;) {
      try {
        const { data, error } = await client.auth.mfa.getAuthenticatorAssuranceLevel();
        if (error) throw error;
        if (data.currentLevel === 'aal2' || data.nextLevel !== 'aal2') return true;
        const available = await factors(client.auth.mfa);
        if (!available.length) throw new Error('No TOTP factor available');
        return await verify(client.auth.mfa, available, {
          title: 'Двухфакторная аутентификация', intro: 'Введите шестизначный код из приложения-аутентификатора.',
          onCancel: async () => {
            const { error: signOutError } = await client.auth.signOut({ scope: 'local' });
            if (signOutError) throw signOutError;
          }
        });
      } catch { await retryPrompt(); }
    }
  }
  return () => pending ||= check().finally(() => { pending = null; });
}

export function setupMfaSettings(root, client) {
  const info = element('p', '', { role: 'status' });
  const controls = element('div', '', { class: 'account-mfa-actions' });
  root.append(info, controls);
  let busy = false;
  async function load() {
    controls.replaceChildren();
    info.textContent = 'Проверяем настройки…';
    try {
      const available = await factors(client.auth.mfa);
      info.textContent = available.length ? 'Двухфакторная аутентификация включена.' : 'Защитите аккаунт кодом из приложения-аутентификатора.';
      if (available.length) {
        for (const factor of available) {
          const remove = button(available.length > 1 ? `Отключить ${factor.friendly_name || 'аутентификатор'}` : 'Отключить 2FA');
          remove.onclick = () => {
            if (!confirm('Отключить этот аутентификатор для аккаунта?')) return;
            void run(remove, () => client.auth.mfa.unenroll({ factorId: factor.id }));
          };
          controls.append(remove);
        }
      } else {
        const enroll = button('Подключить 2FA');
        enroll.onclick = () => void run(enroll, async () => {
          const { data, error } = await client.auth.mfa.enroll({ factorType: 'totp', issuer: 'SKYLON' });
          if (error) return { error };
          await verify(client.auth.mfa, [data], {
            title: 'Подключить 2FA', intro: 'Отсканируйте QR-код в приложении и введите полученный код.', setup: data.totp,
            onCancel: async () => {
              const result = await client.auth.mfa.unenroll({ factorId: data.id });
              if (result.error) throw result.error;
            }
          });
          return {};
        });
        controls.append(enroll);
      }
    } catch {
      info.textContent = 'Не удалось проверить настройки 2FA.';
      const retry = button('Повторить');
      retry.onclick = load;
      controls.append(retry);
    }
  }
  async function run(control, operation) {
    if (busy) return;
    busy = control.disabled = true;
    try {
      const { error } = await operation();
      if (error) throw error;
      await load();
    } catch { info.textContent = 'Не удалось изменить настройку. Попробуйте ещё раз.'; }
    finally { busy = control.disabled = false; }
  }
  return { load };
}
