import { catalog, rarity } from './ruler-catalog.js';
import { rouletteSound } from './ruler-audio.js';
import { setupRulerWheel } from './ruler-wheel.js';
import { gameSoundsEnabled, onGameSoundsChange } from './game-sound.js';

const number = new Intl.NumberFormat('ru-RU');
const percent = new Intl.NumberFormat('ru-RU', { maximumFractionDigits: 2 });
const date = new Intl.DateTimeFormat('ru-RU', { dateStyle: 'long', timeStyle: 'short', timeZone: 'Europe/Moscow' });
const compactDate = new Intl.DateTimeFormat('ru-RU', { day: 'numeric', month: 'long', timeZone: 'Europe/Moscow' });
const medals = {
  winter_orbit_bronze: ['Бронза', 'bronze'],
  winter_orbit_silver: ['Серебро', 'silver'],
  winter_orbit_silver_elite: ['Элитное серебро', 'silver-elite'],
  winter_orbit_gold: ['Золото', 'gold'],
  winter_orbit_gold_elite: ['Элитное золото', 'gold-elite'],
  winter_orbit_diamond: ['Бриллиант', 'diamond']
};
const tasks = [
  ['visit', 'Зайти в SKYLON', 25, 'Ежедневно'],
  ['daily', 'Забрать ежедневный бонус', 25, 'Ежедневно', 'home'],
  ['friend', 'Добавить друга', 100, 'Один раз за сезон', 'friends']
];
const purchaseErrors = {
  pending: 'Дождитесь подтверждения открытого счёта в Telegram.', owned: 'Battle Pass+ уже подключён.',
  auth: 'Войдите в аккаунт, чтобы купить.', limit: 'Слишком много открытых заказов. Завершите один из них.'
};
const spinErrors = {
  ruler_balance: 'Недостаточно Rulercoin.', ruler_closed: 'Рулетка временно недоступна.',
  ruler_forbidden: 'Рулетка недоступна для этого аккаунта.', ruler_invalid: 'Не удалось обработать запрос.',
  ruler_catalog: 'Состав рулетки временно недоступен.'
};
const goldErrors = {
  ruler_gold_balance: 'Недостаточно G для обмена.',
  ruler_closed: 'Обмен временно недоступен.',
  ruler_forbidden: 'Обмен недоступен для этого аккаунта.',
  ruler_invalid: 'Не удалось обработать запрос.'
};
const storageSound = 'skylon-ruler-sound';
const telegramLink = /^https:\/\/t\.me\/[a-z][a-z0-9_]{1,28}bot\?start=rc_[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;
const uuid = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;

function itemCard(code, kind, badge = '', loading = 'lazy') {
  const item = catalog.get(code);
  return `<li data-rarity="${rarity[kind].tone}"><img src="${item.image}" width="200" height="100" alt="" loading="${loading}" decoding="async" referrerpolicy="no-referrer"><strong>${item.name}</strong>${badge ? `<small>${badge}</small>` : ''}</li>`;
}

export function setupRulerSeason({ pass, wheel, inventory, dialog, catalogDate, client, user, accessToken, navigate, onAward, refreshBalance }) {
  const control = key => wheel.querySelector(`[data-ruler="${key}"]`);
  const passControl = key => pass.querySelector(`[data-pass="${key}"]`);
  const soundToggle = control('sound');
  try { soundToggle.checked = localStorage.getItem(storageSound) !== '0'; } catch { soundToggle.checked = true; }
  const isWheelVisible = () => wheel.classList.contains('active') && !document.hidden;
  const sound = rouletteSound(() => gameSoundsEnabled() && soundToggle.checked && isWheelVisible());
  const machine = setupRulerWheel(control('machine'), sound);
  soundToggle.onchange = () => {
    try { localStorage.setItem(storageSound, soundToggle.checked ? '1' : '0'); } catch {}
    if (!soundToggle.checked) sound.stop();
  };
  function syncSoundControl() {
    soundToggle.disabled = !gameSoundsEnabled();
    soundToggle.title = soundToggle.disabled ? 'Общий звук выключен в разделе «Игры»' : '';
    if (soundToggle.disabled) sound.stop();
  }
  onGameSoundsChange(syncSoundControl);
  syncSoundControl();
  let state, signature, request = 0, session = 0, spinBusy = false, buying = false;
  let pendingMemory, pendingGold, goldBusy = false, paymentTimer, recentOrder, awarded;

  function spinKey() { return `skylon.ruler.spin.${user()?.id}`; }
  function pendingSpin() {
    if (pendingMemory) return pendingMemory;
    try {
      const saved = JSON.parse(sessionStorage.getItem(spinKey()));
      if (uuid.test(saved?.id) && [1,10].includes(saved.count)) return saved;
    } catch {}
    return null;
  }
  function rememberSpin(value) {
    pendingMemory = value;
    try {
      if (value) sessionStorage.setItem(spinKey(), JSON.stringify(value));
      else sessionStorage.removeItem(spinKey());
    } catch {}
  }

  function goldKey() { return `skylon.ruler.gold.${user()?.id}`; }
  function pendingExchange() {
    if (pendingGold) return pendingGold;
    try {
      const saved = sessionStorage.getItem(goldKey());
      if (uuid.test(saved)) return saved;
    } catch {}
    return null;
  }
  function rememberExchange(operation, key) {
    pendingGold = operation;
    try {
      if (operation) sessionStorage.setItem(key, operation);
      else sessionStorage.removeItem(key);
    } catch {}
  }

  function updateButtons() {
    const pending = pendingSpin();
    const price = state?.spin_price;
    for (const button of wheel.querySelectorAll('button[data-spin-count]')) {
      const count = Number(button.dataset.spinCount);
      button.textContent = pending?.count === count ? `Проверить ${count === 1 ? 'спин' : '10 спинов'}`
        : `${count === 1 ? '1 спин' : '10 спинов'} · ${price ? number.format(count * price) : '—'} RC`;
      button.disabled = spinBusy || goldBusy || (pending ? pending.count !== count : !state?.enabled || state.balance < count * price);
    }
    for (const button of [passControl('buy'), ...wheel.querySelectorAll('button[data-rc-pack]')]) {
      button.disabled = buying || !state?.enabled || (button === passControl('buy') && (!state.season_open || state.plus));
    }
    const gold = control('gold-pack');
    if (gold) {
      const retry = pendingExchange();
      gold.querySelector('strong').textContent = retry && !goldBusy ? 'Проверить обмен' : `Купить ${number.format(state.gold_pack.rc)} RC`;
      gold.disabled = spinBusy || goldBusy || (!retry && !state.enabled);
    }
  }

  function renderDates() {
    const rouletteDate = control('date'), passDate = passControl('date');
    const endsAt = state?.season?.ends_at;
    const end = new Date(endsAt);
    catalogDate.hidden = !endsAt || !Number.isFinite(end.getTime());
    if (catalogDate.hidden) {
      for (const clock of [catalogDate, rouletteDate, passDate]) {
        clock.textContent = '';
        clock.removeAttribute('datetime');
      }
      return;
    }
    const formatted = `${date.format(end)} МСК`;
    catalogDate.dateTime = rouletteDate.dateTime = passDate.dateTime = end.toISOString();
    rouletteDate.textContent = state.season_open ? `Событие до ${formatted}` : `Событие завершилось ${formatted}`;
    passDate.textContent = state.season_open ? `До ${formatted}` : `Сезон завершился ${formatted}`;
    catalogDate.textContent = state.season_open ? `До ${compactDate.format(end)}` : `Сезон закрыт`;
  }

  function render() {
    machine.render(state.items);
    if (!awarded) {
      const featured = state.items['m9-frozen'] ? 'm9-frozen' : [...catalog.keys()].find(code => Object.hasOwn(rarity, state.items[code]));
      if (featured) showFeature(featured, state.items[featured], 'Предмет коллекции');
    }
    control('balance').textContent = `${number.format(state.balance)} RC`;
    const groups = Object.entries(rarity).map(([kind, tier]) => {
      const items = [...catalog.keys()].filter(code => state.items[code] === kind);
      if (!items.length) return '';
      const weight = state.tiers[kind] / 100;
      const chance = percent.format(weight / items.length);
      return `<section class="ruler-tier" data-rarity="${tier.tone}"><h3>${tier.title} <span>${percent.format(weight)}%</span></h3>
        <ul class="ruler-items">${items.map(code => itemCard(code, kind, `≈ ${chance}%`)).join('')}</ul></section>`;
    });
    control('catalog').innerHTML = groups.join('');
    const owned = Object.entries(state.inventory).filter(([code]) => catalog.has(code) && rarity[state.items[code]]);
    inventory.hidden = !owned.length;
    inventory.querySelector('ul').innerHTML = owned.map(([code, count]) => itemCard(code, state.items[code], `×${number.format(count)}`)).join('');
    const offer = state.gold_pack;
    const goldPack = Number.isSafeInteger(offer?.gold) && offer.gold > 0 && Number.isSafeInteger(offer.rc) && offer.rc > 0
      ? `<button type="button" class="btn bo" data-ruler="gold-pack"><strong></strong><small>За ${number.format(offer.gold)} G</small></button>` : '';
    control('packs').innerHTML = goldPack + state.packs.filter(pack => Number.isSafeInteger(pack.rc) && Number.isSafeInteger(pack.stars) && pack.rc > 0)
      .map(pack => `<button type="button" class="btn bo" data-rc-pack="${pack.rc}"><strong>${number.format(pack.rc)} RC</strong><small>${number.format(pack.stars)} Stars</small></button>`).join('');
    renderDates();
    const level = Math.min(8, 1 + Math.floor(state.xp / 100));
    const progress = level === 8 ? 100 : state.xp % 100;
    passControl('level').textContent = `Уровень ${level} из 8`;
    passControl('progress').value = progress;
    passControl('xp').textContent = level === 8 ? 'Максимальный уровень' : `${progress} / 100 XP до следующего уровня`;
    passControl('tasks').innerHTML = tasks.map(([id, title, xp, schedule, target]) => {
      const done = state.tasks.includes(id);
      return `<li><div><strong>${title}</strong><small>${schedule} · +${xp} XP</small></div>
        ${done ? '<span>Выполнено</span>' : state.season_open && target
          ? `<button type="button" class="btn bo" data-task-page="${target}">Перейти</button>` : '<span>—</span>'}</li>`;
    }).join('');
    passControl('rewards').innerHTML = [false,true].map(plus => {
      const rewards = state.rewards.filter(row => row.plus === plus && Object.hasOwn(medals, row.achievement));
      return `<section class="pass-track${plus ? ' pass-track-plus' : ''}"><h3>${plus ? 'Battle Pass+' : 'Бесплатный пропуск'}</h3>
        <ul>${rewards.map(row => {
          const [name, image] = medals[row.achievement];
          const status = row.earned ? 'Получено' : plus && !state.plus ? 'Доступно с Pass+' : '';
          return `<li class="${row.earned ? 'is-earned' : ''}"><img src="/web/achievements/winter-orbit-${image}.webp" alt="" width="84" height="84" loading="lazy"><strong>${name}</strong><small>Уровень ${row.level}</small>${status ? `<small class="pass-medal-status">${status}</small>` : ''}</li>`;
        }).join('')}</ul></section>`;
    }).join('');
    const plus = state.packs.find(pack => pack.rc === 0);
    passControl('buy').textContent = state.plus ? 'Battle Pass+ активен' : plus ? `Купить Battle Pass+ · ${number.format(plus.stars)} Stars` : 'Battle Pass+ недоступен';
    updateButtons();
  }

  async function load(visit = false) {
    if (!user()) return;
    const current = ++request;
    try {
      const { data, error } = await client.rpc('skylon_ruler_state', { p_visit: visit });
      if (current !== request) return;
      if (error || !data?.season) throw error || new Error('missing season');
      const serialized = JSON.stringify(data);
      if (serialized !== signature) {
        const changed = data.rewards.some(reward => reward.earned && !state?.rewards.some(previous => previous.achievement === reward.achievement && previous.earned));
        state = data;
        signature = serialized;
        render();
        if (changed) onAward();
      }
      passControl('error').hidden = control('error').hidden = true;
      if (recentOrder) {
        const paymentState = state.orders[recentOrder.id];
        if (paymentState === 'paid' || paymentState === 'refunded' || paymentState === 'refund_pending') {
          const shop = recentOrder.rc === 0 ? passControl : control;
          shop('payment-status').textContent = paymentState === 'paid'
            ? (recentOrder.rc === 0 ? 'Battle Pass+ подключён.' : 'Баланс Rulercoin пополнен.')
            : (paymentState === 'refunded' ? 'Stars возвращены.' : 'Возвращаем Stars.');
          shop('payment-link').hidden = true;
          if (paymentState !== 'refund_pending') {
            recentOrder = null;
            clearInterval(paymentTimer);
          }
        }
      }
    } catch {
      if (current !== request || state) return;
      passControl('error').hidden = control('error').hidden = false;
    }
  }

  function paymentText(rc, message) {
    const shop = rc === 0 ? passControl : control;
    shop('payment-status').textContent = message;
  }
  async function exchangeGold() {
    if (goldBusy || spinBusy || !state?.gold_pack || !user()) return;
    const key = goldKey();
    const pending = pendingExchange();
    if (!pending && !state.enabled) return;
    const operation = pending || crypto.randomUUID();
    const current = session;
    const status = control('gold-status');
    goldBusy = true;
    rememberExchange(operation, key);
    updateButtons();
    status.textContent = 'Обмениваем G на Rulercoin…';
    try {
      const { data, error } = await client.rpc('skylon_ruler_exchange_gold', { p_operation: operation });
      if (current !== session) return;
      if (error && Object.hasOwn(goldErrors, error.message)) {
        rememberExchange(null, key);
        status.textContent = goldErrors[error.message];
        return;
      }
      if (error || !Number.isSafeInteger(data?.credited) || !Number.isSafeInteger(data?.balance)) throw error || new Error('Invalid exchange result');
      rememberExchange(null, key);
      state.balance = data.balance;
      control('balance').textContent = `${number.format(data.balance)} RC`;
      status.textContent = `Начислено ${number.format(data.credited)} RC.`;
      void refreshBalance().catch(() => {});
      void load();
    } catch {
      if (current === session) status.textContent = 'Связь прервалась. Нажмите «Проверить обмен», чтобы получить результат.';
    } finally {
      if (current === session) {
        goldBusy = false;
        updateButtons();
      }
    }
  }

  async function purchase(rc) {
    if (buying) return;
    const shop = rc === 0 ? passControl : control;
    const current = session;
    buying = true;
    updateButtons();
    shop('payment-link').hidden = true;
    paymentText(rc, 'Создаём счёт…');
    try {
      const token = await accessToken();
      if (!token) throw new Error('auth');
      const response = await fetch('/api/ruler-stars', {
        method: 'POST', headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
        body: JSON.stringify({ rc })
      });
      const order = await response.json();
      if (current !== session) return;
      if (!response.ok || !telegramLink.test(order.url || '')) throw new Error(order.error);
      shop('payment-link').href = order.url;
      shop('payment-link').hidden = false;
      paymentText(rc, `Оплатите в Telegram. Заказ ${order.id}`);
      recentOrder = { id: order.id, rc, until: Date.now() + 2700000 };
      clearInterval(paymentTimer);
      paymentTimer = setInterval(() => {
        if (!recentOrder || Date.now() > recentOrder.until) clearInterval(paymentTimer);
        else if (!document.hidden && (pass.classList.contains('active') || wheel.classList.contains('active'))) void load();
      }, 7000);
      location.assign(order.url);
    } catch (error) {
      if (current === session) paymentText(rc, purchaseErrors[error.message] || 'Не удалось создать счёт в Telegram. Попробуйте ещё раз.');
    } finally {
      if (current === session) { buying = false; updateButtons(); }
    }
  }

  const feature = control('feature');
  const skip = control('skip');
  const showResults = control('result');
  const result = dialog.querySelector('.ruler-results');
  const status = control('spin-status');

  function showFeature(code, kind, label) {
    const item = catalog.get(code);
    feature.dataset.rarity = rarity[kind].tone;
    feature.querySelector('img').src = item.image;
    feature.querySelector('[data-ruler-feature-label]').textContent = label;
    feature.querySelector('strong').textContent = item.name;
    feature.querySelector('small').textContent = rarity[kind].title;
    feature.hidden = false;
  }

  function reveal() {
    if (awarded && isWheelVisible() && !dialog.open) dialog.showModal();
  }

  async function spin(count) {
    if (spinBusy || goldBusy || !state?.items) return;
    const pending = pendingSpin() || { id: crypto.randomUUID(), count };
    if (pending.count !== count) return;
    const current = session;
    const classifications = state.items;
    spinBusy = true;
    awarded = false;
    updateButtons();
    rememberSpin(pending);
    sound.stop();
    sound.ready();
    result.replaceChildren();
    skip.hidden = showResults.hidden = true;
    status.textContent = 'Получаем результат…';
    try {
      const { data, error } = await client.rpc('skylon_ruler_spin', { p_operation: pending.id, p_count: count });
      if (current !== session) return;
      if (error && Object.hasOwn(spinErrors, error.message)) {
        rememberSpin(null);
        status.textContent = spinErrors[error.message];
        return;
      }
      if (error) throw error;
      if (data?.items?.length !== count || !data.items.every(code => catalog.has(code) && Object.hasOwn(rarity, classifications[code]))) {
        throw new Error('Unexpected roulette result');
      }
      rememberSpin(null);
      if (Number.isSafeInteger(data.balance)) {
        state.balance = data.balance;
        control('balance').textContent = `${number.format(data.balance)} RC`;
      }
      const tiers = Object.keys(rarity);
      const prize = data.items.reduce((best, code) => tiers.indexOf(classifications[best]) < tiers.indexOf(classifications[code]) ? code : best);
      status.textContent = 'Колесо вращается…';
      skip.hidden = false;
      await machine.spinTo(prize);
      if (current !== session) return;
      awarded = true;
      showFeature(prize, classifications[prize], count === 1 ? 'Выпавший предмет' : 'Лучший предмет из 10');
      dialog.querySelector('h2').textContent = count === 1 ? 'Награда получена' : 'Получено 10 предметов';
      dialog.querySelector('[data-ruler-award-status]').textContent = count === 1
        ? 'Предмет уже в инвентаре SKYLON.' : 'Все предметы уже в инвентаре SKYLON.';
      result.classList.toggle('ruler-results-single', count === 1);
      result.innerHTML = data.items.map(code => itemCard(code, classifications[code], rarity[classifications[code]].title, 'eager')).join('');
      status.textContent = count === 1 ? `${catalog.get(prize).name} добавлен в инвентарь.` : 'Все 10 предметов добавлены в инвентарь.';
      if (isWheelVisible()) sound.finish(classifications[prize]);
      reveal();
    } catch {
      if (current === session) status.textContent = 'Связь прервалась. Нажмите «Проверить спин», чтобы снова получить результат.';
    } finally {
      if (current === session) {
        spinBusy = false;
        skip.hidden = true;
        showResults.hidden = !awarded;
        updateButtons();
        if (awarded) void load();
      }
    }
  }

  dialog.querySelector('[data-ruler-close]').onclick = dialog.querySelector('[data-ruler-done]').onclick = () => dialog.close();
  skip.onclick = machine.finish;
  showResults.onclick = reveal;
  dialog.addEventListener('close', () => {
    sound.stop();
    if (awarded && isWheelVisible()) showResults.focus({ preventScroll: true });
  });
  wheel.addEventListener('click', event => {
    const spinButton = event.target.closest('button[data-spin-count]');
    const pack = event.target.closest('button[data-rc-pack]');
    if (spinButton) void spin(Number(spinButton.dataset.spinCount));
    if (pack) void purchase(Number(pack.dataset.rcPack));
    if (event.target.closest('button[data-ruler="gold-pack"]')) void exchangeGold();
  });
  passControl('buy').onclick = () => void purchase(0);
  passControl('tasks').onclick = event => {
    const task = event.target.closest('button[data-task-page]');
    if (task) navigate(task.dataset.taskPage);
  };
  for (const page of [pass, wheel]) page.querySelector('[data-season-retry]').onclick = () => void load(page === pass);
  window.addEventListener('focus', () => {
    if (wheel.classList.contains('active') || pass.classList.contains('active')) void load(pass.classList.contains('active'));
  });
  function clear() {
    session++;
    request++;
    state = signature = pendingMemory = pendingGold = recentOrder = null;
    clearInterval(paymentTimer);
    spinBusy = buying = goldBusy = awarded = false;
    machine.reset();
    feature.hidden = skip.hidden = showResults.hidden = true;
    status.textContent = '';
    result.replaceChildren();
    if (dialog.open) dialog.close();
    sound.stop();
    for (const shop of [passControl, control]) {
      const link = shop('payment-link');
      link.hidden = true;
      link.removeAttribute('href');
      shop('payment-status').textContent = '';
    }
    control('balance').textContent = '— RC';
    control('catalog').replaceChildren();
    control('packs').replaceChildren();
    passControl('tasks').replaceChildren();
    passControl('rewards').replaceChildren();
    renderDates();
    passControl('xp').textContent = control('gold-status').textContent = '';
    passControl('level').textContent = 'Загрузка прогресса…';
    passControl('progress').value = 0;
    passControl('buy').textContent = 'Battle Pass+';
    inventory.hidden = true;
    inventory.querySelector('ul').replaceChildren();
    updateButtons();
  }
  return { load, clear };
}
