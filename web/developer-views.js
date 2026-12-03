export const sections = {
  general: ['General', 'Чат разработчиков', 'Обсуждения, идеи и обновления', 'chat'],
  changelog: ['Changelog', 'Журнал изменений', 'Опубликованные изменения платформы', 'branch'],
  tasks: ['Tasks', 'Задачи команды', 'Планирование и ход работ', 'check'],
  bugs: ['Bug Reports', 'Ошибки', 'Воспроизведение, проверка и исправления', 'bug'],
  security: ['Security', 'Безопасность', 'Закрытые отчёты и журнал действий', 'shield'],
  releases: ['Releases', 'Релизы', 'История версий SKYLON', 'rocket'],
  builds: ['Builds', 'Сборки', 'Результаты сборок и тестирования', 'box'],
  ideas: ['Ideas', 'Предложения', 'Идеи для развития SKYLON', 'bulb'],
  docs: ['Documentation', 'Документация', 'Руководства и решения команды', 'book']
};
export const roleOptions = ['Administrator', 'Developer', 'Designer', 'Tester', 'DevOps'];
export const emojis = ['👍', '❤️', '🎉', '👀', '✅', '🔥'];
export const categories = ['FEATURE', 'FIX', 'UI/UX', 'SECURITY', 'PERFORMANCE', 'DATABASE', 'UPDATE'];
export const taskStates = {planned:'Запланировано', working:'В разработке', testing:'На тестировании', done:'Готово'};
const recordStates = {
  changelog: {published:'Опубликовано', draft:'Черновик'}, tasks:taskStates,
  bugs:{open:'Открыта', working:'В работе', fixed:'Исправлена', closed:'Закрыта'},
  security:{open:'Открыт', resolved:'Решён'}, releases:{draft:'Черновик',published:'Опубликовано'},
  ideas:{open:'На обсуждении', accepted:'Принято', declined:'Отклонено'}
};
const buildStates = {unverified:'Без проверки', queued:'В очереди', running:'Выполняется', passed:'Успешно', failed:'Ошибка', canceled:'Отменена'};
const priorities = ['Low','Medium','High','Critical'];
const dates = new Intl.DateTimeFormat('ru-RU',{dateStyle:'medium',timeStyle:'short',timeZone:'Europe/Moscow'});
const sizes = new Intl.NumberFormat('ru-RU',{maximumFractionDigits:1});
const icons = {
  code:'<path d="m8 6-6 6 6 6m8-12 6 6-6 6m-2-15-4 18"/>',
  lock:'<rect x="5" y="10" width="14" height="11" rx="3"/><path d="M8 10V7a4 4 0 0 1 8 0v3m-4 4v3"/>',
  chat:'<path d="M20 11.5a8 8 0 0 1-8 8 8 8 0 0 1-3-.6L4 21l1.5-4A8 8 0 1 1 20 11.5Z"/>',
  branch:'<circle cx="7" cy="5" r="2"/><circle cx="7" cy="19" r="2"/><circle cx="17" cy="7" r="2"/><path d="M7 7v10M7 15c2-5 10 0 10-6"/>',
  check:'<rect x="4" y="4" width="16" height="16" rx="3"/><path d="m8 12 3 3 5-6"/>',
  bug:'<rect x="7" y="8" width="10" height="12" rx="5"/><path d="M9 8 7 4m8 4 2-4M7 12H3m14 0h4M7 16H3m14 0h4m-9-5v7"/>',
  shield:'<path d="m12 3 8 3v5c0 5-3 8-8 10-5-2-8-5-8-10V6l8-3Z"/><path d="m9 12 2 2 4-4"/>',
  rocket:'<path d="M7 14c0-6 4-10 13-10 0 9-4 13-10 13l-3-3Zm0 0-3 1 3-6 5-2m-2 10-1 3 6-3 2-5M4 20l2-2"/><circle cx="15" cy="9" r="1.5"/>',
  box:'<path d="m12 3 8 4.5v9L12 21l-8-4.5v-9L12 3Zm0 9 8-4.5M12 12 4 7.5M12 21v-9"/>',
  bulb:'<path d="M8 16c0-2-3-3-3-7a7 7 0 0 1 14 0c0 4-3 5-3 7l-8 0Zm1 4h6m-3-4v-4"/>',
  book:'<path d="M12 6C8 3 5 4 3 5v14c3-2 6-2 9 0 3-2 6-2 9 0V5c-2-1-5-2-9 1Zm0 0v13"/>',
  menu:'<path d="M4 6h16M4 12h16M4 18h16"/>',
  people:'<circle cx="9" cy="8" r="3"/><path d="M3 19v-2a6 6 0 0 1 12 0v2m1-14a3 3 0 0 1 0 6m2 3a5 5 0 0 1 3 5"/>',
  send:'<path d="m21 3-7 18-3-8-8-3 18-7Zm0 0L11 13"/>',
  clip:'<path d="m8 14 7-7a2 2 0 0 1 3 3l-8 8a4 4 0 0 1-6-6l9-9"/>',
  close:'<path d="m6 6 12 12M18 6 6 18"/>',
  chevron:'<path d="m9 6 6 6-6 6"/>',
  plus:'<path d="M12 5v14M5 12h14"/>',
  search:'<circle cx="10.5" cy="10.5" r="5.5"/><path d="m15 15 4 4"/>'
};
export const icon = key => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${icons[key] || icons.code}</svg>`;
export const esc = value => String(value ?? '').replace(/[&<>"']/g,char=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
export const stamp = value => {
  const instant=value ? new Date(value) : null;
  return instant && Number.isFinite(instant.getTime()) ? dates.format(instant) : '';
};
export const safeLink = value => {
  if (typeof value !== 'string' || value.length > 2000) return '';
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && !url.username && !url.password ? url.href : '';
  } catch { return ''; }
};
const timeTag = value => `<time datetime="${esc(value)}">${esc(stamp(value))}</time>`;
const labels = {
  version:'Версия', category:'Категория', area:'Раздел сайта', files_changed:'Изменённые файлы',
  reason:'Причина', testing:'Тестирование', commit:'GitHub commit или pull request', assignee:'Ответственный',
  priority:'Приоритет', due:'Срок', checklist:'Чек-лист', reproduce:'Шаги воспроизведения', expected:'Ожидаемый результат',
  actual:'Фактический результат', device:'Устройство и браузер', severity:'Критичность', changelog:'Запись Changelog',
  environment:'Среда', build_status:'Статус сборки'
};

function inline(text) {
  const pattern = /(`[^`\n]+`|\*\*[^*\n]+\*\*|\*[^*\n]+\*|\[[^\]\n]+\]\([^\s)]+\)|(?:^|(?<=[^\w@]))@[\p{L}\p{N}_]{2,32})/gu;
  let html='', start=0;
  for (const match of text.matchAll(pattern)) {
    const token=match[0];
    html+=esc(text.slice(start,match.index));
    if (token.startsWith('`')) html+=`<code>${esc(token.slice(1,-1))}</code>`;
    else if (token.startsWith('**')) html+=`<strong>${esc(token.slice(2,-2))}</strong>`;
    else if (token.startsWith('*')) html+=`<em>${esc(token.slice(1,-1))}</em>`;
    else if (token.startsWith('@')) html+=`<mark>${esc(token)}</mark>`;
    else {
      const match=token.match(/^\[(.+)\]\((.+)\)$/);
      const url=safeLink(match[2]);
      html+=url?`<a href="${esc(url)}" target="_blank" rel="noopener noreferrer">${esc(match[1])}</a>`:esc(token);
    }
    start=match.index+token.length;
  }
  return html+esc(text.slice(start));
}

function codeBlock(lang, text) {
  const syntax = /("(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|\/\/[^\n]*|--[^\n]*|#[^\n]*|\b(?:const|let|async|await|function|return|class|select|insert|update|delete|create|where|from|as|and|or|def|import|true|false|null|if|else|for)\b|\b\d+(?:\.\d+)?\b)/gi;
  const code=text.split(syntax).map((token,index)=>index%2
    ? `<span class="dw-syntax-${/^["']/.test(token)?'string':/^(\/\/|--|#)/.test(token)?'comment':/^\d/.test(token)?'number':'word'}">${esc(token)}</span>`
    :esc(token)).join('');
  return `<figure class="dw-code"><figcaption>${esc(lang || 'Код')}<button type="button" class="dw-text-button" data-dw="copy-code">Копировать</button></figcaption><pre><code>${code}</code></pre></figure>`;
}

export function markdown(text='') {
  const lines=String(text).split('\n');
  let i=0, html='';
  while (i<lines.length) {
    const line=lines[i++];
    const fence=line.match(/^```([\w+.-]{0,20})\s*$/);
    if (fence) {
      const code=[];
      while (i<lines.length && !/^```\s*$/.test(lines[i])) code.push(lines[i++]);
      if (i<lines.length) i++;
      html+=codeBlock(fence[1],code.join('\n'));
    } else if (/^\s*[-*] /.test(line) || /^\d+\. /.test(line)) {
      const ordered=/^\d+\. /.test(line);
      const list=ordered?'ol':'ul';
      const pattern=ordered?/^\d+\. /:/^\s*[-*] /;
      html+=`<${list}><li>${inline(line.replace(pattern,''))}</li>`;
      while(i<lines.length && pattern.test(lines[i])) html+=`<li>${inline(lines[i++].replace(pattern,''))}</li>`;
      html+=`</${list}>`;
    } else if (/^#{1,3} /.test(line)) html+=`<h4>${inline(line.replace(/^#{1,3} /,''))}</h4>`;
    else if (line.startsWith('> ')) html+=`<blockquote>${inline(line.slice(2))}</blockquote>`;
    else if (line.trim()) html+=`<p>${inline(line)}</p>`;
    else html+='<div class="dw-paragraph-gap" aria-hidden="true"></div>';
  }
  return html;
}

export function avatar(person, online) {
  const name=person?.name||person?.username||'Участник';
  const fallback=Array.from(name).slice(0,2).join('').toLocaleUpperCase();
  const source=person?.avatar;
  const url=typeof source==='string' && /^\/web\//.test(source) ? source : safeLink(source);
  return `<span class="dw-avatar">${esc(fallback)}${url?`<img src="${esc(url)}" alt="" loading="lazy" decoding="async" referrerpolicy="no-referrer">`:''}
    ${online!==undefined?`<i class="${online?'online':''}" aria-label="${online?'Онлайн':'Офлайн'}"></i>`:''}</span>`;
}

export function roleBadge(role) {
  if (!['Owner',...roleOptions].includes(role)) return '<small class="dw-role">Участник</small>';
  return `<small class="dw-role dw-role-${role.toLowerCase()}">${role}</small>`;
}

function authorLine(entry) {
  const person=entry.author;
  return `<div class="dw-author"><strong>${esc(person?.name || person?.username || 'Участник')}</strong>
    ${person?.username?`<small>@${esc(person.username)}</small>`:''}
    ${roleBadge(person?.role)}<span class="dw-time">${timeTag(entry.created_at)}${entry.edited?' · изменено':''}</span></div>`;
}

function fileList(files=[]) {
  if (!files.length) return '';
  return `<div class="dw-files">${files.map(f=>`<button type="button" class="dw-file" data-dw="file" data-id="${esc(f.id)}">${icon('clip')}
    <span><strong>${f.slot==='before'?'До · ':f.slot==='after'?'После · ':''}${esc(f.name)}</strong>
    <small>${sizes.format(f.size/1024)} КБ</small></span><span>${f.mime.startsWith('image/')?'Открыть':'Скачать'}</span></button>`).join('')}</div>`;
}

function reactions(entry) {
  return `<div class="dw-reactions">${(entry.reactions || []).map(r=>`<button type="button" data-dw="react" data-id="${entry.id}" data-emoji="${esc(r.emoji)}" aria-label="Реакция ${esc(r.emoji)}" aria-pressed="${r.mine}">${esc(r.emoji)} ${r.count}</button>`).join('')}
    <details class="dw-emoji"><summary aria-label="Добавить реакцию">☺</summary><div>${emojis.map(e=>`<button type="button" data-dw="react" data-id="${entry.id}" data-emoji="${e}" aria-label="Реакция ${e}">${e}</button>`).join('')}</div></details></div>`;
}

export function renderMessage(entry, viewer, inDialog=false) {
  const own=entry.author?.id===viewer;
  const general=entry.section==='general';
  return `<article class="dw-message" data-entry="${entry.id}">
    ${avatar(entry.author)}
    <div class="dw-message-main">${authorLine(entry)}
      ${entry.pinned?`<small class="dw-pin-label">Закреплено</small>`:''}
      ${entry.reply?`<button type="button" class="dw-quote" data-dw="detail" data-id="${entry.reply.id}"><strong>${esc(entry.reply.name || 'Сообщение')}</strong>${esc(entry.reply.text)}</button>`:''}
      <div class="dw-markdown">${markdown(entry.body)}</div>${fileList(entry.files)}
      <footer class="dw-message-actions">${reactions(entry)}
        ${general && !inDialog?`<button data-dw="reply" data-id="${entry.id}" type="button">Ответить</button><button data-dw="quote" data-id="${entry.id}" type="button">Цитировать</button>`:''}
        ${general?`<button data-dw="pin" data-id="${entry.id}" type="button">${entry.pinned?'Открепить':'Закрепить'}</button>`:''}
        ${own?`<button data-dw="edit" data-id="${entry.id}" type="button">Изменить</button><button data-dw="delete" data-id="${entry.id}" type="button">Удалить</button>`:''}
      </footer>
    </div></article>`;
}

export function statusChip(value, text) {
  return `<span class="dw-chip${['passed','published','done','fixed','resolved','READY'].includes(value)?' success':['failed','Critical','ERROR'].includes(value)?' danger':''}">${esc(text)}</span>`;
}

const releaseLabels = new Set([
  'Исполнитель', 'Начало работы', 'Выкладка проверена', 'Длительность работы',
  'Инструменты', 'ID операции', 'ID выкладки Vercel'
]);

function releaseInfo(entry) {
  if (!['changelog','releases'].includes(entry.section)) return null;
  const body=(entry.body || '').replaceAll('\r\n','\n').trimEnd();
  const start=body.lastIndexOf('\n\n');
  if (start<0) return null;
  const fields=new Map();
  for (const line of body.slice(start+2).split('\n')) {
    const item=/^- \*\*([^*]+)\*\* (.+)$/.exec(line);
    if (!item || !releaseLabels.has(item[1]) || fields.has(item[1])) return null;
    fields.set(item[1],item[2].trim());
  }
  const id=fields.get('ID операции')?.match(/^`([a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12})`$/i)?.[1];
  if (!id || !fields.get('Инструменты') || !fields.get('Длительность работы')) return null;
  return {body:body.slice(0,start),fields,id};
}

export function renderCard(entry, compact=false, members=[]) {
  const m=entry.meta || {};
  const heading=`<button type="button" class="dw-card-title" data-dw="detail" data-id="${entry.id}">${esc(entry.title)}</button>`;
  const assignee=members.find(person=>person.id===m.assignee);
  const summary=compact?'':(releaseInfo(entry)?.body ?? entry.body ?? '').slice(0,260);
  return `<article class="dw-card" data-entry="${entry.id}" ${entry.section==='tasks'?'draggable="true"':''}>
    <div class="dw-cards-tags">${m.category?statusChip(m.category,m.category):''}${m.version?statusChip('version',m.version):''}
      ${m.priority || m.severity?statusChip(m.priority || m.severity,m.priority || m.severity):''}
      ${m.environment?statusChip('environment',m.environment):''}
      ${entry.status&&entry.section!=='tasks'?statusChip(entry.status,recordStates[entry.section]?.[entry.status] || entry.status):''}
      ${m.build_status?statusChip(m.build_status,buildStates[m.build_status] || m.build_status):''}</div>
    ${heading}
    ${summary?`<p class="dw-card-summary">${esc(summary)}</p>`:''}
    <div class="dw-card-foot">${compact && assignee ? esc(assignee.name || assignee.username) : esc(entry.author?.name || entry.author?.username || '')}
      ${m.due?`<span>До ${esc(m.due)}</span>`:timeTag(entry.created_at)}${entry.comments?`<span>${entry.comments} комм.</span>`:''}</div>
    ${entry.section==='tasks'?`<label class="dw-move-label"><span class="dw-sr-only">Статус задачи</span><select data-dw="move" data-id="${entry.id}">${options(taskStates,entry.status)}</select></label>`:''}</article>`;
}

export function options(items,selected) {
  const values=Array.isArray(items)?items.map(x=>[x,x]):Object.entries(items);
  return values.map(([k,label])=>`<option value="${esc(k)}"${k===selected?' selected':''}>${esc(label)}</option>`).join('');
}

function field(key, label, value='', config={}) {
  const {required,type='text',list,max=4000}=config;
  if (list) return `<label>${label}<select name="${key}" ${required?'required':''}>${options(list,String(value))}</select></label>`;
  if (type==='textarea') return `<label class="dw-field-wide">${label}<textarea name="${key}" maxlength="${max}" rows="3" ${required?'required':''}>${esc(value)}</textarea></label>`;
  return `<label>${label}<input name="${key}" type="${type}" value="${esc(value)}" maxlength="${max}" ${required?'required':''}></label>`;
}
const accept='.png,.jpg,.jpeg,.webp,.pdf,.txt,.md,.log,.csv,.json,.diff,.patch,.sql,.js,.ts,.css,.yml,.yaml,.py,.sh';
export const attachmentInput = `<input type="file" name="files" accept="${accept}" multiple>`;

export function recordForm(section,entry,members,changes) {
  const m=entry?.meta||{};
  const fieldFor=(key,config)=>field(key,labels[key],m[key],config);
  const assignees={'':'Не назначен',...Object.fromEntries(members.map(p=>[p.id,p.name || p.username]))};
  const linkChoices={'':'Выбрать изменение',...Object.fromEntries(changes.filter(p=>p.status==='published').map(p=>[p.id,`${p.meta?.version || ''} · ${p.title}`]))};
  if (m.changelog && !linkChoices[m.changelog]) linkChoices[m.changelog]=`Запись #${m.changelog}`;
  let extra='';
  if (['changelog','releases','builds'].includes(section)) extra+=fieldFor('version',{required:true,max:40});
  if (section==='changelog') extra+=fieldFor('category',{list:categories,required:true})+fieldFor('area',{required:true,max:120})
    +fieldFor('files_changed',{type:'textarea'})+fieldFor('reason',{type:'textarea'});
  if (['tasks','bugs'].includes(section)) extra+=fieldFor('assignee',{list:assignees});
  if (section==='tasks') extra+=fieldFor('priority',{list:priorities,required:true})+fieldFor('due',{type:'date'})
    +field('checklist','Чек-лист · один пункт на строку',m.checklist?.map(x=>x.text).join('\n'),{type:'textarea'});
  if (section==='bugs') extra+=['reproduce','expected','actual','device'].map(key=>fieldFor(key,{type:'textarea',required:true})).join('')
    +fieldFor('changelog',{list:linkChoices});
  if (['bugs','security'].includes(section)) extra+=fieldFor('severity',{list:priorities,required:true});
  if (['releases','builds'].includes(section)) extra+=fieldFor('environment',{list:['Production','Preview','Development'],required:true})
    +fieldFor('build_status',{list:buildStates,required:true});
  if (['changelog','releases','builds'].includes(section)) extra+=fieldFor('testing',{type:'textarea'})+fieldFor('commit',{type:'url'});
  const statuses=recordStates[section];
  return `<form class="dw-form" data-dw-form="record" data-section="${esc(section)}" data-id="${esc(entry?.id)}">
    ${field('title','Название',entry?.title,{required:true,max:160})}
    ${statuses?field('status','Статус',entry?.status ?? Object.keys(statuses)[0],{list:statuses,required:true}):''}
    ${field('body',section==='releases'?'Список изменений':'Описание',entry?.body,{required:true,type:'textarea',max:12000})}
    ${extra}
    ${section==='changelog'?'<label>Скриншот до<input type="file" name="before" accept=".png,.jpg,.jpeg,.webp"></label><label>Скриншот после<input type="file" name="after" accept=".png,.jpg,.jpeg,.webp"></label>':''}
    <label class="dw-field-wide">Вложения ${attachmentInput}</label>
    <p class="dw-form-status" role="status"></p><button class="dw-primary" type="submit">${entry?'Сохранить изменения':'Создать'}</button>
  </form>`;
}

export function renderDetail(entry, members, history=false) {
  const meta=entry.meta||{};
  const rows=Object.entries(meta).filter(([key,value])=>key!=='checklist' && value);
  const release=releaseInfo(entry);
  const releaseDetails=release?`<section class="dw-release-info" aria-label="Данные релиза"><h3>Данные релиза</h3>
    <dl>${[...release.fields].map(([label,value])=>label==='ID операции'
      ? `<dt>${label}</dt><dd class="dw-operation-id"><code>${esc(release.id)}</code>
        <button type="button" class="dw-text-button" data-dw="copy-operation" aria-label="Скопировать ID операции">Скопировать ID</button></dd>`
      : `<dt>${esc(label)}</dt><dd>${inline(value)}</dd>`).join('')}</dl></section>`:'';
  return `<div class="dw-detail-author">${avatar(entry.author)}${authorLine(entry)}</div>
    <div class="dw-markdown">${markdown(release?.body ?? entry.body)}</div>${releaseDetails}
    ${rows.length?`<dl class="dw-fields">${rows.map(([key,value])=>{
      let shown=esc(value);
      if (key==='assignee') {
        const person=members.find(p=>p.id===value);
        shown=esc(person?.name || person?.username || 'Участник недоступен');
      } else if (key==='changelog') shown=`<button type="button" class="dw-text-button" data-dw="detail" data-id="${esc(value)}">Запись #${esc(value)}</button>`;
      else if (key==='commit' && safeLink(value)) shown=`<a href="${esc(safeLink(value))}" rel="noopener noreferrer" target="_blank">Открыть на GitHub</a>`;
      else if (key==='build_status') shown=statusChip(value,buildStates[value] || value);
      return `<dt>${esc(labels[key] || key)}</dt><dd>${shown}</dd>`;
    }).join('')}</dl>`:''}
    ${meta.checklist?.length?`<fieldset class="dw-checklist"><legend>Чек-лист</legend>${meta.checklist.map((line,i)=>`<label><input type="checkbox" data-dw="check" data-id="${entry.id}" data-index="${i}" ${line.done?'checked':''}>${esc(line.text)}</label>`).join('')}</fieldset>`:''}
    ${fileList(entry.files)}${history?'':reactions(entry)}`;
}
