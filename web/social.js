const esc = value=>String(value??'').replace(/[&<>"']/g,char=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
const usernamePattern = /^[A-Za-z0-9_]{5,32}$/;
const messages = {
  social_username:'Введите username из 5–32 латинских букв, цифр или знаков подчёркивания.',
  social_missing:'Пользователь с таким username не найден.',
  social_self:'Это ваш username.',
  social_friend:'Этот игрок уже у вас в друзьях.',
  social_incoming:'Этот игрок уже отправил вам запрос. Его можно принять в списке ниже.',
  social_request_gone:'Этот запрос уже недоступен.',
  social_send_failed:'Не удалось отправить запрос.',
  social_forbidden:'Войдите в аккаунт.',
  clan_missing:'Этот клан недоступен.',
  clan_role:'У вас нет прав на это изменение роли.',
  clan_leader:'Оформление клана доступно лидеру.',
  clan_media:'Файл не удалось сохранить.',
  clan_already_member:'Сначала покиньте свой клан.',
  clan_join_failed:'Не удалось вступить в клан.',
  clan_leave_failed:'Не удалось покинуть клан.',
  PGRST202:'Для этой операции требуется обновление сервера.'
};
const message = error=>messages[error?.message] || messages[error?.code] || error?.message || 'Не удалось выполнить запрос.';
const legacyRows = data=>Array.isArray(data)?data:Array.isArray(data?.friends)?data.friends:[];
const handle = value=>String(value??'').trim().replace(/^@/,'');
const asId = value=>Number.isSafeInteger(Number(value))&&Number(value)>0?Number(value):null;
const roleLabels = {leader:'Leader','co-leader':'Co-leader',elder:'Elder',member:'Member'};
const avatars = /^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/;
const avatar = item => avatars.test(item?.avatar_url || '')
  ? `<span class="social-avatar"><img src="${item.avatar_url}" alt="" decoding="async"></span>`
  : `<span class="social-avatar" aria-hidden="true">${esc(String(item?.nickname||item?.name||'S').slice(0,1).toUpperCase())}</span>`;

export function setupFriends(root,toast,client,{user,profile,legacy,icon}) {
  const form=root.querySelector('form');
  const input=form.elements.username;
  const status=root.querySelector('[data-friend-status]');
  const result=root.querySelector('[data-friend-result]');
  const list=root.querySelector('[data-friend-list]');
  let target, current=0, busy=false, deciding=false, polling=false, timer, enhanced=true, shown, lastList='';
  let rows=new Map(), queue=[];
  const seen=new Set(), acceptedLegacy=new Set();

  function label(person) {
    return person.nickname || person.username || (person.legacy_id ? `Игрок #${person.legacy_id}` : 'Игрок');
  }
  function actions(person) {
    return `<div class="social-actions">
      <button type="button" class="btn friend-accept" data-friend-decision="accept" data-request-key="${esc(person.key)}">Принять</button>
      ${person.legacy_id?'':`<button type="button" class="btn bo" data-friend-decision="reject" data-request-key="${esc(person.key)}">Отклонить</button>`}</div>`;
  }
  function render() {
    const view=[...rows.values()].map(person=>`<li class="friend-row">
      ${avatar({...person,nickname:label(person)})}<div class="friend-person"><strong>${esc(label(person))}</strong>
      ${person.username?`<small>@${esc(person.username)}</small>`:''}
      <small>${({accepted:'В друзьях',incoming:'Входящий запрос',outgoing:'Исходящий запрос'})[person.state]}</small></div>
      ${person.state==='incoming'?actions(person):''}</li>`).join('') || '<li>Список пока пуст.</li>';
    if (view!==lastList) {
      list.innerHTML=view;
      lastList=view;
    }
    queue=queue.filter(key=>rows.get(key)?.state==='incoming');
    for (const [key,person] of rows) {
      if (person.state!=='incoming' || seen.has(key)) continue;
      seen.add(key);
      queue.push(key);
    }
    const next=queue[0];
    if (shown===next) return;
    shown=next;
    const person=rows.get(next);
    toast.hidden=!person;
    toast.innerHTML=person?`<article class="friend-toast-card">
      <header><span>${icon('people')} Новая заявка в друзья</span>
      <button type="button" data-friend-dismiss aria-label="Скрыть уведомление">×</button></header>
      <div class="friend-toast-body">${avatar({...person,nickname:label(person)})}
      <div class="friend-person" role="status"><strong>${esc(label(person))}</strong>
      ${person.username?`<small>@${esc(person.username)}</small>`:''}
      <p>Хочет добавить вас в друзья</p>
      ${Date.now()-Date.parse(person.created_at)<60_000?'<small>Только что</small>':''}</div></div>
      <p data-friend-toast-error class="social-status" role="status"></p>${actions(person)}
    </article>`:'';
  }

  function normalize(data) {
    const self=asId(profile()?.display_id);
    const result=new Map();
    for (const row of legacyRows(data)) {
      if (!row || typeof row!=='object') continue;
      if (row.id && row.request_id && ['accepted','incoming','outgoing'].includes(row.state)) {
        const key=String(row.request_id);
        result.set(key,{...row,key});
        continue;
      }
      const sender=asId(row.sender), recipient=asId(row.recipient);
      const oldState=String(row.state||row.status||'').toLowerCase();
      if (['rejected','declined'].includes(oldState)) continue;
      if (self && sender && recipient && (self===sender || self===recipient)) {
        const other=self===sender?recipient:sender;
        const key='legacy-'+other;
        const previous=result.get(key);
        const direction=self===recipient?'incoming':'outgoing';
        const state=oldState==='accepted'||row.accepted===true||acceptedLegacy.has(key)||(previous && previous.state!==direction)
          ?'accepted':direction;
        result.set(key,{key,state,legacy_id:other,username:row.username||row.friend_username,nickname:row.nickname});
      } else if (oldState==='accepted' && (row.username||row.friend_username)) {
        const username=row.username||row.friend_username;
        result.set(username,{username,state:'accepted'});
      }
    }
    return result;
  }

  async function call(action,name) {
    const {data,error}=await client.rpc('skylon_friends_web',{p_action:action,p_username:name||null});
    if (error) throw error;
    if (data===false || data?.ok===false) throw Error(data.error||data.message||'Запрос не выполнен.');
    return data;
  }

  async function load(silent=false) {
    const viewer=user()?.id, token=++current;
    if (!viewer || deciding) return;
    try {
      let data;
      if (enhanced) {
        const response=await client.rpc('skylon_friend_requests',{p_action:'inbox'});
        if (response.error?.code==='PGRST202') enhanced=false;
        else if (response.error) throw response.error;
        else data=response.data;
      }
      if (!enhanced) data=await legacy('friends');
      if (token!==current || user()?.id!==viewer) return;
      rows=normalize(data);
      render();
    } catch (error) {
      if (token===current && !silent && !rows.size) { list.textContent=message(error); lastList=''; }
    }
  }

  async function respond(event) {
    const button=event.target.closest('[data-friend-decision]');
    if (!button || deciding) return;
    const person=rows.get(button.dataset.requestKey), id=user()?.id;
    if (person?.state!=='incoming' || !id) return;
    const action=button.dataset.friendDecision;
    deciding=button.disabled=true;
    current++;
    const note=button.closest('.friend-toast-card')?.querySelector('[data-friend-toast-error]')||status;
    try {
      if (person.legacy_id && action==='accept') {
        const data=await legacy('accept',String(person.legacy_id));
        if (data===false || data?.ok===false) throw Error(data.error||data.message||'Запрос уже недоступен.');
        acceptedLegacy.add(person.key);
      } else {
        const {error}=await client.rpc('skylon_friend_requests',{p_action:action,p_user:person.id,p_request:person.key});
        if (error) throw error;
      }
      if (user()?.id!==id) return;
      if (action==='accept') rows.set(person.key,{...person,state:'accepted'});
      else rows.delete(person.key);
      status.textContent=action==='accept'?'Запрос принят.':'Запрос отклонён.';
      render();
    } catch (error) {
      if (user()?.id===id) note.textContent=message(error);
    } finally { deciding=button.disabled=false; if (user()?.id===id) void load(true); }
  }
  list.addEventListener('click',event=>void respond(event));
  toast.addEventListener('click',event=>{
    if (event.target.closest('[data-friend-dismiss]')) { queue.shift(); render(); }
    else void respond(event);
  });

  function showResult(person) {
    target=person;
    result.hidden=!person;
    result.innerHTML=person?`<strong>${esc(label(person))}</strong><small>@${esc(person.username)}</small>
      <div class="social-actions"><button type="button" class="btn" data-friend-send>Добавить в друзья</button></div>`:'';
  }
  input.addEventListener('input',()=>{
    if (!busy) { showResult(null); status.textContent=''; }
  });
  form.addEventListener('submit',async event=>{
    event.preventDefault();
    const name=handle(input.value), id=user()?.id;
    if (busy || !id) return;
    showResult(null);
    if (!usernamePattern.test(name)) { status.textContent=messages.social_username; return; }
    busy=true;
    const search=form.querySelector('button');
    search.disabled=input.disabled=true;
    status.textContent='Ищем…';
    try {
      const person=await call('find',name);
      if (user()?.id!==id || handle(input.value).toLowerCase()!==name.toLowerCase()) return;
      if (!person?.username) throw Error('social_missing');
      showResult(person);
      status.textContent='';
    } catch (error) {
      if (user()?.id===id) status.textContent=message(error);
    } finally { busy=false; search.disabled=input.disabled=false; }
  });
  result.addEventListener('click',async event=>{
    const button=event.target.closest('[data-friend-send]');
    const id=user()?.id;
    if (!button || !target || !id || busy) return;
    busy=button.disabled=true;
    try {
      await call('send',target.username);
      if (user()?.id!==id) return;
      status.textContent='Запрос отправлен.';
      void load();
    } catch (error) {
      if (user()?.id===id) { status.textContent=message(error); if(error?.message==='social_incoming')void load(); }
    } finally { busy=button.disabled=false; }
  });

  function poll() {
    if (!timer || document.hidden || polling) return;
    polling=true;
    void load(true).finally(()=>{polling=false;});
  }
  function start() {
    if (timer) return;
    timer=setInterval(poll,5000);
    poll();
  }
  document.addEventListener('visibilitychange',poll);
  window.addEventListener('focus',poll);
  function clear() {
    clearInterval(timer);
    timer=null;
    current++;
    input.value='';
    status.textContent='';
    list.replaceChildren();
    lastList='';
    rows.clear();
    queue=[];
    seen.clear();
    acceptedLegacy.clear();
    enhanced=true;
    showResult(null);
    render();
  }
  return {load,start,clear};
}

const photoTypes = { 'image/jpeg':'jpg','image/png':'png','image/webp':'webp' };
const bannerTypes = {...photoTypes,'video/mp4':'mp4','video/webm':'webm'};
const bannerBucket = 'skylon-clan-banners';

async function squarePhoto(file) {
  if (!Object.hasOwn(photoTypes,file.type)) throw Error('Выберите JPG, PNG или WebP.');
  if (file.size>20*1024*1024) throw Error('Размер файла должен быть до 20 МБ.');
  const bitmap=await createImageBitmap(file);
  const canvas=document.createElement('canvas');
  canvas.width=canvas.height=256;
  const crop=Math.min(bitmap.width,bitmap.height);
  canvas.getContext('2d').drawImage(bitmap,(bitmap.width-crop)/2,(bitmap.height-crop)/2,crop,crop,0,0,256,256);
  bitmap.close();
  return canvas.toDataURL('image/jpeg',.82);
}

export function setupClans(root,dialog,client,{user,next,legacy,giftArt,refreshProfile,onMembershipChange=()=>{}}) {
  const mine=root.querySelector('[data-my-clan]');
  const list=root.querySelector('[data-clans-list]');
  const form=root.querySelector('form');
  const status=root.querySelector('[data-clans-status]');
  const media=client.storage?.from(bannerBucket);
  let current, myClan, enhanced=false, busy=false, browse=0, catalog=0;

  async function clan(action,id,values={}) {
    const {data,error}=await client.rpc('skylon_clan_details',{p_action:action,p_clan:id,...values});
    if (error?.code==='PGRST202' && action==='view') {
      enhanced=false;
      const base=await next('clan',{id});
      const own=asId(myClan?.id)===id;
      if(!base) throw Error('clan_missing');
      const members=Array.isArray(base.members) && base.members.length ? base.members :
        own && Array.isArray(myClan.members)?myClan.members:[];
      return {...base,id,joined:own||base.joined,has_clan:!!asId(myClan?.id),
        viewer_role:base.own?'leader':'member',members:members.map(entry=>({
          ...entry,role:base.own && entry.id===user()?.id?'leader':
            String(entry.role||'').toLowerCase().replace(/^owner$/,'leader')
        }))};
    }
    if (error) throw error;
    enhanced=true;
    return data;
  }

  function card(item) {
    const id=asId(item?.id);
    if (!id) return '';
    const count=Array.isArray(item.members)?item.members.length:item.members;
    return `<button class="clan-card" type="button" data-open-clan="${id}">
      ${avatar(item)}<span><strong>${esc(item.name)}</strong>
      <small>${count==null?'Участники':esc(count)+' участников'}</small></span>
      <span class="clan-card-meta">${item.sc==null?'':esc(item.sc)+' SC'}<i aria-hidden="true">›</i></span></button>`;
  }

  async function load() {
    const viewer=user()?.id, token=++catalog;
    if (!viewer) return;
    const [directory,own]=await Promise.allSettled([next('clans'),legacy('my_clan')]);
    if (token!==catalog || user()?.id!==viewer) return;
    if (own.status==='fulfilled') myClan=own.value;
    const items=Array.isArray(directory.value)?directory.value:[];
    const id=asId(myClan?.id);
    const headline=items.find(item=>asId(item.id)===id);
    mine.innerHTML=id?card({...myClan,...headline,id}):own.status==='fulfilled'?'<p>Вы пока не в клане.</p>':'';
    list.innerHTML=directory.status==='fulfilled'?items.map(card).join('')||'<p>Кланов пока нет.</p>':'';
    form.hidden=!!id || own.status==='rejected';
    if (own.status==='rejected' || directory.status==='rejected') status.textContent=message(own.reason || directory.reason);
  }

  function bannerHTML(banner) {
    if (!media || !/^\d{1,16}\/[0-9a-f-]{36}\.(jpg|png|webp|mp4|webm)$/.test(banner?.path||'')) return '';
    const {data}=media.getPublicUrl(banner.path);
    const url=esc(data.publicUrl);
    return banner.kind==='video'
      ? `<video class="clan-banner-media" src="${url}" muted loop playsinline controls preload="metadata"></video>`
      : `<img class="clan-banner-media" src="${url}" alt="" decoding="async">`;
  }

  function member(entry,detail) {
    const role=Object.hasOwn(roleLabels,entry.role)?entry.role:'member';
    const isLeader=detail.viewer_role==='leader';
    const canManage=enhanced && (isLeader || (detail.viewer_role==='co-leader' && role!=='co-leader')) &&
      role!=='leader' && entry.id!==user()?.id && /^[0-9a-f-]{36}$/i.test(entry.id);
    const options=isLeader?['co-leader','elder','member']:['elder','member'];
    return `<li class="clan-member">${avatar(entry)}
      <span class="clan-member-name"><strong>${esc(entry.nickname||entry.name||'Участник')}</strong>
      ${entry.username?`<small>@${esc(entry.username)}</small>`:''}
      ${entry.tag?`<small style="color:${/^#[0-9a-f]{6}$/i.test(entry.color||'')?entry.color:'#c2b5d3'}">${esc(entry.tag)}</small>`:''}</span>
      <span class="clan-role" data-role="${role}">${roleLabels[role]}</span>
      ${canManage?`<label class="clan-role-control">Назначить роль
        <select data-clan-role="${esc(entry.id)}"><option value="">Выбрать</option>${options.map(key=>
          `<option value="${key}" ${key===role?'disabled':''}>${roleLabels[key]}</option>`).join('')}</select></label>`:''}
      ${detail.own && /^[0-9a-f-]{36}$/i.test(entry.id)?`<button class="btn bo clan-tag" type="button" data-clan-tag="${esc(entry.id)}">Тег</button>`:''}
    </li>`;
  }

  function render(detail) {
    const members=Array.isArray(detail.members)?detail.members:[];
    const gifts=Array.isArray(detail.gifts)?detail.gifts:[];
    const banner=bannerHTML(detail.banner);
    const imageAccept=Object.keys(photoTypes).join(','), bannerAccept=Object.keys(bannerTypes).join(',');
    dialog.innerHTML=`<article class="clan-detail">
      <header class="clan-header">
        ${detail.own?`<label class="clan-avatar-picker" title="Изменить аватар">${avatar(detail)}
          <input type="file" data-clan-avatar accept="${imageAccept}" aria-label="Изменить аватар клана"><span aria-hidden="true">✎</span></label>`:avatar(detail)}
        <div><h2>${esc(detail.name||'Клан')}</h2><p>${members.length} участников</p></div>
        <button type="button" class="btn bo clan-close" data-clan-close aria-label="Закрыть">×</button>
      </header>
      ${banner||detail.own&&enhanced?`<div class="clan-banner">${banner}</div>`:''}
      ${detail.own?`<div class="clan-edit">
        ${enhanced?`<label class="clan-file">Изменить баннер
          <small>Фото или видео до 20 МБ</small><input type="file" data-clan-banner accept="${bannerAccept}"></label>`:''}
        <button type="button" class="btn bo" data-clan-rename>Переименовать</button>
      </div>`:''}
      <p class="social-status" data-clan-dialog-status role="status"></p>
      <h3>Участники</h3><ul class="clan-members">${members.map(entry=>member(entry,detail)).join('')||'<li>Список участников пока пуст.</li>'}</ul>
      ${gifts.length?`<h3>Коллекция участников</h3><div class="nx-gifts">${gifts.map(item=>
        `<div>${giftArt(item.code)}<small>#${esc(item.serial)}</small></div>`).join('')}</div>`:''}
      ${detail.joined||detail.own?'<button type="button" class="btn bo clan-leave" data-clan-leave>Покинуть клан</button>':
        !detail.has_clan?'<button type="button" class="btn" data-clan-join>Вступить в клан</button>':''}
    </article>`;
    if (banner && !matchMedia('(prefers-reduced-motion: reduce)').matches && !document.body.classList.contains('v11reduce')) {
      const player=dialog.querySelector('video');
      if (player) void player.play().catch(()=>{});
    }
  }

  async function open(id) {
    const token=++browse, viewer=user()?.id;
    if (!id || !viewer || busy) return;
    current=null;
    dialog.innerHTML='<p class="social-status" role="status">Загружаем клан…</p><button class="btn bo" data-clan-close>Закрыть</button>';
    if (!dialog.open) dialog.showModal();
    try {
      const detail=await clan('view',id);
      if (token!==browse || user()?.id!==viewer || !dialog.open) return;
      current={...detail,id};
      render(current);
    } catch (error) {
      if (token===browse && dialog.open) dialog.querySelector('[role=status]').textContent=message(error);
    }
  }

  async function change(work,{membership=false}={}) {
    if (!current || busy) return;
    const viewer=user()?.id, id=current.id;
    busy=true;
    const controls=[...dialog.querySelectorAll('button:not([data-clan-close]),input,select')];
    controls.forEach(control=>control.disabled=true);
    let note=dialog.querySelector('[data-clan-dialog-status]');
    note.textContent='Сохраняем…';
    try {
      const result=await work(id);
      if (user()?.id!==viewer) return;
      if (membership) void onMembershipChange();
      if (!dialog.open) return;
      if (result?.left) { dialog.close(); await load(); return; }
      if (result) { current={...result,id}; render(current); }
      note=dialog.querySelector('[data-clan-dialog-status]');
      note.textContent='Готово.';
      void load();
    } catch (error) {
      if (dialog.open && user()?.id===viewer) note.textContent=message(error);
    } finally { busy=false; controls.forEach(control=>control.disabled=false); }
  }

  function updateAvatar(id,file) {
    return squarePhoto(file).then(async photo=>{
      if (enhanced) return clan('avatar',id,{p_value:photo});
      await next('clan_avatar',{image:photo});
      return clan('view',id);
    });
  }

  async function updateBanner(id,file) {
    if (!media || !Object.hasOwn(bannerTypes,file.type)) throw Error('Выберите JPG, PNG, WebP, MP4 или WebM.');
    if (file.size>20*1024*1024) throw Error('Размер файла должен быть до 20 МБ.');
    const path=`${id}/${crypto.randomUUID()}.${bannerTypes[file.type]}`;
    const {error}=await media.upload(path,file,{contentType:file.type,upsert:false});
    if (error) throw error;
    try {
      const detail=await clan('banner',id,{p_object:path});
      if (detail.previous_banner) void media.remove([detail.previous_banner]);
      return detail;
    } catch (error) {
      if (['clan_media','clan_leader'].includes(error?.message)) void media.remove([path]);
      throw error;
    }
  }

  root.addEventListener('click',event=>{
    const button=event.target.closest('[data-open-clan]');
    if (button) void open(asId(button.dataset.openClan));
  });
  form.addEventListener('submit',async event=>{
    event.preventDefault();
    const name=form.elements.name.value.trim();
    const viewer=user()?.id;
    if (!viewer || busy || !name || !confirm('Создать клан за 500 G?')) return;
    busy=true;
    const button=form.querySelector('button');
    button.disabled=true;
    status.textContent='Создаём клан…';
    try {
      await next('create',{name});
      if (user()?.id!==viewer) return;
      status.textContent='';
      form.reset();
      await refreshProfile();
      await load();
    } catch (error) {
      if (user()?.id===viewer) status.textContent=message(error);
    } finally { busy=false; button.disabled=false; }
  });
  dialog.addEventListener('click',event=>{
    const button=event.target.closest('button');
    if (!button) return;
    if (button.hasAttribute('data-clan-close')) { dialog.close(); return; }
    if (!current || busy) return;
    if (button.hasAttribute('data-clan-join')) void change(async id=>{
      if (enhanced) return clan('join',id);
      await legacy('join_clan',String(id));
      myClan=await legacy('my_clan');
      return clan('view',id);
    },{membership:true});
    if (button.hasAttribute('data-clan-leave') && confirm('Покинуть клан?')) void change(async id=>{
      if (enhanced) return clan('leave',id);
      await legacy('leave_clan');
      return {left:true};
    },{membership:true});
    if (button.hasAttribute('data-clan-rename')) {
      const name=prompt('Новое название клана',current.name)?.trim();
      if (name) void change(async id=>{ await next('rename',{name}); return clan('view',id); });
    }
    if (button.dataset.clanTag) {
      const tag=prompt('Тег (до 12 символов)');
      if (tag===null) return;
      const color=prompt('Цвет HEX','#b9a7ff');
      if (color!==null) void change(async id=>{ await next('tag',{user:button.dataset.clanTag,tag,color}); return clan('view',id); });
    }
  });
  dialog.addEventListener('change',event=>{
    const field=event.target;
    if (field.dataset.clanRole && field.value) {
      void change(id=>clan('role',id,{p_member:field.dataset.clanRole,p_value:field.value}));
    }
    const file=field.files?.[0];
    if (file && field.hasAttribute('data-clan-avatar')) void change(id=>updateAvatar(id,file));
    if (file && field.hasAttribute('data-clan-banner')) void change(id=>updateBanner(id,file));
  });
  dialog.addEventListener('close',()=>{ browse++; current=null; dialog.replaceChildren(); });
  function clear() {
    browse++;
    catalog++;
    current=myClan=null;
    if (dialog.open) dialog.close();
    mine.replaceChildren();
    list.replaceChildren();
    status.textContent='';
  }
  return {load,clear};
}
