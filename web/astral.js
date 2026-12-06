const icons = {
  qr: '<rect x="3" y="3" width="7" height="7" rx="1.4"/><rect x="14" y="3" width="7" height="7" rx="1.4"/><rect x="3" y="14" width="7" height="7" rx="1.4"/><path d="M14 14h3v3h-3zm6 0h1m0 5v2h-4m-3-1v1"/>',
  more: '<g fill="currentColor" stroke="none"><circle cx="12" cy="4" r="2.4"/><circle cx="12" cy="12" r="2.4"/><circle cx="12" cy="20" r="2.4"/></g>',
  camera: '<path d="M18 15V8a2 2 0 0 0-2-2h-2l-2-3H7L5 6H3a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h9"/><circle cx="9.5" cy="12" r="4"/><path d="M18 16v7m-3.5-3.5h7"/>',
  settings: '<path fill="currentColor" stroke="none" fill-rule="evenodd" d="m10 2-.6 2.1-2 .9-2-.9-2 3.4 1.6 1.5-.2 2.2L3 12.5l1.7 3.6 2.2-.2 1.6 1.5.1 2.3 3.9 1 1.1-2 2.2-.5 1.9 1.1 2.8-3-1.1-2 .5-2 2-1.3-1-3.8-2.4-.1-1.4-1.7.2-2.2L14 2l-1.5 1.6zM15.9 11.7a3.6 3.6 0 1 1-7.2 0 3.6 3.6 0 1 1 7.2 0Z"/>',
  contacts: '<circle cx="12" cy="12" r="10"/><circle cx="12" cy="9" r="3.2"/><path d="M5.6 19c1.2-5.3 11.6-5.3 12.8 0"/>',
  chats: '<path d="M18.4 10.3c0 3.9-3.5 7-8.1 7a10 10 0 0 1-3-.4L2.4 19l1.4-4A6.3 6.3 0 0 1 2 10.3c0-4 3.6-7 8.2-7s8.2 3 8.2 7Z"/><path d="M20.7 9.5c1.1 1.2 1.6 2.7 1.6 4.5 0 1.8-.7 3.4-1.9 4.6l1.2 3.4-4.1-1.8c-2.8.8-5.6.3-7.5-1.1"/>',
  chevron: '<path d="m9 5 7 7-7 7"/>',
  home: '<path d="m3 10 9-7 9 7v10H3zM9 20v-6h6v6"/>',
  game: '<path d="M7 6h10c2 0 3 2 4 5l1 5c.3 2-1.6 3.4-3 2l-3-3H8l-3 3c-1.4 1.4-3.3 0-3-2l1-5c1-3 2-5 4-5Z"/><path d="M6 10h5m-2.5-2.5v5M16 10h.01M19 12h.01"/>',
  trophy: '<path d="M7 4h10v6a5 5 0 0 1-10 0V4ZM7 6H3v2a4 4 0 0 0 4 4m10-6h4v2a4 4 0 0 1-4 4m-5 3v5m-4 0h8"/>',
  gift: '<rect x="4" y="9" width="16" height="4" rx="1"/><path d="M6 13v8h12v-8M12 9v12m0-12C5 9 5 4 8 4c2 0 4 5 4 5Zm0 0c7 0 7-5 4-5-2 0-4 5-4 5Z"/>',
  tasks: '<rect x="5" y="3" width="14" height="18" rx="3"/><path d="M9 8h6m-6 4h6m-6 4h3"/>',
  person: '<circle cx="12" cy="8" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2Z"/>',
  cart: '<path d="M2 4h3l3 11h11l3-8H6"/><circle cx="10" cy="19" r="1"/><circle cx="18" cy="19" r="1"/>',
  crown: '<path d="m3 6 5 5 4-7 4 7 5-5-2 11H5L3 6Zm3 14h12"/>',
  mail: '<rect x="3" y="5" width="18" height="14" rx="3"/><path d="m3 7 9 6 9-6"/>',
  lock: '<rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3m-4 4v3"/>',
  shield: '<path d="M12 3 4 6v5c0 4.5 3.4 8.2 8 10 4.6-1.8 8-5.5 8-10V6l-8-3Z"/><path d="m9 12 2 2 4-4"/>',
  id: '<rect x="3" y="5" width="18" height="14" rx="3"/><circle cx="8.5" cy="10" r="1.5"/><path d="M6 15c.6-2 4.4-2 5 0m3-5h4m-4 4h3"/>',
  close: '<path d="m6 6 12 12M18 6 6 18"/>',
  eye: '<path d="M2 12s4-6 10-6 10 6 10 6-4 6-10 6-10-6-10-6Z"/><circle cx="12" cy="12" r="2.5"/>',
  chart: '<path d="M3 20h18M5 17v-6h3v6m3 0V7h3v10m3 0V3h3v14"/>',
  book: '<path d="M12 5c-3-2-6-2-9-1v15c3-1 6-1 9 1 3-2 6-2 9-1V4c-3-1-6-1-9 1Zm0 0v15"/>',
  search: '<circle cx="10.5" cy="10.5" r="5.5"/><path d="m15 15 5 5"/>',
  moon: '<path d="M20 15.5A8.5 8.5 0 0 1 8.5 4 8.5 8.5 0 1 0 20 15.5Z"/>',
  sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v3m0 14v3M2 12h3m14 0h3M5 5l2 2m10 10 2 2M5 19l2-2M17 7l2-2"/>',
  play: '<path d="m8 4 13 8-13 8z"/>',
  edit: '<path d="m15 5 4 4M4 20l5-1L20 8l-4-4L5 15l-1 5Z"/>',
  copy: '<rect x="8" y="8" width="12" height="12" rx="3"/><path d="M16 8V7a3 3 0 0 0-3-3H7a3 3 0 0 0-3 3v6a3 3 0 0 0 3 3h1"/>',
  collection: '<path d="m12 3 8 4.5v9L12 21l-8-4.5v-9L12 3Zm0 9 8-4.5M12 12 4 7.5M12 12v9"/>',
  share: '<path d="M12 15V3m-4 4 4-4 4 4M6 11H5v9h14v-9h-1"/>',
  wallet: '<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M21 10h-5a2 2 0 0 0 0 4h5"/>',
  spark: '<path d="M12 2c1 6 3 9 10 10-7 1-9 4-10 10-1-6-3-9-10-10 7-1 9-4 10-10Z"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  medal: '<circle cx="12" cy="14" r="6"/><path d="m9 8-3-5h12l-3 5"/>',
  chat: '<path d="M4 5h16v12H9l-5 4V5Z"/><path d="M8 9h8m-8 4h5"/>',
  people: '<circle cx="9" cy="8" r="3"/><path d="M3 20v-2a6 6 0 0 1 12 0v2m1-15a3 3 0 0 1 0 6m2 3a5 5 0 0 1 3 4v2"/>',
  music: '<path d="M9 17V5l11-2v12"/><ellipse cx="6" cy="17" rx="3" ry="2"/><ellipse cx="17" cy="15" rx="3" ry="2"/>',
  bell: '<path d="M18 9a6 6 0 1 0-12 0c0 5-2 6-2 7h16c0-1-2-2-2-7m-8 10a2 2 0 0 0 4 0"/>',
  grid: '<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><rect x="14" y="14" width="6" height="6" rx="1"/>'
};
export const uiIcon = name => `<svg class="astral-icon" viewBox="0 0 24 24" aria-hidden="true">${icons[name] || icons.grid}</svg>`;

const format = new Intl.NumberFormat('ru-RU', { maximumFractionDigits: 3 });
const balances = new WeakMap();
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const motionOff = () => reduced.matches || document.body.classList.contains('v11reduce');

export function animateBalance(element, value, currency) {
  const target = value == null ? null : Number(value);
  let state = balances.get(element);
  if (!state) {
    state = {};
    balances.set(element, state);
  }
  if (state.target === target) return;
  cancelAnimationFrame(state.frame);
  state.target = target;
  const draw = number => {
    state.value = number;
    element.textContent = `${number == null ? '—' : format.format(number)} ${currency}`;
  };
  if (state.value == null || !Number.isFinite(target) || motionOff() || document.hidden) {
    draw(Number.isFinite(target) ? target : null);
    return;
  }
  const from = state.value;
  const started = performance.now();
  const precision = currency === 'G' && (!Number.isInteger(from) || !Number.isInteger(target)) ? 100 : 1;
  function frame(now) {
    const progress = motionOff() ? 1 : Math.min(1, (now - started) / 360);
    draw(progress === 1 ? target : Math.round((from + (target - from) * (1 - (1 - progress) ** 3)) * precision) / precision);
    if (progress < 1) state.frame = requestAnimationFrame(frame);
  }
  state.frame = requestAnimationFrame(frame);
}

let toastTimer;
function notify(message) {
  const toast = document.getElementById('astral-toast');
  clearTimeout(toastTimer);
  toast.hidden = false;
  toast.textContent = message;
  toastTimer = setTimeout(() => { toast.hidden = true; }, 2500);
}
export async function copyText(value) {
  try {
    await navigator.clipboard.writeText(value);
    notify('Скопировано');
    return true;
  } catch {
    window.prompt('Скопируйте значение', value);
    return false;
  }
}
export async function profileShare(id) {
  const url = new URL(location.pathname, location.origin);
  url.searchParams.set('profile', id);
  if (navigator.share) {
    try { await navigator.share({ title: 'Профиль SKYLON', url: url.href }); return; }
    catch (error) { if (error.name === 'AbortError') return; }
  }
  await copyText(url.href);
}

export function syncNavigation(page) {
  const navigation = document.querySelector('.v11nav');
  const current = { roulette: 'games', 'battle-pass': 'home', orbit: 'games', mines: 'games', 'crystal-drop': 'games', 'light-circuit': 'games', cases: 'games', skinmarket: 'market', inventory: 'market', p2p: 'market', bank: 'economy', scstore: 'economy', black: 'economy', messenger: 'chat', collection: 'profile', achievements: 'profile', studio: 'profile', privacy: 'profile', passport: 'profile' }[page] || page;
  const buttons = [...navigation.querySelectorAll('button')];
  const index = buttons.findIndex(button => button.dataset.nav === current);
  buttons.forEach((button, position) => {
    if (position === index) button.setAttribute('aria-current', 'page');
    else button.removeAttribute('aria-current');
  });
  navigation.classList.toggle('has-current', index >= 0);
  if (index >= 0) navigation.style.setProperty('--nav-index', index);
  window.scrollTo(0, 0);
}

export function setupShell() {
  const drawer = document.getElementById('sidebar');
  const overlay = document.getElementById('sidebar-overlay');
  const trigger = document.getElementById('menu-trigger');
  const close = drawer.querySelector('.menu-close');
  const outside = document.querySelectorAll('.top, .mc, .v11nav');
  const list = drawer.querySelector('.nav');
  const menuIcons = {
    home: 'home', identity: 'id', studio: 'edit', passport: 'book', universe: 'grid',
    'battle-pass': 'trophy', roulette: 'game', privacy: 'lock', search: 'search', assistant: 'tasks', messenger: 'mail',
    friends: 'people', clans: 'shield', music: 'music', market: 'gift', p2p: 'cart',
    cases: 'collection', orbit: 'game', inventory: 'collection', skinmarket: 'spark',
    shop: 'cart', chat: 'chat', top: 'chart', notifications: 'bell', economy: 'wallet',
    competition: 'trophy', 'promo-store': 'gift', mines: 'grid', 'crystal-drop': 'spark', 'light-circuit': 'spark', coop: 'people', support: 'mail'
  };
  const links = [...list.querySelectorAll('.ni')];
  for (const [index, link] of links.entries()) {
    const page = link.getAttribute('onclick')?.match(/switchPage\('([^']+)/)?.[1];
    const icon = link.querySelector('.depth-nav-icon');
    if (icon && page) icon.innerHTML = uiIcon(menuIcons[page]);
    link.style.setProperty('--menu-delay', `${Math.min(index, 7) * 15}ms`);
    if (link.tagName !== 'A' || link.hasAttribute('href')) continue;
    link.tabIndex = 0;
    link.setAttribute('role', 'button');
    link.addEventListener('keydown', event => {
      if (event.key === 'Enter' || event.key === ' ') {
        event.preventDefault();
        link.click();
      }
    });
  }

  let rows, scrollFrame = 0;
  function shiftRows() {
    scrollFrame = 0;
    if (!drawer.classList.contains('open') || motionOff()) return;
    // Measure after layout changes, then use cached bounds while the list scrolls.
    rows ??= links.flatMap(link => {
      const height = link.offsetHeight;
      return height ? [{link, top: link.offsetTop, bottom: link.offsetTop + height}] : [];
    });
    const height = list.clientHeight;
    const maxTop = Math.max(0, list.scrollHeight - height);
    const top = Math.max(0, Math.min(list.scrollTop, maxTop));
    for (const row of rows) {
      const distance = Math.min(top > 0 ? row.top - top : Infinity,
        top < maxTop - 1 ? top + height - row.bottom : Infinity);
      const shift = Math.max(0, Math.min(1, 1 - distance / 22)) ** 2;
      if (row.shift === shift) continue;
      row.shift = shift;
      row.link.style.setProperty('--swipe-x', `${shift * 38}px`);
      row.link.style.setProperty('--swipe-opacity', String(1 - shift * .48));
    }
  }
  function scheduleRows() {
    if (!scrollFrame && drawer.classList.contains('open') && !motionOff()) {
      scrollFrame = requestAnimationFrame(shiftRows);
    }
  }
  const rowObserver = new ResizeObserver(() => {
    rows = undefined;
    scheduleRows();
  });
  for (const element of [list, ...links]) rowObserver.observe(element);
  reduced.addEventListener('change',scheduleRows);

  const scrollStep = 42, tickInterval = .11, tickLength = .038;
  let audio, previousTop = 0, distance = 0, lastTick = -Infinity;
  function prepareScrollSound() {
    const Audio = window.AudioContext || window.webkitAudioContext;
    if (!Audio) return;
    try {
      audio ??= new Audio();
      if (audio.state !== 'running') void audio.resume().catch(()=>{});
    } catch {}
  }
  function onScroll() {
    scheduleRows();
    if (!drawer.classList.contains('open') || audio?.state!=='running' || document.hidden) return;
    // Safari can report positions outside the list during rubber-band scrolling.
    const top = Math.max(0, Math.min(list.scrollTop, list.scrollHeight-list.clientHeight));
    distance += top-previousTop;
    previousTop = top;
    if (Math.abs(distance)<scrollStep) return;
    const time = audio.currentTime;
    if (time-lastTick<tickInterval) return;
    const down = distance>0;
    distance = 0;
    lastTick = time;
    const tone = audio.createOscillator(), gain = audio.createGain();
    tone.frequency.setValueAtTime(down?660:780,time);
    tone.frequency.exponentialRampToValueAtTime(down?430:520,time+tickLength);
    gain.gain.setValueAtTime(.001,time);
    gain.gain.exponentialRampToValueAtTime(.042,time+.004);
    gain.gain.exponentialRampToValueAtTime(.001,time+tickLength);
    tone.connect(gain).connect(audio.destination);
    tone.start(time);
    tone.stop(time+tickLength);
  }
  list.addEventListener('scroll',onScroll,{passive:true});

  function toggle() {
    const open = !drawer.classList.contains('open');
    if (open) previousTop = list.scrollTop;
    drawer.classList.toggle('open', open);
    overlay.classList.toggle('active', open);
    trigger.setAttribute('aria-expanded', String(open));
    drawer.inert = !open;
    outside.forEach(element => { element.inert = open; });
    document.body.classList.toggle('astral-menu-open', open);
    if (open) {
      distance = 0;
      lastTick = -Infinity;
      prepareScrollSound();
      scheduleRows();
    } else if (audio?.state==='running') {
      void audio.suspend().catch(()=>{});
    }
    (open ? close : trigger).focus({ preventScroll: true });
  }
  document.addEventListener('keydown', event => {
    if (!drawer.classList.contains('open')) return;
    if (event.key === 'Escape') toggle();
    if (event.key !== 'Tab') return;
    const items = [...drawer.querySelectorAll('button:not(:disabled), a[href], [tabindex="0"]')].filter(item => item.getClientRects().length);
    const first = items[0], last = items.at(-1);
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  });

  let start;
  document.addEventListener('touchstart', event => {
    if (event.touches.length !== 1 || !document.querySelector('.app.active') || document.querySelector('dialog[open], .pm.show')) return;
    const { clientX: x, clientY: y } = event.touches[0];
    const open = drawer.classList.contains('open');
    if (open ? drawer.contains(event.target) : x < 22) start = { x, y, open };
  }, { passive: true });
  document.addEventListener('touchcancel', () => { start = null; }, { passive: true });
  document.addEventListener('touchend', event => {
    if (!start) return;
    const { clientX, clientY } = event.changedTouches[0];
    const dx = clientX - start.x, dy = Math.abs(clientY - start.y);
    if (Math.abs(dx) > Math.max(52, dy * 1.5) && (start.open ? dx < 0 : dx > 0) && start.open === drawer.classList.contains('open')) toggle();
    start = null;
  }, { passive: true });
  return toggle;
}
