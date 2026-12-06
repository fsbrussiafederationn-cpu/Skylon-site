import {copyText, profileShare} from './astral.js';

const dayFormat = new Intl.DateTimeFormat('ru-RU', {day:'2-digit', month:'short', year:'numeric'});
const clock = /^(?:[01]\d|2[0-3]):[0-5]\d$/;
const metadataKey = 'skylon_profile_info';

function contactInfo(user) {
  const info = user?.user_metadata?.[metadataKey];
  return info && typeof info === 'object' ? info : {};
}

function validBirthday(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return null;
  const date = new Date(value + 'T12:00:00');
  const [year, month, day] = value.split('-').map(Number);
  const today = new Date();
  today.setHours(23,59,59,999);
  return date.getFullYear() === year && date.getMonth() === month - 1 && date.getDate() === day && date <= today ? date : null;
}

function birthdayText(value) {
  const birth = validBirthday(value);
  if (!birth) return '';
  const now = new Date();
  const before = now.getMonth() < birth.getMonth() || (now.getMonth() === birth.getMonth() && now.getDate() < birth.getDate());
  const age = now.getFullYear() - birth.getFullYear() - Number(before);
  if(age < 0) return '';
  const years = new Intl.PluralRules('ru').select(age);
  return dayFormat.format(birth) + ' (' + age + ' ' + ({one:'год',few:'года'}[years] || 'лет') + ')';
}

export function renderContactRows(user, escape) {
  const info = contactInfo(user);
  const edit = (text, field) => '<button class="sk-field-add" type="button" data-edit-contact="' + field + '">' + text + '</button>';
  const row = (label, value, modifier = '') => '<div class="sk-profile-field ' + modifier + '"><dt>' + label + '</dt><dd>' + value + '</dd></div>';
  const phone = typeof info.phone === 'string' ? info.phone.trim() : '';
  const birthday = birthdayText(info.birthday);
  let hours = edit('Указать часы', 'start');
  if (clock.test(info.start) && clock.test(info.end) && info.start !== info.end) {
    try {
      const now = new Intl.DateTimeFormat('en-GB', {hour:'2-digit',minute:'2-digit',hourCycle:'h23',timeZone:info.zone || undefined}).format(new Date());
      const open = info.start < info.end ? now >= info.start && now < info.end : now >= info.start || now < info.end;
      const nextChange = (open ? 'закроется в ' : 'откроется в ') + (open ? info.end : info.start);
      hours = '<details><summary><span class="sk-profile-hours-state ' + (open?'sk-open':'sk-closed') + '">' + (open?'Открыто':'Закрыто') + '</span><small>' + nextChange + ' ﹀</small></summary><p>Ежедневно, ' + info.start + '–' + info.end + '</p></details>';
    } catch { hours = info.start + '–' + info.end; }
  }
  return {
    phone:row('Телефон', phone ? escape(phone) : edit('Добавить телефон','phone')),
    birthday:row('День рождения', birthday || edit('Указать дату рождения','birthday')),
    hours:row('Часы работы' + (hours.startsWith('<details>') ? '<span class="sk-local-clock">местное время</span>' : ''), hours, 'sk-profile-hours')
  };
}

export function setupProfileScreen({client, getUser, updateUser, upload, editProfile, navigate}) {
  const menu = document.getElementById('sk-profile-menu');
  const share = document.getElementById('sk-profile-share');
  const photo = document.getElementById('sk-profile-photo');
  const form = document.getElementById('sk-contact-form');
  const fields = ['phone','birthday','start','end'];
  function openEditor(field) {
    editProfile(true);
    if (field) form.elements.namedItem(field)?.focus({preventScroll:false});
  }
  function fillContactFields() {
    const info = contactInfo(getUser());
    for (const field of fields) form.elements.namedItem(field).value = typeof info[field] === 'string' ? info[field] : '';
    form.querySelector('[role=status]').textContent = '';
    form.elements.birthday.max = new Date().toLocaleDateString('sv-SE');
  }
  form.addEventListener('submit',async event=>{
    event.preventDefault();
    const user = getUser();
    const save = form.querySelector('[type=submit]');
    if (!user || save.disabled) return;
    const status = form.querySelector('[role=status]');
    const values = Object.fromEntries(fields.map(key=>[key,form.elements.namedItem(key).value.trim()]));
    if (Boolean(values.start) !== Boolean(values.end) || (values.start && values.start === values.end)) {
      status.textContent = 'Укажи начало и конец рабочего дня или оставь оба поля пустыми.';
      return;
    }
    const previous = contactInfo(user);
    values.zone = previous.zone && previous.start === values.start && previous.end === values.end
      ? previous.zone : Intl.DateTimeFormat().resolvedOptions().timeZone;
    save.disabled = true;
    try {
      const {data,error} = await client.auth.updateUser({data:{[metadataKey]:values}});
      if (getUser()?.id !== user.id) return;
      if (error || data?.user?.id !== user.id) throw new Error();
      updateUser(data.user);
      status.textContent = 'Сохранено.';
    } catch { status.textContent = 'Не удалось сохранить данные. Попробуй ещё раз.'; }
    finally { save.disabled = false; }
  });
  photo.addEventListener('change',async ()=>{
    const file = photo.files[0];
    if (!file) return;
    photo.value='';
    try { await upload(file); } catch (error) { alert(error.message || 'Не удалось загрузить фото.'); }
  });
  document.getElementById('profile-view').addEventListener('click',event=>{
    const target=event.target.closest('[data-edit-contact]');
    if(target) openEditor(target.dataset.editContact);
  });

  for (const dialog of [share,menu]) {
    dialog.querySelector('[data-profile-dialog-close]').addEventListener('click',()=>dialog.close());
    dialog.addEventListener('click',event=>{if(event.target === dialog)dialog.close();});
  }
  function openMenu(button) {
    menu.dataset.profileId = button.dataset.profileId || '';
    for (const item of menu.querySelectorAll('[data-menu-copy]')) {
      const value = button.dataset[item.dataset.menuCopy] || '';
      menu.dataset[item.dataset.menuCopy] = value;
      item.hidden = !value;
    }
    menu.querySelectorAll('[data-own-item]').forEach(item=>{item.hidden=button.dataset.profileOwn !== 'true';});
    if (!menu.open) menu.showModal();
  }
  function urlFor(id) {
    const url = new URL(location.pathname,location.origin);
    url.searchParams.set('profile',id);
    return url.href;
  }
  async function openShare(button) {
    const id = button.dataset.profileId;
    if (!id) return;
    share.dataset.profileId = id;
    const holder = share.querySelector('.sk-qr-code');
    holder.textContent = 'Загрузка QR-кода…';
    if (!share.open) share.showModal();
    try {
      const {qrcode} = await import('./vendor/qrcode-generator/qrcode.mjs');
      if (share.dataset.profileId !== id || !share.open) return;
      const code=qrcode(0,'M');
      code.addData(urlFor(id)); code.make();
      const image = document.createElement('img');
      image.alt = 'QR-код со ссылкой на профиль';
      image.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(code.createSvgTag({cellSize:5,margin:20,scalable:true}));
      holder.replaceChildren(image);
    } catch { holder.textContent = 'QR-код не загрузился. Можно скопировать ссылку.'; }
  }
  share.querySelector('[data-profile-copy-link]').addEventListener('click',()=>copyText(urlFor(share.dataset.profileId)));
  share.querySelector('[data-profile-send]').addEventListener('click',()=>profileShare(share.dataset.profileId));
  menu.querySelector('.sk-menu-list').addEventListener('click',event=>{
    const button=event.target.closest('button');
    if(!button)return;
    menu.close();
    if(button.dataset.profileRoute) {
      window.closeProfile();
      navigate(button.dataset.profileRoute);
    } else if(button.dataset.menuCopy) copyText(menu.dataset[button.dataset.menuCopy]);
    else if(button.hasAttribute('data-menu-share')) openShare(menu);
    else if(button.hasAttribute('data-menu-edit')) openEditor();
    else if(button.hasAttribute('data-open-drawer')) {
      window.closeProfile();
      window.toggleSidebar();
    }
  });
  return {fillContactFields,openMenu,openShare};
}
