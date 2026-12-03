import {
  sections, categories, roleOptions, taskStates, esc, safeLink, stamp, icon, avatar, roleBadge,
  options, renderMessage, renderCard, renderDetail, recordForm, statusChip, attachmentInput, emojis
} from './developer-views.js';

const errors = {
  dev_forbidden:'Доступ к рабочей среде отозван.',
  dev_entry_access:'Запись недоступна или её может изменить только автор.',
  dev_rate:'Слишком много запросов. Повторите через минуту.',
  dev_file:'Проверьте тип файла. Размер одного вложения — до 2 МБ.',
  dev_file_limit:'Можно добавить до четырёх файлов за отправку и до восьми к записи.',
  dev_body:'Заполните название и описание или добавьте текст сообщения.',
  dev_parent:'Сообщение, на которое вы отвечаете, недоступно.',
  dev_version:'Укажите версию без пробелов.',
  dev_commit:'Укажите ссылку на коммит или pull request на GitHub.',
  dev_category:'Выберите категорию и укажите раздел сайта.',
  dev_change_required:'Выберите опубликованную запись Changelog для исправленной ошибки.',
  dev_linked:'Запись связана с отчётом об ошибке.',
  dev_assignee:'Выбранный участник не имеет доступа к рабочей среде.',
  dev_checklist:'Чек-лист вмещает до 25 пунктов, до 160 символов в каждом.',
  admin_owner_required:'Назначать администраторов может только владелец.',
  admin_username:'Введите @username из профиля SKYLON.',
  admin_not_found:'Аккаунт с таким @username не найден.',
  admin_ambiguous:'Найдено несколько совпадений. Проверьте @username.',
  admin_blocked:'Этот аккаунт заблокирован.',
  admin_unconfirmed:'Аккаунту нужно подтвердить почту.',
  admin_target_changed:'Данные аккаунта изменились. Найдите его заново.',
  dev_invalid:'Проверьте заполненные поля.'
};
const noticeNames = {
  post:'Новое сообщение', task:'Новая задача', task_status:'Изменён статус задачи', published:'Опубликовано обновление',
  build_passed:'Сборка прошла успешно', build_failed:'Ошибка сборки', critical:'Критическая ошибка'
};
const auditLabels = {
  ...noticeNames, edit:'Изменение', delete:'Удаление', react:'Реакция', pin:'Закрепление', role:'Изменение должности',
  check:'Отметка в чек-листе', integration_read:'Запрос к GitHub или Vercel', file_staged:'Загрузка файла', file_read:'Чтение файла',
  admin_granted:'Выданы права администратора'
};
const manual = 'Ручной режим';
const maxFile = 2 * 1024 * 1024;
const focusPriorities = {Critical:0, High:1, Medium:2, Low:3};
const workActions = [
  ['tasks','check','Создать задачу','Новая задача'],
  ['bugs','bug','Сообщить об ошибке','Новая ошибка'],
  ['ideas','bulb','Добавить идею','Новая идея']
];

const idOf = value => /^[1-9]\d{0,14}$/.test(String(value ?? '')) ? Number(value) : null;
const knownSection = value => Object.hasOwn(sections,value) ? value : 'general';
const fileLabel = input => input.files?.length ? Array.from(input.files,file=>file.name).join(', ') : '';
const errorText = error => errors[error?.message] || 'Не удалось выполнить запрос. Попробуйте ещё раз.';

function sendForm(kind) {
  return `<form class="dw-composer" data-dw-form="${kind}">
    <div class="dw-composer-context" hidden></div>
    <div class="dw-compose-controls">
      <label class="dw-icon-button dw-upload" title="Прикрепить файл">${icon('clip')}${attachmentInput}<span class="dw-sr-only">Прикрепить файл</span></label>
      <textarea name="body" aria-label="${kind==='chat'?'Сообщение':'Комментарий'}" placeholder="${kind==='chat'?'Написать сообщение…':'Написать комментарий…'}" rows="1" maxlength="12000"></textarea>
      <details class="dw-emoji dw-compose-emoji"><summary aria-label="Добавить эмодзи">☺</summary><div>${emojis.map(e=>`<button type="button" data-dw="emoji-input" data-emoji="${e}" aria-label="Добавить ${e}">${e}</button>`).join('')}</div></details>
      <button type="submit" class="dw-primary dw-send" aria-label="${kind==='chat'?'Отправить сообщение':'Отправить комментарий'}">${icon('send')}</button>
    </div>
    <p class="dw-form-status" role="status"></p><small class="dw-upload-list"></small>
  </form>`;
}

export function setupDeveloperWorkspace({root,nav,homeEntry,toasts,client,navigate,accessToken,copyText,onAccessChange}) {
  root.innerHTML=`
    <header class="dw-header">
      <div class="dw-heading">
        <span class="dw-logo">${icon('code')}</span><div><h1>Developer Environment</h1><p>Рабочая среда SKYLON</p></div>
      </div>
      <div class="dw-header-account">
        <span class="dw-private">${icon('lock')} Только для администраторов</span>
        <div class="dw-viewer" role="group" aria-label="Ваш профиль" hidden></div>
      </div>
      <div class="dw-mobile-actions"><button type="button" class="dw-icon-button" data-dw="panel" data-panel="nav" aria-controls="dw-nav" aria-expanded="false">${icon('menu')} Разделы</button>
      <button type="button" class="dw-icon-button" data-dw="panel" data-panel="team" aria-controls="dw-team" aria-expanded="false">${icon('people')} Участники</button></div>
    </header>
    <div class="dw-layout">
      <aside class="dw-nav dw-panel" id="dw-nav" aria-label="Разделы Developer Environment">
        <nav>${Object.entries(sections).map(([id,[label,,,symbol]])=>`<button type="button" data-dw="section" data-section="${id}">
          <span class="dw-nav-icon">${icon(symbol)}</span><span>${label}</span><b hidden></b></button>`).join('')}</nav>
        <div class="dw-current"></div>
      </aside>
      <section class="dw-center dw-panel" aria-label="Активный раздел">
        <header class="dw-center-header"><div><h2></h2><p></p></div><div class="dw-tools">
          <button type="button" class="dw-icon-button dw-search-button" data-dw="search" aria-label="Фильтры и поиск" aria-expanded="false">${icon('search')}</button>
          <button type="button" class="dw-icon-button" data-dw="aux" hidden></button>
          <button type="button" class="dw-icon-button" data-dw="admins" hidden>${icon('shield')} Назначить администратора</button>
          <button type="button" class="dw-primary" data-dw="new" hidden>${icon('plus')} Создать</button>
        </div></header>
        <form class="dw-filter" data-dw-form="filter" hidden></form>
        <section class="dw-feed" aria-label="Содержимое раздела" tabindex="0"></section>
        <p class="dw-typing" role="status"></p><div class="dw-chat-compose">${sendForm('chat')}</div>
        <p class="dw-view-status" role="status"></p>
      </section>
      <aside class="dw-team" id="dw-team" aria-label="Участники и последние изменения">
        <section class="dw-panel"><h2>Участники <span class="dw-online"></span></h2><div class="dw-members"></div></section>
        <section class="dw-panel"><h2>Последние изменения <button class="dw-text-button" type="button" data-dw="section" data-section="changelog">Все ${icon('chevron')}</button></h2>
          <div class="dw-recent"></div></section>
      </aside>
    </div>
    <div class="dw-overview">
      <section class="dw-panel dw-focus-panel" aria-labelledby="dw-focus-title">
        <div class="dw-overview-heading">
          <h2 id="dw-focus-title">В фокусе</h2>
          <button type="button" class="dw-text-button" data-dw="open-tasks">Все задачи ${icon('chevron')}</button>
        </div>
        <div class="dw-focus-list"></div>
      </section>
      <section class="dw-panel dw-actions-panel" aria-labelledby="dw-actions-title">
        <div class="dw-overview-heading"><h2 id="dw-actions-title">Быстрые действия</h2></div>
        <div class="dw-action-list">${workActions.map(([target,symbol,label])=>`
          <button type="button" class="dw-overview-row" data-dw="quick-create" data-section="${target}">
            <span class="dw-action-icon">${icon(symbol)}</span><strong>${label}</strong>${icon('chevron')}
          </button>`).join('')}</div>
      </section>
    </div>
    <dialog class="dw-dialog" aria-labelledby="dw-dialog-title"><header><h2 id="dw-dialog-title"></h2>
      <button class="dw-icon-button" type="button" aria-label="Закрыть" data-dw="close">${icon('close')}</button></header>
      <p class="dw-dialog-status" role="status"></p><div class="dw-dialog-body"></div></dialog>`;
  const q=(selector)=>root.querySelector(selector);
  const feed=q('.dw-feed'), filter=q('.dw-filter'), chat=q('[data-dw-form="chat"]');
  const dialog=q('.dw-dialog'), dialogBody=q('.dw-dialog-body'), dialogStatus=q('.dw-dialog-status');
  const viewStatus=q('.dw-view-status'), navBadge=nav.querySelector('b');
  const viewerProfile=q('.dw-viewer');
  const focusList=q('.dw-focus-list');
  let session=0, permitted=false, open=false, channel, timer, scheduled, scheduledRefresh=false, syncing=false, syncAgain=false;
  let section='general', home=null, cursor=null, rows=[], pinned=[], filters={}, older=false, feedKey='', request=0;
  let reply=null, mode=null, detail=null, previewUrl, typingAt=0, integrationRequest=0, integrationResult=null;
  let panel='', detailRequest=0, submitBusy=false;
  let adminCandidate=null;
  let viewerMarkup='';
  let focusThrough=null, focusRequest=0, focusMarkup='';
  const pendingToasts=new Map();

  function status(message='') { viewStatus.textContent=message; }
  function showError(error,target=viewStatus) {
    if (error?.message!=='dev_stale') target.textContent=errorText(error);
  }
  function clearToasts() {
    for (const timeout of pendingToasts.values()) clearTimeout(timeout);
    pendingToasts.clear();
    toasts.replaceChildren();
  }
  function clearDialog() {
    detailRequest++;
    detail=mode=null;
    adminCandidate=null;
    dialogStatus.textContent='';
    if (dialog.open) dialog.close();
    dialogBody.replaceChildren();
    if (previewUrl) { URL.revokeObjectURL(previewUrl); previewUrl=null; }
  }
  function updateUrl(entry=null) {
    const url=new URL(location.href);
    if (open) url.searchParams.set('developer',section);
    else url.searchParams.delete('developer');
    if (open && entry) url.searchParams.set('entry',entry);
    else url.searchParams.delete('entry');
    if (url.href!==location.href) history.replaceState(history.state,'',url);
  }
  function clearComposer() {
    reply=null;
    chat.reset();
    chat.querySelector('.dw-composer-context').hidden=true;
    chat.querySelector('.dw-upload-list').textContent='';
    chat.querySelector('.dw-form-status').textContent='';
    chat.querySelector('.dw-emoji').open=false;
  }
  function leave() {
    if (!open) return;
    open=false;
    request++; integrationRequest++;
    root.removeAttribute('data-panel');
    panel='';
    for (const button of root.querySelectorAll('[data-dw="panel"]')) button.setAttribute('aria-expanded','false');
    clearDialog();
    clearComposer();
    rows=pinned=[]; filters={}; feedKey='';
    feed.replaceChildren();
    q('.dw-members').replaceChildren(); q('.dw-recent').replaceChildren(); q('.dw-current').replaceChildren();
    viewerProfile.replaceChildren();
    viewerProfile.hidden=true;
    viewerMarkup='';
    focusRequest++;
    focusThrough=null;
    focusList.replaceChildren();
    focusMarkup='';
    status();
    updateUrl();
  }
  function stop({redirect=false}={}) {
    const wasOpen=open;
    leave();
    session++; permitted=false; syncing=false; syncAgain=false; submitBusy=false; home=cursor=integrationResult=null;
    clearTimeout(scheduled); clearInterval(timer); scheduled=timer=null; scheduledRefresh=false;
    if (channel) { void client.removeChannel(channel); channel=null; }
    nav.classList.add('hidden');
    homeEntry.classList.add('hidden');
    onAccessChange(false);
    navBadge.hidden=true;
    clearToasts();
    if (redirect && wasOpen) navigate('home');
  }
  async function command(action,data={}) {
    const epoch=session;
    const {data:result,error}=await client.rpc('skylon_dev_command',{p_action:action,p_data:data});
    if (session!==epoch) throw new Error('dev_stale');
    if (error) {
      if (['42501','PGRST301','PGRST303'].includes(error.code)) stop({redirect:true});
      throw new Error(error.message);
    }
    if (result?.error) throw new Error(result.error);
    return result;
  }

  function showToast(notice) {
    if (open && section==='general' && notice.kind==='post' && !notice.mention) return;
    const message=notice.mention?'Вас упомянули':noticeNames[notice.kind];
    if (!message) return;
    const button=document.createElement('button');
    button.type='button';
    button.className=`dw-toast${['critical','build_failed'].includes(notice.kind)?' critical':''}`;
    button.innerHTML=`${icon('code')}<span><strong>${esc(message)}</strong>
      <small>${esc(notice.title || sections[notice.section]?.[0] || 'Developer Environment')}</small></span>`;
    const dispose=()=>{clearTimeout(pendingToasts.get(button));pendingToasts.delete(button);button.remove();};
    button.onclick=()=>{dispose(); navigate('developer'); selectSection(knownSection(notice.section),idOf(notice.entry_id));};
    toasts.append(button);
    pendingToasts.set(button,setTimeout(dispose,7000));
    if (pendingToasts.size>4) {
      const first=pendingToasts.keys().next().value;
      clearTimeout(pendingToasts.get(first));pendingToasts.delete(first);first.remove();
    }
  }

  function renderHome() {
    if (!home) return;
    const sum=Object.values(home.unread).reduce((a,b)=>a+Number(b),0);
    navBadge.hidden=!sum;
    navBadge.textContent=sum>99?'99+':sum;
    navBadge.setAttribute('aria-label',`Непрочитанных: ${sum}`);
    if (!open) return;
    const viewer=home.viewer;
    const profile=`${avatar(viewer)}<span class="dw-viewer-info">
      <strong>${esc(viewer.name || viewer.username || 'Участник')}</strong>
      <span class="dw-viewer-meta">${viewer.username && viewer.name && viewer.username.toLowerCase()!==viewer.name.toLowerCase()
        ?`<small class="dw-viewer-handle">@${esc(viewer.username)}</small>`:''}${roleBadge(viewer.role)}</span>
    </span>`;
    if (profile!==viewerMarkup) {
      viewerProfile.innerHTML=profile;
      viewerProfile.hidden=false;
      viewerMarkup=profile;
    }
    q('[data-dw="admins"]').hidden=section!=='security' || home.viewer.role!=='Owner';
    for (const button of q('.dw-nav').querySelectorAll('button[data-section]')) {
      const key=button.dataset.section;
      if (key===section) button.setAttribute('aria-current','page');
      else button.removeAttribute('aria-current');
      const badge=button.querySelector('b');
      const unread=home.unread[key]||0;
      const taskTotal=key==='tasks'?home.active_tasks:0;
      badge.hidden=!unread&&!taskTotal;
      badge.textContent=unread&&taskTotal?`${unread} / ${taskTotal}`:unread||taskTotal;
      badge.setAttribute('aria-label',`${unread} непрочитанных${key==='tasks'?`, ${taskTotal} активных задач`:''}`);
    }
    const memberContent=home.members.map(person=>`<div class="dw-member">${avatar(person,person.online)}
      <span><strong>${esc(person.name || person.username)}</strong>${roleBadge(person.role)}</span>
      ${home.viewer.role==='Owner' && person.role!=='Owner'?`<select aria-label="Должность: ${esc(person.name || person.username)}" data-dw="role" data-id="${esc(person.id)}">${options(roleOptions,person.role)}</select>`:''}</div>`).join('');
    const members=q('.dw-members');
    if (members.dataset.cache!==memberContent || !members.childElementCount) {
      members.innerHTML=memberContent;
      members.dataset.cache=memberContent;
    }
    q('.dw-online').textContent=`${home.members.filter(p=>p.online).length} онлайн`;
    const typists=home.members.filter(p=>p.typing && p.id!==home.viewer.id).map(p=>p.name || p.username);
    q('.dw-typing').textContent=section==='general' && typists.length?`${typists.join(', ')} ${typists.length>1?'печатают':'печатает'}…`:'';
    q('.dw-recent').innerHTML=home.recent.length?home.recent.map(entry=>renderCard(entry,true)).join(''):'<p class="dw-muted">Публикаций пока нет.</p>';
    const release=home.release;
    q('.dw-current').innerHTML=`${icon('branch')}<div><small>Текущая версия</small>
      ${release?`<button type="button" data-dw="detail" data-id="${release.id}">${esc(release.meta.version)}</button><span><i></i> Production</span>`:'<strong>Релиз не опубликован</strong>'}</div>`;
    void loadFocus(home.through,viewer.id);
  }
  async function loadFocus(through,viewer) {
    if (through===focusThrough) return;
    focusThrough=through;
    const token=++focusRequest;
    if (!focusMarkup) focusList.innerHTML='<p class="dw-muted">Загружаем задачи…</p>';
    try {
      const {entries}=await command('list',{section:'tasks'});
      if (token!==focusRequest || !open) return;
      const priority=task=>focusPriorities[task.meta?.priority] ?? 4;
      const assigned=task=>task.meta?.assignee===viewer ? 1 : 0;
      const tasks=entries.filter(task=>Object.hasOwn(taskStates,task.status) && task.status!=='done')
        .sort((a,b)=>assigned(b)-assigned(a) || priority(a)-priority(b)).slice(0,3);
      const markup=tasks.length ? tasks.map(task=>`
        <button type="button" class="dw-overview-row" data-dw="open-tasks" data-id="${esc(task.id)}">
          <span class="dw-focus-task"><strong>${esc(task.title)}</strong><small>${taskStates[task.status]}</small></span>
          ${task.meta?.priority?statusChip(task.meta.priority,task.meta.priority):''}${icon('chevron')}
        </button>`).join('') : `<p class="dw-muted">${home.active_tasks?'Открой доску, чтобы выбрать задачу.':'Активных задач пока нет.'}</p>`;
      if (markup!==focusMarkup) {
        focusList.innerHTML=markup;
        focusMarkup=markup;
      }
    } catch (error) {
      if (token!==focusRequest || !open || error?.message==='dev_stale') return;
      focusThrough=null;
      if (!focusMarkup) focusList.innerHTML='<p class="dw-muted">Не удалось загрузить задачи.</p>';
    }
  }
  async function sync({refresh=false}={}) {
    if (!permitted || document.hidden) return;
    if (syncing) { syncAgain ||= refresh; return; }
    syncing=true;
    const epoch=session;
    try {
      const data=await command('home',{since:cursor,active:open});
      if (!data?.viewer) return;
      home=data;
      cursor=data.through;
      renderHome();
      if (open && feedKey && !refresh) renderFeed();
      data.notices.forEach(showToast);
      if (open && refresh) {
        void loadFeed();
        if (mode==='detail' && detail) void showDetail(detail.entry.id,{background:true});
      }
    } catch (error) {
      if (open && !home) showError(error);
    } finally {
      if (epoch===session) {
        syncing=false;
        if (syncAgain) { syncAgain=false; scheduleSync(true); }
      }
    }
  }
  function scheduleSync(refresh=false) {
    scheduledRefresh ||= refresh;
    clearTimeout(scheduled);
    scheduled=setTimeout(()=>{
      const refreshFeed=scheduledRefresh;
      scheduledRefresh=false;
      void sync({refresh:refreshFeed});
    },refresh?160:0);
  }
  async function start() {
    stop();
    const epoch=session;
    try {
      const {data,error}=await client.rpc('skylon_dev_allowed');
      if (session!==epoch || error || data!==true) return;
    } catch { return; }
    permitted=true;
    nav.classList.remove('hidden');
    homeEntry.classList.remove('hidden');
    onAccessChange(true);
    if (typeof client.channel==='function') {
      channel=client.channel('skylon-developer-signals').on('postgres_changes',
        {event:'INSERT',schema:'public',table:'skylon_dev_signals'},()=>scheduleSync(true)).subscribe();
    }
    let intervals=0;
    timer=setInterval(()=>{if (open || ++intervals%3===0) void sync({refresh:open});},8000);
    void sync();
    const query=new URLSearchParams(location.search);
    if (query.has('developer')) {
      navigate('developer');
      selectSection(knownSection(query.get('developer')),idOf(query.get('entry')));
    }
  }

  function renderFilters() {
    const members=home?.members || [];
    filter.innerHTML=`<label class="dw-filter-search"><span class="dw-sr-only">Поиск по истории</span><input type="search" name="q" placeholder="Поиск по истории…" maxlength="120" value="${esc(filters.q)}"></label>
      ${section==='changelog'?`<label>Автор <select name="author">${options({'':'Все авторы',...Object.fromEntries(members.map(m=>[m.id,m.name||m.username]))},filters.author)}</select></label>
      <label>Категория <select name="category">${options({'':'Все категории',...Object.fromEntries(categories.map(c=>[c,c]))},filters.category)}</select></label>
      <label>Дата <input type="date" name="day" value="${esc(filters.day)}"></label>
      <label>Версия <input name="version" maxlength="40" value="${esc(filters.version)}"></label>`:''}
      <button type="submit" class="dw-primary">Найти</button><button type="button" class="dw-text-button" data-dw="clear-filter">Сбросить</button>`;
  }
  function selectSection(next,entry=null) {
    if (!permitted || !open) return;
    section=knownSection(next);
    request++; integrationRequest++;
    setPanel('');
    clearDialog(); clearComposer(); status();
    rows=pinned=[]; filters={}; older=false; feedKey=''; integrationResult=null;
    feed.innerHTML='<p class="dw-empty">Загружаем раздел…</p>';
    const [,title,subtitle]=sections[section];
    q('.dw-center h2').textContent=title;
    q('.dw-center-header p').textContent=subtitle;
    q('.dw-chat-compose').hidden=section!=='general';
    q('[data-dw="new"]').hidden=section==='general';
    const aux=q('[data-dw="aux"]');
    q('[data-dw="admins"]').hidden=section!=='security' || home?.viewer.role!=='Owner';
    aux.hidden=!['general','security','releases','builds'].includes(section);
    aux.textContent=section==='general'?'Закреплённые':section==='security'?'Журнал действий':'GitHub и Vercel';
    filter.hidden=true;
    q('[data-dw="search"]').setAttribute('aria-expanded','false');
    renderFilters(); renderHome();
    updateUrl(entry);
    void loadFeed({initial:true});
    if (['builds','releases'].includes(section)) void loadIntegrations();
    if (entry) void showDetail(entry);
  }

  function renderFeed({latest=false,more=false}={}) {
    const key=JSON.stringify([section,rows,older,integrationResult,home?.viewer.id,home?.members.map(p=>[p.id,p.name])]);
    if (key===feedKey) return;
    const bottom=feed.scrollHeight-feed.scrollTop-feed.clientHeight<130;
    const previousHeight=feed.scrollHeight;
    const previousScroll=feed.scrollTop;
    const members=home?.members||[];
    const pager=older?'<button type="button" data-dw="older" class="dw-text-button dw-older">Загрузить ещё</button>':'';
    const empty='В этом разделе пока нет записей.';
    const noResults=Object.values(filters).some(Boolean)?'По этому запросу ничего не найдено.':empty;
    if (section==='general') {
      feed.innerHTML=pager+(rows.length?[...rows].reverse().map(e=>renderMessage(e,home?.viewer.id)).join(''):`<div class="dw-empty">${icon('chat')}<p>${noResults}</p></div>`);
      if (more) feed.scrollTop=previousScroll+feed.scrollHeight-previousHeight;
      else if (latest || bottom) feed.scrollTop=feed.scrollHeight;
      else feed.scrollTop=previousScroll;
    } else if (section==='tasks') {
      feed.innerHTML=`<div class="dw-kanban">${Object.entries(taskStates).map(([key,title])=>{
        const lane=rows.filter(row=>row.status===key);
        return `<section class="dw-lane" data-lane="${key}"><h3>${title}<b>${lane.length}</b></h3>${lane.map(e=>renderCard(e,true,members)).join('')}</section>`;
      }).join('')}</div>`+pager;
    } else {
      feed.innerHTML=(['builds','releases'].includes(section)?renderIntegrations():'')+
        (rows.length?`<div class="dw-card-list">${rows.map(e=>renderCard(e,false,members)).join('')}</div>`:`<p class="dw-empty">${noResults}</p>`)+pager;
    }
    feedKey=key;
  }

  async function loadFeed({initial=false,more=false}={}) {
    if (!open) return;
    const token=++request;
    const before=more && rows.length?rows.at(-1).id:null;
    const sectionCode=section;
    try {
      const result=await command('list',{section:sectionCode,...filters,before});
      if (token!==request || !open) return;
      pinned=result.pinned;
      if (more) {
        rows=[...rows,...result.entries];
        older=result.entries.length===50;
      } else {
        const old=initial || !older?[]:rows.filter(row=>result.entries.length && row.id<result.entries.at(-1).id);
        rows=[...result.entries,...old];
        older=result.entries.length===50 && (!old.length || older);
      }
      renderFeed({latest:initial,more});
      if (!Object.values(filters).some(Boolean) && result.through && !document.hidden && !more) {
        const unread=home?.unread[sectionCode];
        // Don't acknowledge a newer event until the feed snapshot containing it has loaded.
        if (unread || initial || !home) {
          await command('seen',{section:sectionCode,through:result.through});
          if (open && sectionCode===section) scheduleSync();
        }
      }
    } catch(error) { if (token===request) showError(error); }
  }

  function renderIntegrations() {
    if (!integrationResult) return `<p class="dw-mode">${manual}</p>`;
    const {github,vercel}=integrationResult;
    if (!github && !vercel) return `<p class="dw-mode">${manual} · GitHub и Vercel не подключены</p>`;
    const buildLabel={READY:'Успешно',ERROR:'Ошибка',QUEUED:'В очереди',BUILDING:'Собирается',INITIALIZING:'Подготовка',CANCELED:'Отменена'};
    return `<div class="dw-integrations"><h3>GitHub и Vercel</h3>${github?.error?'<p>GitHub временно недоступен.</p>':''}
      ${Array.isArray(github) && github.length?`<section><h4>Коммиты GitHub</h4>${github.map(c=>`<article><a href="${esc(safeLink(c.url))}" target="_blank" rel="noopener noreferrer">${esc(c.sha)} · ${esc(c.title)}</a><small>${esc(c.author)} · ${esc(stamp(c.date))}</small></article>`).join('')}</section>`:''}
      ${vercel?.error?'<p>Vercel временно недоступен.</p>':''}
      ${Array.isArray(vercel) && vercel.length?`<section><h4>Деплои Vercel</h4>${vercel.map(d=>`<article><strong>${esc(d.title || d.sha || 'Деплой')}</strong>
        <div>${statusChip(d.state,buildLabel[d.state] || d.state)} <small>${esc(d.environment)} · ${esc(stamp(d.date))}</small></div></article>`).join('')}</section>`:''}</div>`;
  }
  async function loadIntegrations() {
    const token=++integrationRequest;
    try {
      const bearer=await accessToken();
      if (!bearer || token!==integrationRequest) return;
      const res=await fetch('/api/developer-integrations',{method:'POST',headers:{authorization:`Bearer ${bearer}`}});
      if (token!==integrationRequest || !open) return;
      integrationResult=res.ok?await res.json():{};
      if (token===integrationRequest && open) renderFeed();
    } catch {
      if (token===integrationRequest && open) { integrationResult={};renderFeed(); }
    }
  }

  function showModal(title,content,kind) {
    mode=kind; dialogStatus.textContent='';
    dialog.querySelector('h2').textContent=title;
    dialogBody.innerHTML=content;
    if (!dialog.open) dialog.showModal();
  }
  async function showDetail(id,{background=false}={}) {
    if (!id || !open) return;
    const ticket=++detailRequest;
    try {
      const result=await command('detail',{id});
      if (ticket!==detailRequest || !open) return;
      if (background && (mode!=='detail' || JSON.stringify(result)===JSON.stringify(detail))) return;
      const draft=background?dialogBody.querySelector('textarea[name="body"]'):null;
      if (draft && (draft.value || dialogBody.querySelector('input[type="file"]')?.files.length || dialogBody.contains(document.activeElement))) return;
      detail=result;
      const entry=result.entry, viewer=home?.viewer.id;
      const isMessage=entry.section==='general' || entry.parent;
      const isMine=entry.author?.id===viewer;
      const body=isMessage?renderMessage(entry,viewer,true):`${renderDetail(entry,home?.members || [])}
        ${isMine?`<div class="dw-detail-actions"><button type="button" class="dw-text-button" data-dw="edit" data-id="${entry.id}">Изменить</button>
        <button type="button" class="dw-text-button" data-dw="delete" data-id="${entry.id}">Удалить</button></div>`:''}`;
      const history=result.history.length?`<details class="dw-history"><summary>История правок · ${result.history.length}</summary>
        ${result.history.map(r=>`<article><small>${esc(r.editor?.name)} · ${esc(stamp(r.edited_at))}</small>
          <h4>${esc(r.snapshot.title)}</h4>${renderDetail(r.snapshot,home?.members || [],true)}</article>`).join('')}</details>`:'';
      const comments=isMessage?'':`<section class="dw-comments"><h3>Комментарии</h3>
        ${result.comments.map(c=>renderMessage(c,viewer,true)).join('')}${sendForm('comment')}</section>`;
      showModal(entry.title || 'Сообщение',`${body}${history}${comments}`,'detail');
      updateUrl(entry.id);
    } catch(error) { if (ticket===detailRequest) showError(error,dialog.open?dialogStatus:viewStatus); }
  }

  async function editor(id=null) {
    const ticket=++detailRequest;
    try {
      const entry=id?(await command('detail',{id})).entry:null;
      if (ticket!==detailRequest || !open) return;
      if (entry && (entry.section==='general' || entry.parent)) {
        showModal('Редактировать сообщение',`<form class="dw-form" data-dw-form="edit-message" data-id="${entry.id}" data-section="${entry.section}">
          <label class="dw-field-wide">Сообщение<textarea name="body" rows="5" maxlength="12000">${esc(entry.body)}</textarea></label>
          <label class="dw-field-wide">Добавить вложения ${attachmentInput}</label><p class="dw-form-status" role="status"></p>
          <button type="submit" class="dw-primary">Сохранить</button></form>`,'editor');
        return;
      }
      const code=entry?.section || section;
      const changes=code==='bugs'?(await command('list',{section:'changelog'})).entries:[];
      if (ticket!==detailRequest || !open) return;
      const title=workActions.find(([target])=>target===code)?.[3] || 'Новая запись';
      showModal(entry?'Редактировать запись':title,recordForm(code,entry,home?.members || [],changes),'editor');
    } catch(error) { if (ticket===detailRequest) showError(error,dialog.open?dialogStatus:viewStatus); }
  }

  function readFile(file) {
    return new Promise((resolve,reject)=>{
      const reader=new FileReader();
      reader.addEventListener('load',()=>resolve(String(reader.result).split(',',2)[1]),{once:true});
      reader.addEventListener('error',()=>reject(new Error('dev_file')),{once:true});
      reader.readAsDataURL(file);
    });
  }
  async function uploadFiles(form,epoch) {
    const queued=[];
    for (const field of form.querySelectorAll('input[type="file"]')) {
      for (const file of field.files) queued.push({file,slot:['before','after'].includes(field.name)?field.name:'file'});
    }
    if (queued.length>4) throw new Error('dev_file_limit');
    if (queued.some(({file})=>file.size>maxFile || file.size===0)) throw new Error('dev_file');
    const ids=[];
    for (const {file,slot} of queued) {
      const data=await readFile(file);
      if (epoch!==session || !open) throw new Error('dev_stale');
      const upload=await command('upload',{data,slot,name:file.name});
      ids.push(upload.id);
    }
    return ids;
  }
  async function openFile(id) {
    try {
      const file=await command('file',{id});
      if (!open) return;
      const bytes=Uint8Array.from(atob(file.content),char=>char.charCodeAt(0));
      const image=['image/png','image/jpeg','image/webp'].includes(file.mime);
      const url=URL.createObjectURL(new Blob([bytes],{type:image?file.mime:'application/octet-stream'}));
      if (image) {
        if (previewUrl) URL.revokeObjectURL(previewUrl);
        previewUrl=url;
        showModal(file.name,`<img class="dw-preview" alt="${esc(file.name)}" src="${esc(url)}">
          <a class="dw-text-button" href="${esc(url)}" download="${esc(file.name)}">Скачать</a>`,'preview');
      } else {
        const link=document.createElement('a');
        link.href=url; link.download=file.name; link.click();
        setTimeout(()=>URL.revokeObjectURL(url),1200);
      }
    } catch(error) { showError(error,dialog.open?dialogStatus:viewStatus); }
  }

  async function save(form) {
    if (submitBusy || !open) return;
    submitBusy=true;
    const epoch=session;
    const kind=form.dataset.dwForm;
    const fields=new FormData(form);
    const textbox=String(fields.get('body')||'').trim();
    const parent=kind==='comment'?detail?.entry.id:kind==='chat'?reply?.id:null;
    const entryId=idOf(form.dataset.id);
    const sectionCode=form.dataset.section || (kind==='comment'?detail?.entry.section:section);
    const target=form.querySelector('.dw-form-status');
    const button=form.querySelector('[type="submit"]');
    const previous=detail;
    button.disabled=true; target.textContent='';
    try {
      const payload={body:textbox,section:sectionCode,id:entryId,parent};
      if (kind==='record') {
        payload.title=fields.get('title'); payload.status=fields.get('status') || ''; payload.meta={};
        for (const [key,value] of fields) {
          if (typeof value !== 'string' || ['body','title','status'].includes(key)) continue;
          if (key==='checklist') {
            const old=previous?.entry?.id===entryId?previous.entry.meta.checklist||[]:[];
            payload.meta.checklist=value.split('\n').map(line=>line.trim()).filter(Boolean).map(text=>({text,done:old.find(l=>l.text===text)?.done || false}));
          } else payload.meta[key]=value.trim();
        }
      }
      payload.files=await uploadFiles(form,epoch);
      if (epoch!==session || !open) return;
      const result=await command('save',payload);
      if (kind==='chat') { clearComposer(); await loadFeed(); feed.scrollTop=feed.scrollHeight; }
      else if (kind==='comment') { await showDetail(parent); }
      else {
        const targetId=previous?.entry?.id && kind==='edit-message' && sectionCode!=='general' ? previous.entry.id : result.id;
        await showDetail(targetId);
      }
      scheduleSync(true);
    } catch(error) { showError(error,target); }
    finally { if (epoch===session) { submitBusy=false; button.disabled=false; } }
  }

  async function update(action,data) {
    try {
      await command(action,data);
      if (action==='delete' && mode==='detail' && detail?.entry.id===data.id) {
        clearDialog();
        updateUrl();
      } else if (mode==='detail' && detail) await showDetail(detail.entry.id,{background:true});
      scheduleSync(true);
    } catch(error) { showError(error,dialog.open?dialogStatus:viewStatus); }
  }

  function setPanel(next) {
    panel=next===panel?'':next;
    if (panel) root.dataset.panel=panel;
    else root.removeAttribute('data-panel');
    for (const button of root.querySelectorAll('[data-dw="panel"]')) button.setAttribute('aria-expanded',String(button.dataset.panel===panel));
  }
  async function auxiliary() {
    if (section==='general') {
      showModal('Закреплённые сообщения',pinned.length?pinned.map(e=>renderMessage(e,home?.viewer.id,true)).join(''):'<p>Закреплённых сообщений пока нет.</p>','pins');
    } else if (section==='security') {
      showModal('Журнал действий','<p>Загружаем журнал…</p>','audit');
      try {
        const result=await command('audit');
        if (mode!=='audit') return;
        dialogBody.innerHTML=result.events.length?result.events.map(e=>`<article class="dw-audit">
          <div><strong>${esc(auditLabels[e.kind] || e.kind)}</strong><small>${esc(e.actor?.name || 'Участник')} · ${esc(stamp(e.created_at))}</small></div>
          ${e.entry_id?`<button type="button" class="dw-text-button" data-dw="detail" data-id="${e.entry_id}">#${e.entry_id}</button>`:''}</article>`).join(''):'<p>Действий пока нет.</p>';
      } catch(error) { showError(error,dialogStatus); }
    } else {
      await loadIntegrations();
    }
  }

  async function adminRequest(action, username, target) {
    const epoch=session;
    const {data,error}=await client.rpc('skylon_dev_admin_manage',{
      p_action:action,p_username:username ?? null,p_target:target ?? null
    });
    if (session!==epoch) throw new Error('dev_stale');
    if (error || data?.error) throw new Error(error?.message || data.error);
    return data;
  }

  async function loadAdminHistory(ticket) {
    try {
      const {grants}=await adminRequest('history');
      if (mode!=='admins' || ticket!==detailRequest) return;
      q('[data-admin-history]').innerHTML=grants.length?grants.map(grant=>`<article class="dw-audit">
        <div><strong>@${esc(grant.username)}</strong><small>${esc(grant.actor?.name || 'Владелец')} · ${esc(stamp(grant.granted_at))}</small></div>
      </article>`).join(''):'<p class="dw-muted">Назначений пока нет.</p>';
    } catch (error) {
      if (mode==='admins' && ticket===detailRequest) showError(error,dialogStatus);
    }
  }

  function openAdminManager() {
    if (home?.viewer.role!=='Owner') return;
    const ticket=++detailRequest;
    adminCandidate=null;
    showModal('Назначить администратора',`
      <form class="dw-form" data-dw-form="admin-lookup">
        <label class="dw-field-wide">Username<input name="username" placeholder="@username" maxlength="33" autocapitalize="none" spellcheck="false" required></label>
        <p class="dw-form-status" role="status"></p><button class="dw-primary" type="submit">Найти аккаунт</button>
      </form>
      <div data-admin-candidate></div>
      <section class="dw-history"><h3>Последние назначения</h3><div data-admin-history></div></section>`,'admins');
    void loadAdminHistory(ticket);
  }

  async function lookupAdmin(form) {
    const ticket=detailRequest;
    const button=form.querySelector('button');
    const result=form.querySelector('[role="status"]');
    const username=form.elements.username.value.trim();
    adminCandidate=null;
    q('[data-admin-candidate]').replaceChildren();
    result.textContent='';
    button.disabled=true;
    try {
      const profile=await adminRequest('lookup',username);
      if (mode!=='admins' || ticket!==detailRequest || form.elements.username.value.trim()!==username) return;
      if (profile.platform_admin && profile.workspace_member) {
        result.textContent=`@${profile.username} уже администратор рабочей среды.`;
        return;
      }
      adminCandidate=profile;
      q('[data-admin-candidate]').innerHTML=`<article class="dw-card">
        <strong>${esc(profile.name || profile.username)} · @${esc(profile.username)}</strong>
        ${profile.display_id?`<small>ID ${esc(profile.display_id)}</small>`:''}
        <p>Права дают доступ к управлению пользователями и балансами SKYLON.</p>
        <button type="button" class="dw-primary" data-dw="grant-admin">Выдать полные права</button>
      </article>`;
    } catch(error) {
      if (mode==='admins' && ticket===detailRequest) showError(error,result);
    } finally { button.disabled=false; }
  }

  async function grantAdmin(button) {
    if (!adminCandidate) return;
    const ticket=detailRequest;
    const profile=adminCandidate;
    const result=q('[data-dw-form="admin-lookup"] [role="status"]');
    button.disabled=true;
    try {
      const outcome=await adminRequest('grant',profile.username,profile.id);
      if (mode!=='admins' || ticket!==detailRequest) return;
      result.textContent=outcome.status==='already_admin'
        ? `@${profile.username} уже администратор.` : `@${profile.username} получил полные права администратора.`;
      adminCandidate=null;
      q('[data-admin-candidate]').replaceChildren();
      void loadAdminHistory(ticket);
      scheduleSync(true);
    } catch(error) {
      if (mode==='admins' && ticket===detailRequest) showError(error,result);
    } finally { button.disabled=false; }
  }

  root.addEventListener('click',event=>{
    const button=event.target.closest('button[data-dw]');
    if (!button || !open) return;
    const action=button.dataset.dw, id=idOf(button.dataset.id);
    if (action==='section') selectSection(button.dataset.section);
    else if (action==='panel') setPanel(button.dataset.panel);
    else if (action==='aux') void auxiliary();
    else if (action==='admins') openAdminManager();
    else if (action==='grant-admin') void grantAdmin(button);
    else if (action==='new') void editor();
    else if (action==='open-tasks' || action==='quick-create') {
      selectSection(action==='open-tasks'?'tasks':button.dataset.section,id);
      q('.dw-center').scrollIntoView({block:'start'});
      if (action==='quick-create') void editor();
      else if (!id) feed.focus({preventScroll:true});
    }
    else if (action==='close') { clearDialog();updateUrl(); }
    else if (action==='detail') void showDetail(id);
    else if (action==='edit') void editor(id);
    else if (['pin','react'].includes(action)) void update(action,{id,emoji:button.dataset.emoji});
    else if (action==='delete' && confirm('Удалить запись?')) void update(action,{id});
    else if (action==='file') void openFile(button.dataset.id);
    else if (action==='search') { filter.hidden=!filter.hidden; button.setAttribute('aria-expanded',String(!filter.hidden)); if (!filter.hidden) filter.elements.q.focus(); }
    else if (action==='older') void loadFeed({more:true});
    else if (action==='clear-filter') { filters={}; renderFilters(); void loadFeed({initial:true}); }
    else if (action==='copy-code') {
      void copyText(button.closest('figure')?.querySelector('code').textContent || '');
    } else if (action==='copy-operation') {
      const operation=button.closest('.dw-operation-id')?.querySelector('code')?.textContent;
      if (operation) void copyText(operation);
    } else if (action==='emoji-input') {
      const input=button.closest('form').elements.body;
      input.setRangeText(button.dataset.emoji,input.selectionStart,input.selectionEnd,'end');
      button.closest('details').open=false; input.focus();
    } else if (action==='cancel-reply') {
      reply=null; chat.querySelector('.dw-composer-context').hidden=true;
    } else if (['reply','quote'].includes(action)) {
      reply=rows.find(row=>row.id===id);
      if (!reply) return;
      const context=chat.querySelector('.dw-composer-context');
      context.innerHTML=`<span>Ответ: ${esc(reply.author?.name || reply.author?.username || 'Участник')} · ${esc(reply.body.slice(0,100))}</span>
        <button type="button" data-dw="cancel-reply" class="dw-icon-button" aria-label="Отменить ответ">${icon('close')}</button>`;
      context.hidden=false;
      const input=chat.elements.body;
      if (action==='quote') input.setRangeText(reply.body.slice(0,2000).split('\n').map(line=>`> ${line}`).join('\n')+'\n\n',input.selectionStart,input.selectionEnd,'end');
      input.focus();
    }
  });
  root.addEventListener('submit',event=>{
    const form=event.target;
    if (!form.dataset.dwForm || !open) return;
    event.preventDefault();
    if (form===filter) {
      filters=Object.fromEntries([...new FormData(filter)].filter(([,value])=>value));
      void loadFeed({initial:true});
    } else if (form.dataset.dwForm==='admin-lookup') void lookupAdmin(form);
    else void save(form);
  });
  root.addEventListener('change',event=>{
    const input=event.target, id=idOf(input.dataset.id);
    if (input.dataset.dw==='move') void update('move',{id,status:input.value});
    else if (input.dataset.dw==='check') void update('check',{id,index:Number(input.dataset.index),done:input.checked});
    else if (input.dataset.dw==='role') void update('role',{user:input.dataset.id,role:input.value});
    else if (input.type==='file') {
      const list=input.form?.querySelector('.dw-upload-list');
      if (list) list.textContent=fileLabel(input);
    }
  });
  root.addEventListener('input',event=>{
    if (event.target.form?.dataset.dwForm==='admin-lookup') {
      adminCandidate=null;
      q('[data-admin-candidate]').replaceChildren();
      event.target.form.querySelector('[role="status"]').textContent='';
      return;
    }
    if (event.target!==chat.elements.body || !event.target.value || Date.now()-typingAt<3500) return;
    typingAt=Date.now();
    void command('typing').catch(()=>{});
  });
  root.addEventListener('keydown',event=>{
    if (event.key==='Escape' && panel && !dialog.open) setPanel('');
    if (event.key==='Enter' && !event.shiftKey && !event.isComposing && event.target===chat.elements.body && matchMedia('(pointer:fine)').matches) {
      event.preventDefault(); chat.requestSubmit();
    }
  });
  root.addEventListener('dragstart',event=>{
    const card=event.target.closest('[draggable][data-entry]');
    if (!card || section!=='tasks') return;
    event.dataTransfer.effectAllowed='move';event.dataTransfer.setData('text/plain',card.dataset.entry);
  });
  root.addEventListener('dragover',event=>{if (section==='tasks' && event.target.closest('.dw-lane')) event.preventDefault();});
  root.addEventListener('drop',event=>{
    const lane=event.target.closest('.dw-lane');
    const id=idOf(event.dataTransfer.getData('text/plain'));
    if (!lane || !rows.some(row=>row.id===id) || section!=='tasks') return;
    event.preventDefault(); void update('move',{id,status:lane.dataset.lane});
  });
  dialog.addEventListener('cancel',event=>{event.preventDefault();clearDialog();updateUrl();});
  document.addEventListener('visibilitychange',()=>{if (!document.hidden) scheduleSync(true);});
  window.addEventListener('focus',()=>scheduleSync(true));
  function viewport() {
    if (open && window.visualViewport) root.style.setProperty('--dw-viewport',`${window.visualViewport.height}px`);
  }
  window.visualViewport?.addEventListener('resize',viewport);
  return {
    start, stop, leave, canOpen:()=>permitted,
    enter(){ if (!permitted || open) return; open=true; viewport(); selectSection('general'); scheduleSync(); }
  };
}
