const labels = {
  offer: ['Публичная оферта', 'Принимаю условия публичной оферты'],
  privacy: ['Политика конфиденциальности', 'Ознакомлен с политикой конфиденциальности'],
  consent: ['Согласие на обработку персональных данных', 'Даю согласие на обработку персональных данных (необязательно)']
};
const draftKey = 'skylon-legal-draft';
const node = (tag, text, props = {}) => Object.assign(document.createElement(tag), { textContent: text, ...props });

async function call(client, name, params) {
  const {data,error} = await client.rpc(name, params);
  if (error) throw error;
  return data;
}

const contacts = () => {
  const element = node('p','Оператор: Skymedia. Ответственное лицо: Гордеева Ангелина Александровна. ');
  element.append(node('a','@Angelinaskylona',{href:'https://t.me/Angelinaskylona',target:'_blank',rel:'noopener noreferrer'}));
  return element;
};

export function legalCenter(client, { signOut }) {
  const dialog = node('dialog','',{className:'legal-center'});
  dialog.setAttribute('aria-label','LEGAL CENTER');
  dialog.addEventListener('cancel', event => event.preventDefault());
  document.body.append(dialog);
  let activeUser = null;
  let pending = null;
  let mode = '';
  let generation = 0;

  function resetAccess() {
    window.skylonLegalApproved = false;
    document.getElementById('app-screen')?.classList.remove('active');
  }

  function shell(title) {
    dialog.replaceChildren();
    const content = node('main','',{className:'legal-card'});
    content.append(node('div','SKYLON',{className:'legal-brand'}),node('h1','LEGAL CENTER'),node('h2',title));
    dialog.append(content);
    if (!dialog.open) dialog.showModal();
    return content;
  }

  function action(title,fn) {
    const button = node('button',title,{type:'button'});
    button.addEventListener('click',fn);
    return button;
  }

  async function requireSignIn() {
    ++generation;
    mode = 'exit';
    resetAccess();
    const content = shell('Требуется новый вход');
    const status = node('p','Согласие отозвано. Завершаем сеанс.',{className:'legal-status'});
    status.setAttribute('role','status');
    const retry = action('Повторить выход',finish);
    async function finish() {
      retry.disabled = true;
      try { await signOut('Согласие отозвано. Войдите заново и подтвердите согласие.'); }
      catch {
        status.textContent = 'Согласие отозвано. Не удалось завершить сеанс. Повторите выход.';
        retry.disabled = false;
      }
    }
    const actions = node('div','',{className:'legal-actions'});
    actions.append(retry);
    content.append(status,actions);
    await finish();
  }

  async function offlineTexts() {
    return Promise.all(Object.keys(labels).map(async kind => {
      const response = await fetch('/legal/documents/'+kind+'.txt');
      if (!response.ok) throw Error('Документ недоступен');
      const body=await response.text();
      const version=body.match(/Редакция\s+([^|\r\n]+)/)?.[1].trim() || 'версия не указана';
      return {kind,version,body,accepted:false};
    }));
  }

  async function show(view, ready = null) {
    const ticket = ++generation;
    mode = view;
    const gated = view !== 'profile';
    const content = shell(gated ? 'Документы перед входом' : 'Правовая информация');
    const status = node('p','Загрузка документов…',{className:'legal-status'});
    status.setAttribute('role','status');
    content.append(status);
    if (view === 'guest') content.append(action('Восстановить пароль', () => {
      ++generation;
      dialog.close();
      (document.getElementById('request-password-reset') || document.getElementById('recover-btn'))?.focus();
    }));
    else if (view === 'profile') content.append(action('Закрыть', () => { ++generation; dialog.close(); }));

    let documents, state, server = true;
    try {
      state = await call(client,'legal_status');
      ({documents} = state);
      if (!documents.length) throw Error('Документы не опубликованы');
    } catch {
      server = false;
      try { documents = await offlineTexts(); } catch { documents = []; }
    }
    if (ticket !== generation) return;
    if (server && view!=='guest' && state.sign_in_required) {
      await requireSignIn();
      return;
    }
    const consentRequired = server && view==='account' && state.consent_required;
    const prompt = consentRequired
      ? 'После отзыва для входа в аккаунт подтвердите согласие на обработку персональных данных.'
      : 'Подтвердите оферту и ознакомление с политикой. Согласие можно не давать или отозвать.';
    status.textContent = server ? prompt : 'Сервер подтверждений недоступен. Тексты доступны для чтения.';

    const controls = [];
    for (const doc of documents) {
      if (!Object.hasOwn(labels,doc.kind)) continue;
      const [title,label] = labels[doc.kind];
      const article = node('article','',{className:'legal-document'});
      const details = node('details','');
      const summary = node('summary',title+' · версия '+doc.version);
      const text = node('pre',doc.body);
      text.tabIndex = 0;
      text.setAttribute('aria-label',title);
      details.append(summary,text);
      article.append(details);
      if (server && !doc.accepted) {
        const checkbox = node('input','',{type:'checkbox'});
        const check = node('label','');
        check.append(checkbox,document.createTextNode(doc.kind==='consent' && consentRequired
          ? 'Даю согласие на обработку персональных данных' : label));
        article.append(check);
        controls.push({doc,checkbox});
      } else if (doc.accepted) article.append(node('p','Подтверждение сохранено'));
      content.append(article);
    }

    const actions = node('div','',{className:'legal-actions'});
    if (server) {
      const submit = action(view === 'profile' ? 'Сохранить выбор' : 'Продолжить',async () => {
        const selections = controls.filter(item=>item.checkbox.checked).map(({doc})=>({id:doc.id,checksum:doc.checksum}));
        if (consentRequired && controls.some(x=>x.doc.kind==='consent' && !x.checkbox.checked)) {
          status.textContent = 'Подтвердите согласие или выберите «Отказаться и выйти».';
          return;
        }
        if (gated && controls.some(x=>x.doc.kind!=='consent' && !x.checkbox.checked)) {
          status.textContent = 'Подтвердите оферту и ознакомление с политикой.';
          return;
        }
        if (view === 'guest') {
          sessionStorage.setItem(draftKey,JSON.stringify(selections));
          ++generation;
          dialog.close();
          document.getElementById('email')?.focus();
          return;
        }
        submit.disabled = true;
        try {
          await call(client,'legal_accept',{selections});
          const next = await call(client,'legal_status');
          if (next.sign_in_required) { await requireSignIn(); return; }
          if (gated && !next.allowed) throw Error('Подтверждение актуальных редакций требуется');
          if (gated) {
            window.skylonLegalApproved = true;
            ++generation;
            dialog.close();
            pending = null;
            await ready?.();
          } else await show('profile');
        } catch (error) {
          status.textContent = error.message;
          submit.disabled = false;
        }
      });
      actions.append(submit);
    } else actions.append(action('Повторить',()=>show(view,ready)));

    if (server && view !== 'guest') {
      const canRevoke=state.can_revoke_consent ?? documents.some(doc=>doc.kind==='consent' && doc.accepted);
      if (canRevoke) actions.append(action('Отозвать согласие',async event=>{
        const control = event.currentTarget;
        control.disabled = true;
        try {
          await call(client,'legal_revoke_consent');
          await requireSignIn();
        }
        catch (error) { status.textContent=error.message; control.disabled=false; }
      }));
      actions.append(action('Запросить удаление аккаунта',async event=>{
        if (!confirm('Отправить оператору запрос на удаление аккаунта?')) return;
        const control = event.currentTarget;
        control.disabled = true;
        try {
          await call(client,'legal_request_deletion');
          status.textContent = 'Запрос отправлен. Оператор рассмотрит его.';
        } catch (error) { status.textContent=error.message; control.disabled=false; }
      }));
    }
    if (gated) actions.append(action('Отказаться и выйти', async event=>{
      const control=event.currentTarget;
      control.disabled=true;
      sessionStorage.removeItem(draftKey);
      try {
        if (activeUser) {
          await signOut('Подтверждение отклонено. Вы вышли из аккаунта.');
          return;
        }
        activeUser=null;
        pending=null;
        resetAccess();
        document.getElementById('auth-screen')?.classList.remove('hidden');
        await show('guest');
        dialog.querySelector('[role=status]').textContent='Подтверждение отклонено. Доступ к сервису закрыт.';
      } catch (error) { status.textContent=error.message; control.disabled=false; }
    }));
    content.append(actions,contacts());
  }

  async function authorize(user,ready) {
    activeUser=user.id;
    pending=ready;
    resetAccess();
    const draft=sessionStorage.getItem(draftKey);
    sessionStorage.removeItem(draftKey);
    try {
      let state=await call(client,'legal_status');
      if (activeUser!==user.id) return;
      if (state.sign_in_required) {
        await requireSignIn();
        return;
      }
      if (draft && !state.consent_required) {
        try { await call(client,'legal_accept',{selections:JSON.parse(draft)}); }
        catch { /* Expired drafts must be reconfirmed against the latest versions. */ }
        state=await call(client,'legal_status');
      }
      if (state.allowed && activeUser===user.id) {
        window.skylonLegalApproved=true;
        ++generation;
        if (dialog.open) dialog.close();
        pending=null;
        await ready();
        return;
      }
    } catch { /* Show the fail-closed document screen on connectivity errors. */ }
    if (activeUser===user.id) await show('account',ready);
  }

  async function recheck() {
    if (!activeUser || !window.skylonLegalApproved || document.hidden) return;
    let state;
    try {
      state = await call(client,'legal_status');
    } catch { return; } // The API still enforces the current version during transient network failures.
    if (!activeUser || state.allowed) return;
    if (state.sign_in_required) {
      await requireSignIn();
      return;
    }
    resetAccess();
    await show('account',pending || (()=>location.reload()));
  }
  document.addEventListener('visibilitychange',recheck);
  setInterval(recheck,60000);

  return {
    authorize,
    guest:()=>show('guest'),
    profile:()=>show('profile'),
    hasAccount:()=>Boolean(activeUser),
    recovery:()=>{ ++generation; if (dialog.open && mode==='guest') dialog.close(); },
    signedOut:()=>{
      ++generation;
      activeUser=null;
      pending=null;
      mode='';
      try { sessionStorage.removeItem(draftKey); } catch {}
      resetAccess();
      if (dialog.open) dialog.close();
    }
  };
}

export function legalAdmin(client, root) {
  const history = root.querySelector('[data-legal-history]');
  const summary = root.querySelector('[data-legal-admin-status]');
  const form = root.querySelector('form');
  async function refresh() {
    try {
      const record = await call(client,'legal_admin_history');
      history.replaceChildren();
      for (const doc of record.documents) {
        const detail = node('details','');
        detail.append(node('summary',labels[doc.kind][0]+' · '+doc.version+' · '+new Date(doc.effective_at).toLocaleString('ru-RU')));
        detail.append(node('p','Подтверждений: '+doc.accepted_count+' · отзывов: '+doc.revoked_count));
        detail.append(node('p','SHA-256: '+doc.checksum),node('pre',doc.body));
        history.append(detail);
      }
      const requests = node('section','');
      requests.append(node('h3','Запросы на удаление аккаунта'));
      if (!record.deletion_requests.length) requests.append(node('p','Открытых запросов нет'));
      for (const request of record.deletion_requests) {
        const line = node('p',request.user_id+' · '+new Date(request.requested_at).toLocaleString('ru-RU')+' ');
        const button = node('button','Отметить обработанным',{type:'button'});
        button.addEventListener('click',async()=>{
          if (!confirm('Отметить запрос обработанным? Эта операция не удаляет аккаунт.')) return;
          button.disabled = true;
          try { await call(client,'legal_admin_resolve_deletion',{request_id:request.id}); await refresh(); }
          catch (error) { summary.textContent=error.message; button.disabled=false; }
        });
        line.append(button);
        requests.append(line);
      }
      history.append(requests);
      form.hidden = false;
      summary.textContent = 'Редакций: '+record.documents.length;
    } catch (error) {
      summary.textContent = error.message;
      form.hidden = true;
    }
  }
  root.addEventListener('toggle',()=>{ if (root.open) refresh(); });
  const upload = form.elements.document_file;
  upload.addEventListener('change',async()=>{
    if (upload.files[0]) form.elements.body.value = await upload.files[0].text();
  });
  form.addEventListener('submit',async event=>{
    event.preventDefault();
    if (!confirm('Опубликовать эту редакцию с указанной датой вступления в силу?')) return;
    const submit = form.querySelector('button[type=submit]');
    submit.disabled = true;
    try {
      const {kind,version,body,effective,again} = form.elements;
      await call(client,'legal_admin_publish',{
        document_kind:kind.value,revision:version.value.trim(),document_body:body.value,
        starts_at:new Date(effective.value).toISOString(),require_again:again.checked
      });
      form.reset();
      await refresh();
      summary.textContent='Редакция опубликована.';
    } catch (error) { summary.textContent=error.message; }
    finally { submit.disabled=false; }
  });
}
