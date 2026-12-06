const colorKey = 'skylon_profile_color';
const defaultColor = '#764c96';
const hex = /^#[0-9a-f]{6}$/i;

function validColor(value) {
  return typeof value === 'string' && hex.test(value) ? value.toLowerCase() : null;
}

export function accountColor(user) {
  return validColor(user?.user_metadata?.[colorKey]);
}

function channels(color) {
  return color.slice(1).match(/../g).map(pair => parseInt(pair, 16));
}

function luminance(rgb) {
  const [red, green, blue] = rgb.map(channel => {
    const value = channel / 255;
    return value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
}

export function profileNameAttributes(value) {
  if (typeof value !== 'string' || !/^#(?:[\da-f]{3,4}|[\da-f]{6}|[\da-f]{8})$/i.test(value)) return '';
  let rgb = value.slice(1);
  if (rgb.length < 5) rgb = [...rgb].map(c => c + c).join('');
  rgb = '#' + rgb.slice(0,6).toLowerCase();
  if (rgb === '#ffffff') return '';
  return ` data-name-color="${rgb}" style="color:${value}"`;
}

export function applyProfileColor(article, value) {
  if (!article) return;
  const color = validColor(value);
  const graphite = color === '#000000';
  article.toggleAttribute('data-custom-color', Boolean(color));
  article.toggleAttribute('data-graphite', graphite);
  // Keep theme tokens on the article so the owner and a visible visitor profile can differ.
  if (!color) { article.removeAttribute('style'); return; }
  const rgb = channels(color);
  const baseLight = luminance(rgb);
  const darkInk = baseLight > 0.17913;
  const target = darkInk ? '#ffffff' : '#000000';
  const style = article.style;
  style.setProperty('--sk-profile-color', color);
  style.setProperty('--sk-hero-ink', darkInk ? '#000000' : '#ffffff');
  style.setProperty('--sk-edge-target', target);
  style.setProperty('--sk-action-glass', darkInk ? '#ffffff50' : '#00000035');
  style.setProperty('--sk-cover-blend', darkInk ? 'lighten' : 'darken');

  const name = article.querySelector('[data-name-color]');
  if (!name) return;
  const nameLight = luminance(channels(name.dataset.nameColor));
  const cover = article.querySelector('.sk-profile-cover');
  let edge = cover ? (darkInk ? 1 : 0)
    : luminance(rgb.map(v => v * 0.69 + (darkInk ? 255 : 0) * 0.31));
  // A graphite theme includes lighter motifs and may also show the owner's photo.
  if (graphite) edge = luminance(cover ? [105,105,105] : [65,65,65]);
  const nearest = Math.max(Math.min(baseLight, edge), Math.min(nameLight, Math.max(baseLight, edge)));
  const contrast = (Math.max(nameLight, nearest) + 0.05) / (Math.min(nameLight, nearest) + 0.05);
  name.toggleAttribute('data-name-plate', contrast < 4.5);
  name.style.setProperty('--sk-name-plate', nameLight > 0.17913 ? '#000000' : '#ffffff');
}

export async function fetchPublicColor(client, id) {
  try {
    const {data} = await client.auth.getSession();
    const token = data?.session?.access_token;
    if (!token) return null;
    const response = await fetch('/api/profile-color?id=' + encodeURIComponent(id), {
      headers:{authorization:'Bearer ' + token}, signal:AbortSignal.timeout(6500)
    });
    if (!response.ok) return null;
    return validColor((await response.json()).color);
  } catch { return null; }
}

export function setupColorEditor({form, client, getUser, updateUser, preview}) {
  const input = form.elements.namedItem('color');
  const swatch = form.querySelector('output');
  const status = form.querySelector('[role=status]');
  const save = form.querySelector('[type=submit]');
  let draft = null;
  function activeColor(user) {
    return draft && draft.owner === user?.id ? draft.color : accountColor(user);
  }
  function showChoice() {
    swatch.textContent = input.value.toUpperCase();
    swatch.style.backgroundColor = input.value;
    swatch.style.color = luminance(channels(input.value)) > 0.17913 ? '#000' : '#fff';
    status.textContent = '';
  }
  function fill() {
    draft = null;
    input.value = accountColor(getUser()) || defaultColor;
    showChoice();
    preview(accountColor(getUser()));
  }
  input.addEventListener('input', () => {
    const user = getUser();
    if (!user || !validColor(input.value)) return;
    draft = {owner:user.id, color:input.value};
    showChoice();
    preview(input.value);
  });
  form.addEventListener('submit', async event => {
    event.preventDefault();
    const user = getUser();
    const color = validColor(input.value);
    if (save.disabled || !user || !color) return;
    save.disabled = input.disabled = true;
    status.textContent = 'Сохраняем…';
    try {
      const {data, error} = await client.auth.updateUser({data:{[colorKey]:color}});
      if (getUser()?.id !== user.id) return;
      if (error || data?.user?.id !== user.id || accountColor(data.user) !== color) throw new Error();
      draft = null;
      updateUser(data.user);
      status.textContent = 'Цвет сохранён.';
    } catch {
      status.textContent = 'Не удалось сохранить цвет. Попробуй ещё раз.';
    } finally {
      save.disabled = input.disabled = false;
    }
  });
  return {fill, activeColor};
}
