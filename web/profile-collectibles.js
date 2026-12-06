import {copyText} from './astral.js';

const handlePattern = /^[a-z0-9_]{1,32}$/i;
const issueDate = new Intl.DateTimeFormat('ru-RU', {day:'numeric',month:'long',year:'numeric'});
const issueTime = new Intl.DateTimeFormat('ru-RU', {day:'numeric',month:'long',year:'numeric',hour:'2-digit',minute:'2-digit'});

function makeAliasButton(alias) {
  const button = document.createElement('button');
  button.type = 'button';
  button.dataset.collectibleAlias = alias.name;
  if (alias.issuedAt) button.dataset.issuedAt = alias.issuedAt;
  button.setAttribute('aria-haspopup','dialog');
  button.setAttribute('aria-controls','sk-collectible-sheet');
  button.textContent = '@' + alias.name;
  return button;
}

function paintAliases(article, aliases) {
  const row = article.querySelector('.sk-collectible-aliases');
  row.replaceChildren();
  row.hidden = !aliases.length;
  if (row.hidden) return;
  const main = article.dataset.primaryName;
  const mainMatch = aliases.find(alias => '@' + alias.name === main.toLowerCase());
  const first = mainMatch || (!main ? aliases[0] : null);
  const rest = first ? aliases.filter(alias => alias !== first) : aliases;
  const title = document.createElement('dt');
  const value = document.createElement('dd');
  if (first) value.append(makeAliasButton(first));
  else value.textContent = main;
  if (rest.length) {
    title.append('а также ');
    rest.forEach((alias, index) => {
      if (index) title.append(', ');
      title.append(makeAliasButton(alias));
    });
  } else title.textContent = 'Коллекционное имя пользователя';
  row.append(title, value);
}

export function setupProfileCollectibles({getAccessToken}) {
  const ownView = document.getElementById('profile-view');
  const publicView = document.getElementById('pm-body');
  const sheet = document.getElementById('sk-collectible-sheet');
  const find = selector => sheet.querySelector(selector);
  const details = find('#sk-collectible-details');
  const more = find('.sk-collectible-more');
  const copy = find('.sk-collectible-copy');
  let ownerId = '', ownerAliases = [], ownerRequest = 0;
  let current = null;

  async function fetchAliases(id) {
    try {
      const token = await getAccessToken();
      if (!token) return [];
      const url = new URL('/api/profile-aliases',location.origin);
      url.searchParams.set('id',id);
      const response = await fetch(url,{headers:{authorization:'Bearer ' + token},signal:AbortSignal.timeout(8000)});
      if (!response.ok) return [];
      const {aliases} = await response.json();
      if (!Array.isArray(aliases)) return [];
      const seen = new Set(), records = [];
      for (const alias of aliases) {
        if (typeof alias?.name !== 'string' || !handlePattern.test(alias.name)) continue;
        const name = alias.name.toLowerCase();
        if (seen.has(name)) continue;
        seen.add(name);
        const timestamp = typeof alias.issuedAt === 'string' && Number.isFinite(Date.parse(alias.issuedAt)) ? alias.issuedAt : '';
        records.push({name,issuedAt:timestamp});
      }
      return records;
    } catch { return []; }
  }
  function paintOwn() {
    const article = ownView.querySelector('.sk-profile');
    if (article?.dataset.collectibleId === ownerId) paintAliases(article,ownerAliases);
  }
  async function loadOwn(id) {
    if (!id) return;
    const request = ++ownerRequest;
    if (ownerId !== id) ownerAliases = [];
    ownerId = id;
    const records = await fetchAliases(id);
    if (request !== ownerRequest) return;
    ownerAliases = records;
    paintOwn();
  }
  async function loadPublic(article, requestedName, isCurrent) {
    const aliases = await fetchAliases(article.dataset.collectibleId);
    if (!isCurrent() || !article.isConnected) return;
    paintAliases(article,aliases);
    if (typeof requestedName !== 'string' || !handlePattern.test(requestedName)) return;
    const button = article.querySelector('[data-collectible-alias="' + requestedName.toLowerCase() + '"]');
    if (button && !sheet.open) open(button);
  }

  function line(label, value) {
    const dt = document.createElement('dt'), dd = document.createElement('dd');
    dt.textContent = label;
    dd.textContent = value;
    details.append(dt,dd);
  }
  function showDetails(on) {
    details.hidden = !on;
    more.setAttribute('aria-expanded',String(on));
    more.textContent = on ? 'Скрыть подробности' : 'Подробнее';
  }
  function open(button) {
    const article = button.closest('.sk-profile');
    if (!article || sheet.open) return;
    const phone = button.dataset.collectiblePhone;
    const kind = phone ? 'phone' : 'name';
    const id = article.dataset.collectibleId;
    const alias = button.dataset.collectibleAlias;
    const label = article.dataset.collectibleName;
    const issued = button.dataset.issuedAt ? new Date(button.dataset.issuedAt) : null;
    const url = new URL(location.pathname,location.origin);
    url.searchParams.set('profile',id);
    if (alias) url.searchParams.set('collectible',alias);
    const value = phone ? button.textContent : '@' + alias;
    const copyValue = phone || url.href;
    current = {button, id, kind, alias, copyValue, holder:article.closest('#profile-view,#pm-body')};
    sheet.dataset.kind = kind;
    find('[data-collectible-value]').textContent = value;
    find('[data-collectible-kind]').textContent = phone ? 'коллекционный номер телефона, принадлежащий' : 'коллекционное имя пользователя, принадлежащее';
    find('[data-collectible-owner]').textContent = label;
    const avatar = find('[data-collectible-avatar]');
    const portrait = article.querySelector('.sk-profile-portrait .av img');
    if (portrait) avatar.replaceChildren(portrait.cloneNode(false));
    else avatar.textContent = Array.from(label)[0] || 'S';
    find('#sk-collectible-summary').textContent = phone ? 'Этот номер указан в личном профиле SKYLON.'
      : 'Имя выдано администрацией SKYLON' + (issued ? ' ' + issueDate.format(issued).replace(/\.$/, '') : '') + '.';
    details.replaceChildren();
    if (phone) {
      line('Серия','+888');
      line('Видимость номера','Только тебе');
    } else {
      line('Выдала','Администрация SKYLON');
      if (issued) line('Дата выдачи',issueTime.format(issued));
      if (article.dataset.primaryName) line('Основное имя',article.dataset.primaryName);
    }
    copy.textContent = phone ? 'Копировать номер' : 'Копировать ссылку';
    showDetails(false);
    button.focus({preventScroll:true});
    sheet.showModal();
    sheet.scrollTop = 0;
  }

  for (const view of [ownView, publicView]) {
    view.addEventListener('click',event=>{
      const button = event.target.closest('[data-collectible-phone],[data-collectible-alias]');
      if (button) open(button);
    });
  }
  more.addEventListener('click',()=>showDetails(details.hidden));
  copy.addEventListener('click',async ()=>{
    const entry = current;
    if (entry && await copyText(entry.copyValue) && entry === current) copy.textContent = 'Скопировано';
  });
  find('.sk-collectible-close').addEventListener('click',()=>sheet.close());
  sheet.addEventListener('click',event=>{if (event.target === sheet) sheet.close();});
  sheet.addEventListener('close',()=>{
    if (sheet.open) return;
    const entry = current;
    current = null;
    if (!entry) return;
    find('[data-collectible-value]').textContent = '';
    find('[data-collectible-avatar]').replaceChildren();
    find('[data-collectible-owner]').textContent = '';
    details.replaceChildren();
    if (entry.button.isConnected || !entry.holder?.checkVisibility?.()) return;
    const article = entry.holder.querySelector('.sk-profile');
    if (article?.dataset.collectibleId !== entry.id) return;
    const selector = entry.kind === 'phone' ? '[data-collectible-phone]' : '[data-collectible-alias="' + entry.alias + '"]';
    article.querySelector(selector)?.focus({preventScroll:true});
  });
  function clear() {
    ownerRequest++;
    ownerId = '';
    ownerAliases = [];
    if (sheet.open) sheet.close();
  }
  return {paintOwn, loadOwn, loadPublic, clear};
}
