import {
  circuitPorts, circuitSizes, dailySize, directions, hintCircuit, isAvailableCircuitDay, makeCircuit, moscowDay,
  recentDays, recordCircuit, restartCircuit, restoreProgress, traceCircuit, turnCircuit, undoCircuit
} from './light-circuit-core.js';
import { startGameCue } from './game-sound.js';

const namespace = 'skylon.light-circuit.v1';
const fallback = new Map();
const storage = {
  read(key) {
    if (fallback.has(key)) return fallback.get(key);
    try { return JSON.parse(localStorage.getItem(key)); } catch { return null; }
  },
  write(key,data) {
    try {
      localStorage.setItem(key,JSON.stringify(data));
      fallback.delete(key);
    } catch { fallback.set(key,data); }
  }
};
const dayLabel = new Intl.DateTimeFormat('ru-RU',{timeZone:'Europe/Moscow',day:'numeric',month:'long'});
const weekday = new Intl.DateTimeFormat('ru-RU',{timeZone:'Europe/Moscow',weekday:'short'});
const plural = new Intl.PluralRules('ru-RU');
const atNoon = day => new Date(day+'T12:00:00Z');
const moveLabel = value => value + ' ' + ({one:'ход',few:'хода'}[plural.select(value)] || 'ходов');
const hintLabel = value => value ? value + ' ' + ({one:'подсказка',few:'подсказки'}[plural.select(value)] || 'подсказок') : 'без подсказок';
const formatTime = milliseconds => {
  const seconds = Math.floor(milliseconds/1000);
  return `${Math.floor(seconds/60)}:${String(seconds%60).padStart(2,'0')}`;
};

function randomSeed() {
  const words = new Uint32Array(2);
  if (globalThis.crypto?.getRandomValues) crypto.getRandomValues(words);
  else {
    words[0] = Date.now();
    words[1] = Math.random() * 4294967296;
  }
  return Array.from(words,value => value.toString(16).padStart(8,'0')).join('');
}

function makeTile(index) {
  const button = document.createElement('button');
  button.type = 'button';
  button.className = 'circuit-tile';
  button.dataset.circuitTile = index;
  button.tabIndex = -1;
  const face = document.createElement('span');
  face.className = 'circuit-face';
  face.setAttribute('aria-hidden','true');
  const arms = directions.map(direction => {
    const arm = document.createElement('span');
    arm.className = 'circuit-arm circuit-'+direction.css;
    return arm;
  });
  const center = document.createElement('span');
  center.className = 'circuit-node';
  const pulse = document.createElement('span');
  pulse.className = 'circuit-pulse';
  face.append(...arms,center,pulse);
  button.append(face);
  return {button,face,arms,pulse};
}

function describeTile(index,size,ports,isSource,powered,leaks,fixed) {
  const row = Math.floor(index/size)+1;
  const column = index%size+1;
  const endpoints = directions.filter(direction => ports & direction.bit).map(direction => direction.name).join(', ');
  const charge = isSource ? 'Источник.' : powered ? 'Плитка запитана.' : 'Плитка без питания.';
  return `${charge} Ряд ${row}, столбец ${column}. Контакты ${endpoints}.${leaks ? ' Есть разрыв.' : ''}${
    fixed ? '' : ' Повернуть.'}`;
}

function renderDays(panel,days,completed,selected) {
  if (panel.dataset.today!==days[0]) {
    panel.replaceChildren(...days.map(day => {
      const button = document.createElement('button');
      button.type = 'button';
      button.dataset.circuitDay = day;
      const name = document.createElement('span');
      name.textContent = weekday.format(atNoon(day)).replace('.','');
      const number = document.createElement('strong');
      number.textContent = Number(day.slice(-2));
      button.append(name,number);
      return button;
    }));
    panel.dataset.today = days[0];
  }
  for (const button of panel.children) {
    const day = button.dataset.circuitDay;
    const complete = completed.has(day);
    button.dataset.complete = complete;
    button.dataset.today = day===days[0];
    if (selected) button.setAttribute('aria-pressed',String(day===selected));
    button.setAttribute('aria-label',dayLabel.format(atNoon(day))+(complete ? ', задача решена' : ''));
  }
}

export function setupLightCircuit({root,portal,homeStatus,lobby,openDay,copyText}) {
  const find = name => root.querySelector('[data-circuit-'+name+']');
  const board = find('board'), actionStatus = find('status'), daysPanel = find('days');
  const clockDisplay = find('time'), meter = find('meter'), power = find('power');
  const moves = find('moves'), hints = find('hints'), best = find('best');
  const outcome = find('result'), outcomeText = find('result-details');
  const modeButtons = [...root.querySelectorAll('[data-circuit-mode]')];
  const sizes = [...root.querySelectorAll('[data-circuit-size]')];
  const context = [...root.querySelectorAll('[data-circuit-context]')];
  const week = find('week');
  const buttons = Object.fromEntries([...root.querySelectorAll('[data-circuit-action]')]
    .map(button => [button.dataset.circuitAction,button]));
  const previewDate = portal.querySelector('[data-circuit-preview-date]');
  const previewStatus = portal.querySelector('[data-circuit-preview-status]');
  const lobbyDays = lobby.querySelector('.circuit-days');
  const lobbyCount = lobby.querySelector('[data-circuit-week-total]');
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');

  let owner, previewUser, active = false, match, mode = 'daily', size = dailySize, direction = 1, today, selectedDay;
  let cells = [], focusedTile = 0, clockStart = null, ticker = null;

  const keyOf = (user,kind,selector) => `${namespace}:${user}:${kind}:${selector}`;
  const preferencesKey = () => keyOf(owner,'settings','main');
  const storedDaily = (user,day) => storage.read(keyOf(user,'daily',day));
  const attemptStarted = progress => Boolean(progress?.moves || progress?.elapsed || progress?.restart);
  const completedDays = (user,days) => new Set(days.filter(day => Boolean(storedDaily(user,day)?.best)));
  const progressLabel = (days,completed) => `${completed.size} / ${days.length} решено`;
  const allowMotion = () => !reduce.matches && !document.body.classList.contains('v11reduce');
  const usedMilliseconds = () => (match?.progress.elapsed ?? 0) +
    (clockStart === null ? 0 : Math.max(0,Math.floor(performance.now()-clockStart)));

  function updatePreview(user) {
    previewUser = user;
    const day = moscowDay();
    const saved = user ? storedDaily(user,day) : null;
    previewDate.dateTime = day;
    previewDate.textContent = dayLabel.format(atNoon(day));
    previewStatus.textContent = saved?.best ? 'Задача решена' : attemptStarted(saved) ? 'Продолжить задачу' : 'Открыть головоломку';
    homeStatus.textContent = saved?.best ? 'Задача дня решена' : attemptStarted(saved) ? 'Продолжить задачу дня' : 'Новая головоломка каждый день';
    const days = recentDays(day);
    const completed = user ? completedDays(user,days) : new Set();
    lobby.hidden = !attemptStarted(saved) && completed.size===0;
    if (!lobby.hidden) {
      renderDays(lobbyDays,days,completed);
      lobbyCount.textContent = progressLabel(days,completed);
    }
  }

  portal.addEventListener('click',() => openDay(moscowDay()));
  homeStatus.closest('button').addEventListener('click',() => openDay(moscowDay()));
  lobbyDays.addEventListener('click',event => {
    const day = event.target.closest('button')?.dataset.circuitDay;
    if (day) openDay(day);
  });

  function tick() {
    clockDisplay.textContent = formatTime(match ? usedMilliseconds() : 0);
  }

  function freezeClock() {
    if (clockStart === null) return false;
    match.progress.elapsed = usedMilliseconds();
    clockStart = null;
    clearInterval(ticker);
    ticker = null;
    tick();
    return true;
  }

  function startClock() {
    if (!active || document.hidden || !match || match.route.complete || clockStart !== null ||
        (match.progress.moves === 0 && match.progress.elapsed === 0)) return;
    clockStart = performance.now();
    ticker = setInterval(tick,250);
  }

  function save() {
    const stamp = randomSeed();
    match.stamp = stamp;
    storage.write(match.key,{...match.progress,elapsed:usedMilliseconds(),stamp,seed:match.puzzle.seed});
    if (mode === 'daily') updatePreview(owner);
  }

  function savePreferences() {
    storage.write(preferencesKey(),{mode,size,direction});
  }

  function chooseRecord(selector,saved) {
    const daily = mode === 'daily';
    const key = keyOf(owner,mode,selector);
    const seed = daily ? 'day:'+selector : /^[0-9a-f]{16}$/.test(saved?.seed) ? saved.seed : randomSeed();
    const puzzle = makeCircuit(daily ? dailySize : selector,seed);
    match = {key,puzzle,progress:restoreProgress(puzzle,saved),stamp:saved?.stamp??null};
    recalculate();
  }

  function recalculate() {
    match.ports = circuitPorts(match.puzzle,match.progress.turns);
    match.route = traceCircuit(match.puzzle,match.ports);
  }

  function setFocus(index) {
    if (cells[focusedTile]) cells[focusedTile].button.tabIndex = -1;
    focusedTile = index;
    if (cells[index]) cells[index].button.tabIndex = 0;
  }

  function rebuildBoard(index = 0) {
    const {size:gridSize,initial} = match.puzzle;
    cells = initial.map((_,tile) => makeTile(tile));
    board.replaceChildren(...cells.map(tile => tile.button));
    board.style.setProperty('--circuit-columns',gridSize);
    setFocus(Math.min(index,cells.length-1));
  }

  function renderCalendar() {
    const days = recentDays(today);
    const completed = completedDays(owner,days);
    renderDays(daysPanel,days,completed,selectedDay);
    week.textContent = progressLabel(days,completed);
  }

  function renderMode() {
    for (const button of modeButtons) button.setAttribute('aria-pressed',String(mode===button.dataset.circuitMode));
    for (const button of sizes) button.setAttribute('aria-pressed',String(size===Number(button.dataset.circuitSize)));
    for (const panel of context) panel.hidden = panel.dataset.circuitContext !== mode;
    if (mode === 'daily') {
      find('day-title').textContent = selectedDay===today ? 'Сегодня' : 'Задача из архива';
      find('date').dateTime = selectedDay;
      find('date').textContent = dayLabel.format(atNoon(selectedDay));
      renderCalendar();
    }
  }

  function render() {
    const {puzzle,progress,ports,route} = match;
    const {size:gridSize,source} = puzzle;
    board.dataset.complete = route.complete;
    find('board-title').textContent = `Поле ${gridSize} × ${gridSize}`;
    power.textContent = `${route.powered.size} / ${cells.length} запитано`;
    meter.max = cells.length;
    meter.value = route.powered.size;
    for (const [index,tile] of cells.entries()) {
      const isSource = index===source;
      const powered = route.powered.has(index);
      const fixed = isSource || route.complete || ports[index]===15;
      tile.button.dataset.source = isSource;
      tile.button.dataset.powered = powered;
      tile.button.setAttribute('aria-disabled',String(fixed));
      tile.button.setAttribute('aria-label',describeTile(index,gridSize,ports[index],isSource,powered,route.leaks[index],fixed));
      for (const [i,arm] of tile.arms.entries()) {
        arm.hidden = !(ports[index] & directions[i].bit);
        arm.dataset.break = Boolean(route.leaks[index] & directions[i].bit);
      }
    }
    moves.textContent = progress.moves;
    hints.textContent = progress.hints;
    best.hidden = !progress.best;
    best.textContent = progress.best ?
      `Рекорд · ${moveLabel(progress.best.moves)} · ${formatTime(progress.best.elapsed)} · ${hintLabel(progress.best.hints)}` : '';
    buttons.direction.setAttribute('aria-pressed',String(direction===-1));
    buttons.direction.querySelector('span').textContent = direction===-1 ? '↺' : '↻';
    buttons.undo.disabled = !progress.past.length && !progress.restart;
    buttons.undo.title = progress.restart ? 'Вернуть попытку' : 'Отменить ход';
    buttons.undo.querySelector('[data-circuit-undo-label]').textContent = progress.restart ? 'Вернуть попытку' : 'Отменить';
    buttons.hint.disabled = route.complete;
    buttons.reset.disabled = progress.moves===0 && progress.elapsed===0 && clockStart===null;
    outcome.hidden = !route.complete;
    outcomeText.textContent = route.complete ?
      `${moveLabel(progress.moves)} · ${formatTime(progress.elapsed)} · ${hintLabel(progress.hints)}` : '';
    buttons['result-share'].hidden = mode!=='daily';
    if (mode === 'daily') renderCalendar();
    tick();
  }

  function synchronize(announce = false) {
    if (!match) return false;
    const stored = storage.read(match.key);
    if ((stored?.stamp??null) === match.stamp) return false;
    freezeClock();
    chooseRecord(mode==='daily' ? selectedDay : size,stored);
    if (active) {
      render();
      startClock();
      if (announce) actionStatus.textContent = 'Прогресс обновился из другой вкладки.';
    }
    return true;
  }

  function pauseAndSave() {
    if (freezeClock() && !synchronize()) save();
  }

  function openMatch({freshPractice = false} = {}) {
    actionStatus.textContent = '';
    const daily = mode==='daily';
    const selector = daily ? selectedDay : size;
    const key = keyOf(owner,mode,selector);
    const saved = storage.read(key);
    chooseRecord(selector,!daily && freshPractice ? {best:saved?.best} : saved);
    rebuildBoard();
    if (!daily && (!match.stamp || freshPractice)) save();
    renderMode();
    render();
    startClock();
  }

  function enter(user,requestedDay = null) {
    if (!user) return;
    const currentDay = moscowDay();
    if (owner !== user) {
      leave();
      owner = user;
      match = null;
      const preferences = storage.read(preferencesKey());
      mode = preferences?.mode==='practice' ? 'practice' : 'daily';
      size = circuitSizes.includes(preferences?.size) ? preferences.size : dailySize;
      direction = preferences?.direction===-1 ? -1 : 1;
      selectedDay = currentDay;
    } else if (today!==currentDay && (selectedDay===today || selectedDay>currentDay)) {
      selectedDay = currentDay;
    }
    today = currentDay;
    if (isAvailableCircuitDay(requestedDay,today)) {
      pauseAndSave();
      mode = 'daily';
      selectedDay = requestedDay;
    }
    active = true;
    const selector = mode==='daily' ? selectedDay : size;
    if (match?.key !== keyOf(owner,mode,selector)) openMatch();
    else {
      synchronize();
      renderMode();
      render();
      startClock();
    }
  }

  function leave() {
    if (!active) return;
    active = false;
    setFocusMode(false);
    pauseAndSave();
  }

  function clear() {
    leave();
    match = null;
    owner = null;
    cells = [];
    board.replaceChildren();
    updatePreview(null);
  }

  function animateTurn(index,steps,previousPowered) {
    if (!allowMotion()) return;
    const face = cells[index].face;
    if (typeof face.animate !== 'function') return;
    for (const animation of face.getAnimations()) animation.cancel();
    face.animate([{transform:`rotate(${-90 * steps}deg) scale(.91)`},{transform:'rotate(0) scale(1)'}],
      {duration:190,easing:'cubic-bezier(.18,.83,.3,1)'});
    const {powered,distance} = match.route;
    const gained = [...powered].filter(tile => !previousPowered.has(tile));
    if (!gained.length) return;
    const first = Math.min(...gained.map(tile => distance[tile]));
    for (const tile of gained) {
      const pulse = cells[tile].pulse;
      for (const animation of pulse.getAnimations()) animation.cancel();
      pulse.animate([{opacity:.85,transform:'translate(-50%, -50%) scale(.3)'},
        {opacity:0,transform:'translate(-50%, -50%) scale(1.25)'}],
      {duration:410,delay:Math.min(8,distance[tile]-first)*32,easing:'ease-out'});
    }
  }

  function settleMove(index,step,before,hinted = false) {
    // The timer starts with the first change, even for a one-move solution.
    startClock();
    recalculate();
    const complete = match.route.complete;
    if (complete) {
      freezeClock();
      recordCircuit(match.progress,match.progress.elapsed);
      actionStatus.textContent = 'Контур замкнут. Все плитки запитаны.';
    } else if (hinted) {
      const x = index % match.puzzle.size + 1, y = Math.floor(index/match.puzzle.size) + 1;
      actionStatus.textContent = `Подсказка повернула плитку в ряду ${y}, столбец ${x}.`;
    } else {
      actionStatus.textContent = before.size===match.route.powered.size ? '' : `Запитано ${match.route.powered.size} из ${cells.length}.`;
    }
    save();
    render();
    animateTurn(index,step,before);
    startGameCue(root,complete ? 'circuit-win' : hinted || match.route.powered.size>before.size ? 'circuit-power' : 'circuit-turn');
  }

  function turn(index,step) {
    if (synchronize(true) || match.route.complete || !turnCircuit(match.puzzle,match.progress,index,step)) return;
    settleMove(index,step,match.route.powered);
  }

  function useHint() {
    if (synchronize(true) || match.route.complete) return;
    const oldTurns = [...match.progress.turns];
    const index = hintCircuit(match.puzzle,match.progress);
    if (index===null) return;
    const step = (match.progress.turns[index]-oldTurns[index]) & 3;
    settleMove(index,step===3 ? -1 : step,match.route.powered,true);
  }

  function undo() {
    if (synchronize(true)) return;
    const last = match.progress.past.at(-1);
    const before = last ? match.progress.turns[last[0]] : 0;
    if (!undoCircuit(match.progress)) return;
    const previousPowered = match.route.powered;
    recalculate();
    actionStatus.textContent = last ? 'Последний ход отменён.' : 'Предыдущая попытка восстановлена.';
    save();
    render();
    if (last) {
      const step = (last[1]-before) & 3;
      animateTurn(last[0],step===3 ? -1 : step,previousPowered);
    }
    startClock();
    startGameCue(root,'circuit-turn');
  }

  function reset() {
    if (synchronize(true)) return;
    freezeClock();
    match.progress = restartCircuit(match.puzzle,match.progress);
    recalculate();
    save();
    render();
    actionStatus.textContent = 'Поле начато заново. Предыдущую попытку можно вернуть.';
  }

  function share(result) {
    const url = new URL('/',location.origin);
    url.searchParams.set('circuit',selectedDay);
    if (!result) { void copyText(url.href); return; }
    const progress = match.progress;
    void copyText(`Световой контур SKYLON · ${dayLabel.format(atNoon(selectedDay))}\n${moveLabel(progress.moves)} · ${formatTime(progress.elapsed)} · ${hintLabel(progress.hints)}\n${url.href}`);
  }

  async function downloadResult() {
    if (!match.route.complete) return;
    const finished = match;
    const daily = mode==='daily';
    const details = daily ? 'Задача дня · '+dayLabel.format(atNoon(selectedDay)) : `Тренировка · ${size} × ${size}`;
    const fileName = 'skylon-circuit-'+(daily ? selectedDay : `${size}x${size}`);
    const {moves:turns,elapsed,hints:usedHints} = match.progress;
    const button = buttons['result-card'];
    button.disabled = true;
    try {
      const {downloadCircuitResult} = await import('./light-circuit-result.js');
      await downloadCircuitResult({dayLabel:details,moves:turns,time:formatTime(elapsed),hints:usedHints,fileName});
      if (active && match===finished) actionStatus.textContent = 'Карточка результата скачивается.';
    } catch {
      if (active && match===finished) actionStatus.textContent = 'Не удалось сохранить карточку. Попробуйте ещё раз.';
    } finally { button.disabled = false; }
  }

  function setFocusMode(enabled) {
    root.dataset.circuitFocus = enabled;
    buttons.focus.setAttribute('aria-pressed',String(enabled));
  }

  root.addEventListener('click',event => {
    const button = event.target.closest('button');
    if (!button || !match || !active) return;
    const {circuitTile,circuitMode,circuitDay,circuitSize,circuitAction} = button.dataset;
    if (circuitTile!==undefined) {
      const index = Number(circuitTile);
      setFocus(index);
      turn(index,event.shiftKey ? -direction : direction);
    } else if (circuitMode && circuitMode!==mode) {
      pauseAndSave();
      mode = circuitMode;
      savePreferences();
      openMatch();
    } else if (circuitDay && circuitDay!==selectedDay && recentDays(today).includes(circuitDay)) {
      pauseAndSave();
      selectedDay = circuitDay;
      openMatch();
    } else if (circuitSize && Number(circuitSize)!==size && circuitSizes.includes(Number(circuitSize))) {
      pauseAndSave();
      size = Number(circuitSize);
      savePreferences();
      openMatch();
    } else if (circuitAction==='undo') undo();
    else if (circuitAction==='direction') {
      direction = -direction;
      savePreferences();
      render();
      actionStatus.textContent = direction===-1 ? 'Поворот против часовой стрелки.' : 'Поворот по часовой стрелке.';
    }
    else if (circuitAction==='hint') useHint();
    else if (circuitAction==='reset') reset();
    else if (circuitAction==='focus') setFocusMode(root.dataset.circuitFocus!=='true');
    else if (circuitAction==='share' || circuitAction==='result-share') share(circuitAction==='result-share');
    else if (circuitAction==='result-card') void downloadResult();
    else if (circuitAction==='new') {
      pauseAndSave();
      openMatch({freshPractice:true});
      actionStatus.textContent = 'Открыта новая схема.';
    }
  });

  board.addEventListener('focusin',event => {
    const index = event.target.dataset.circuitTile;
    if (index!==undefined) setFocus(Number(index));
  });
  board.addEventListener('keydown',event => {
    const tile = event.target.dataset.circuitTile;
    if (tile===undefined) return;
    if ((event.ctrlKey || event.metaKey) && event.code==='KeyZ' && !event.shiftKey && !event.altKey) {
      event.preventDefault();
      undo();
      return;
    }
    if (event.key==='Enter' && event.shiftKey) {
      event.preventDefault();
      turn(Number(tile),-direction);
      return;
    }
    const arrow = {ArrowUp:0,ArrowRight:1,ArrowDown:2,ArrowLeft:3}[event.key];
    if (arrow===undefined) return;
    event.preventDefault();
    const current = Number(tile), gridSize = match.puzzle.size, offset = directions[arrow];
    const x = current % gridSize + offset.dx;
    const y = Math.floor(current/gridSize) + offset.dy;
    if (x>=0 && y>=0 && x<gridSize && y<gridSize) cells[y*gridSize+x].button.focus();
  });
  document.addEventListener('visibilitychange',() => {
    if (!document.hidden && previewUser) updatePreview(previewUser);
    if (!active) return;
    if (document.hidden) pauseAndSave();
    else {
      enter(owner);
      startClock();
    }
  });
  window.addEventListener('pagehide',pauseAndSave);
  window.addEventListener('pageshow',() => { if (active) enter(owner); });
  window.addEventListener('storage',event => {
    if (event.key===match?.key || event.key===null) synchronize(active);
    if (previewUser && (event.key===null || event.key.startsWith(`${namespace}:${previewUser}:daily:`))) updatePreview(previewUser);
  });

  return {enter,leave,clear,updatePreview};
}
