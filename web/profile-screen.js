import {copyText, profileShare} from './astral.js';

const dayFormat = new Intl.DateTimeFormat('ru-RU', {day:'2-digit', month:'short', year:'numeric'});
const clock = /^(?:[01]\d|2[0-3]):[0-5]\d$/;
const metadataKey = 'skylon_profile_info';

function contactInfo(user) {
  const info = user?.user_metadata?.[metadataKey];
  return info && typeof info === 'object' ? info : {};
}

const compactPhone = value => value.trim().replace(/[\s()\-]/g, '');
const regularPhone = /^\+7[0-9]{10}$/;
const collectiblePhone = /^\+888[0-9]+$/;

function savedProfilePhone(user) {
  const saved = contactInfo(user).phone;
  if (typeof saved === 'string') return saved;
  const accountPhone = typeof user?.phone === 'string' ? user.phone.trim().replace(/^\+?/, '+') : '';
  return collectiblePhone.test(compactPhone(accountPhone)) ? accountPhone : '';
}

function phoneForDisplay(value) {
  const phone = compactPhone(value);
  if (/^\+888\d{8}$/.test(phone)) return phone.replace(/^(\+888)(\d{4})(\d{4})$/, '$1 $2 $3');
  if (!regularPhone.test(phone)) return value;
  return phone.replace(/^(\+7)(\d{3})(\d{3})(\d{2})(\d{2})$/, '$1 ($2) $3-$4-$5');
}

function setupPhoneField(form) {
  const input = form.elements.phone;
  const prefix = form.querySelector('[data-phone-prefix]');
  const hint = document.getElementById('sk-phone-hint');
  const error = document.getElementById('sk-phone-error');
  let original = '', initialInput = '';

  function updateValidity(showMessage) {
    const raw = input.value.trim();
    const compact = compactPhone(raw);
    const unchanged = input.value === initialInput;
    const candidate = compact.startsWith('+') ? compact : '+7' + compact;
    const valid = unchanged || !raw || regularPhone.test(candidate);
    const message = valid ? '' : 'Введи номер с +7 и ровно десятью цифрами после семёрки.';
    input.setCustomValidity(message);
    prefix.hidden = raw.startsWith('+') || (unchanged && !!original && !regularPhone.test(compactPhone(original)));
    hint.textContent = unchanged && collectiblePhone.test(compactPhone(original))
      ? 'Это твой коллекционный номер. Для замены введи обычный номер с +7.'
      : '10 цифр после +7. Можно вставить номер целиком.';
    error.textContent = showMessage ? message : '';
    if (showMessage && !valid) input.setAttribute('aria-invalid', 'true');
    else input.removeAttribute('aria-invalid');
    if (!valid) return null;
    if (unchanged) return original;
    return raw ? candidate : '';
  }

  input.addEventListener('input', () => updateValidity(!!error.textContent));
  input.addEventListener('blur', () => updateValidity(true));
  input.addEventListener('invalid', () => updateValidity(true));
  return {
    fill(value) {
      original = typeof value === 'string' ? value : '';
      const compact = compactPhone(original);
      initialInput = regularPhone.test(compact) ? compact.slice(2) : original;
      input.value = initialInput;
      updateValidity(false);
    },
    read: () => updateValidity(true)
  };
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
  const phone = savedProfilePhone(user).trim();
  const number = compactPhone(phone);
  const collectible = collectiblePhone.test(number);
  const displayPhone = escape(phoneForDisplay(phone));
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
    phone:row(collectible ? 'коллекционный номер' : 'Телефон', collectible
      ? `<button type="button" data-collectible-phone="${escape(number)}" aria-haspopup="dialog" aria-controls="sk-collectible-sheet">${displayPhone}</button>`
      : displayPhone || edit('Добавить телефон','phone')),
    birthday:row('День рождения', birthday || edit('Указать дату рождения','birthday')),
    hours:row('Часы работы' + (hours.startsWith('<details>') ? '<span class="sk-local-clock">местное время</span>' : ''), hours, 'sk-profile-hours')
  };
}

export function setupProfileScreen({client, getUser, updateUser, upload, editProfile, navigate}) {
  const menu = document.getElementById('sk-profile-menu');
  const share = document.getElementById('sk-profile-share');
  const verified = document.getElementById('sk-profile-verified');
  const photo = document.getElementById('sk-profile-photo');
  const form = document.getElementById('sk-contact-form');
  const phone = setupPhoneField(form);
  const fields = ['birthday','start','end'];
  function openEditor(field) {
    editProfile(true);
    if (field) form.elements.namedItem(field)?.focus({preventScroll:false});
  }
  function fillContactFields() {
    const info = contactInfo(getUser());
    phone.fill(savedProfilePhone(getUser()));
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
    const previous = contactInfo(user);
    const submittedPhone = form.elements.phone.value;
    const values = {...previous, ...Object.fromEntries(fields.map(key=>[key,form.elements.namedItem(key).value.trim()]))};
    values.phone = phone.read();
    if (values.phone === null) {
      form.elements.phone.reportValidity();
      return;
    }
    if (Boolean(values.start) !== Boolean(values.end) || (values.start && values.start === values.end)) {
      status.textContent = 'Укажи начало и конец рабочего дня или оставь оба поля пустыми.';
      return;
    }
    values.zone = previous.zone && previous.start === values.start && previous.end === values.end
      ? previous.zone : Intl.DateTimeFormat().resolvedOptions().timeZone;
    save.disabled = true;
    try {
      const {data,error} = await client.auth.updateUser({data:{[metadataKey]:values}});
      if (getUser()?.id !== user.id) return;
      if (error || data?.user?.id !== user.id) throw new Error();
      updateUser(data.user);
      const pendingPhone = form.elements.phone.value;
      phone.fill(savedProfilePhone(data.user));
      if (pendingPhone !== submittedPhone) {
        form.elements.phone.value = pendingPhone;
        phone.read();
      }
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

  for (const holder of [document.getElementById('profile-view'), document.getElementById('pm-body')]) {
    holder.addEventListener('click', event => {
      const badge = event.target.closest('.sk-verification-button');
      if (!badge || verified.open) return;
      const profileStyle = getComputedStyle(badge.closest('.sk-profile'));
      verified.style.setProperty('--sk-verified-accent', profileStyle.getPropertyValue('--sk-blue') || '#9fc9ff');
      badge.focus({preventScroll:true});
      verified.showModal();
    });
  }
  for (const dialog of [share,menu,verified]) {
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
