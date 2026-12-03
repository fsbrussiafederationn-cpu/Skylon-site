import { playGameCue, startGameCue } from './game-sound.js';

const outcomes = {
  void: {name:'Пустота', mark:'⊘', halves:0, chance:70, cue:'rock'},
  quartz: {name:'Кварц', mark:'◇', halves:1, chance:23},
  amber: {name:'Янтарь', mark:'◆', halves:3, chance:6},
  nova: {name:'Нова', mark:'✦', halves:7, chance:1}
};
const stakes = [10,20,50,100,200];
const format = new Intl.NumberFormat('ru-RU',{maximumFractionDigits:2});
const gold = value=>format.format(value)+' G';
const multiplier = halves=>format.format(halves/2)+'×';
const errors = {
  drop_balance:'Недостаточно Gold для этой ставки.',
  drop_closed:'Разлом временно закрыт.',
  drop_forbidden:'Игра недоступна для этого аккаунта.',
  drop_invalid:'Проверьте размер ставки.',
  drop_operation_used:'Этот запрос уже обработан.',
  drop_wait:'Подождите секунду перед следующим спуском.'
};
const message = error=>errors[error?.message] || errors[error?.code];
const validStake = value=>stakes.includes(value);
const validRound = round=>validStake(round?.stake) && Array.isArray(round.drops) && round.drops.length===4 &&
  round.drops.every(drop=>Number.isInteger(drop?.shaft) && drop.shaft>=0 && drop.shaft<4 && Object.hasOwn(outcomes,drop.kind)) &&
  round.halves===round.drops.reduce((sum,drop)=>sum+outcomes[drop.kind].halves,0) &&
  round.payout===round.stake*round.halves/2;

function demoRound(stake) {
  const values = crypto.getRandomValues(new Uint16Array(8));
  const drops = Array.from({length:4},(_,i)=>{
    const roll = values[i*2]/65536*100;
    const kind = roll<70?'void':roll<93?'quartz':roll<99?'amber':'nova';
    return {shaft:values[i*2+1]%4,kind};
  });
  const halves = drops.reduce((sum,drop)=>sum+outcomes[drop.kind].halves,0);
  return {stake,drops,halves,payout:stake*halves/2};
}

export function setupCrystalDrop(root,client,{user,updateBalance}) {
  const stage = root.querySelector('.drop-stage');
  const grid = root.querySelector('.drop-shafts');
  const ledger = root.querySelector('.drop-ledger');
  const progress = root.querySelector('.drop-progress progress');
  const impulseCount = root.querySelector('[data-drop-count]');
  const status = root.querySelector('[data-drop-status]');
  const notice = root.querySelector('[data-drop-notice]');
  const balance = root.querySelector('[data-drop-balance]');
  const rate = root.querySelector('[data-drop-rate]');
  const payout = root.querySelector('[data-drop-payout]');
  const select = root.querySelector('[data-drop-stake]');
  const button = root.querySelector('[data-drop-play]');
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');
  let mode, busy = false, pending, probe, animation, session = 0, request = 0, stake = 10;
  let spent = [0,0,0,0], halves = 0;

  select.replaceChildren(...stakes.map(n=>new Option(gold(n),n)));
  root.querySelector('.drop-odds').innerHTML = Object.entries(outcomes).map(([kind,item])=>
    `<tr data-find="${kind}"><th scope="row"><i aria-hidden="true">${item.mark}</i> ${item.name}</th>
      <td>${item.chance}%</td><td>${multiplier(item.halves)}</td></tr>`).join('');

  function renderControls() {
    select.disabled = busy || !!pending || !['live','demo'].includes(mode);
    button.disabled = busy || !mode || (mode==='closed' && !pending);
    button.textContent = busy ? 'Идёт спуск…' : pending ? 'Проверить раунд' :
      mode==='live' ? `Запустить за ${gold(stake)}` : mode==='demo' ? 'Демо-раунд' :
      mode==='retry' ? 'Обновить игру' : 'Запустить';
  }

  function applyBalance(value) {
    const amount = Number(value);
    if (value==null || !Number.isSafeInteger(amount) || amount<0) return;
    balance.textContent = gold(amount);
    updateBalance(amount);
  }

  function showProgress(count) {
    progress.value = count;
    impulseCount.textContent = `${count} / ${progress.max}`;
  }

  function resetBoard() {
    spent = [0,0,0,0];
    halves = 0;
    for (const cell of grid.querySelectorAll('.drop-cell')) {
      delete cell.dataset.find;
      cell.textContent = '';
    }
    for (const [i,slot] of [...ledger.children].entries()) {
      delete slot.dataset.find;
      slot.firstElementChild.textContent = `Импульс ${i+1}`;
      slot.lastElementChild.textContent = '—';
    }
    showProgress(0);
    delete status.dataset.result;
    rate.textContent = multiplier(0);
    payout.textContent = gold(0);
  }

  function reveal(drop,index) {
    const item = outcomes[drop.kind];
    const cell = grid.children[drop.shaft].children[spent[drop.shaft]++];
    cell.dataset.find = drop.kind;
    cell.textContent = item.mark;
    const slot = ledger.children[index];
    slot.dataset.find = drop.kind;
    slot.firstElementChild.textContent = item.name;
    slot.lastElementChild.textContent = multiplier(item.halves);
    showProgress(index+1);
    return item.halves;
  }

  function renderOutcome(round, demo) {
    rate.textContent = multiplier(round.halves);
    payout.textContent = gold(round.payout);
    const prefix = demo ? 'Демо. ' : '';
    const delta = round.payout-round.stake;
    status.dataset.result = delta>0 ? 'gain' : delta<0 ? 'loss' : 'even';
    status.textContent = round.payout ? `${prefix}Ставка ${gold(round.stake)} · выплата ${gold(round.payout)} · итог ${delta>0?'+':''}${gold(delta)}.` :
      `${prefix}Пустая порода. Ставка ${gold(round.stake)} проиграна.`;
  }

  async function dropProbe(drop) {
    if (reduce.matches || document.body.classList.contains('v11reduce') || !root.classList.contains('active')) return false;
    const target = grid.children[drop.shaft].children[spent[drop.shaft]].getBoundingClientRect();
    const area = stage.getBoundingClientRect();
    probe = document.createElement('span');
    probe.className = 'drop-probe';
    probe.setAttribute('aria-hidden','true');
    probe.style.left = `${target.left-area.left+target.width/2}px`;
    stage.append(probe);
    const end = Math.max(0,target.top-area.top+target.height/2-13);
    const flight = animation = probe.animate([
      {transform:'translate(-50%, -40px) perspective(120px) rotateY(-100deg) rotateZ(-20deg) scale(.66)',opacity:0},
      {transform:`translate(-50%, ${end*.42}px) perspective(120px) rotateY(44deg) rotateZ(9deg) scale(1.05)`,opacity:1,offset:.46},
      {transform:`translate(-50%, ${end}px) perspective(120px) rotateY(0deg) scale(.5)`,opacity:1}
    ],{duration:570,easing:'cubic-bezier(.36,.16,.63,1)'});
    try { await flight.finished; }
    catch { return false; }
    finally {
      if (animation===flight) { probe.remove(); probe = null; animation = null; }
    }
    return true;
  }

  function finish(oldRound) {
    resetBoard();
    oldRound.drops.forEach(reveal);
    renderOutcome(oldRound,false);
  }

  const pendingKey = id=>`skylon.crystal-drop.${id}`;
  function readPending(id) {
    try {
      const entry = JSON.parse(sessionStorage.getItem(pendingKey(id)));
      if (validStake(entry?.stake) && typeof entry.operation==='string') return entry;
    } catch {}
    return null;
  }

  async function load() {
    const id = user()?.id, token = ++request;
    if (!id || busy) return;
    mode = undefined;
    renderControls();
    const {data,error} = await client.rpc('skylon_crystal_drop_state');
    if (request!==token || user()?.id!==id || busy) return;
    pending = readPending(id);
    if (pending) select.value = String(stake=pending.stake);
    status.textContent = '';
    delete status.dataset.result;
    notice.textContent = '';
    if (error?.code==='PGRST202') {
      mode = 'demo';
      notice.textContent = 'Демо: условные ставки и выплаты. Игра за Gold появится после обновления сервера.';
      balance.textContent = 'Демо';
      pending = null;
    } else if (error || typeof data?.enabled!=='boolean') {
      mode = 'retry';
      notice.textContent = message(error) || 'Не удалось загрузить игру.';
    } else {
      mode = data.enabled?'live':'closed';
      applyBalance(data.balance);
      if (validRound(data.round)) finish(data.round);
      if (!data.enabled) notice.textContent = errors.drop_closed;
    }
    renderControls();
  }

  function clearPending(id) {
    pending = null;
    try { sessionStorage.removeItem(pendingKey(id)); } catch {}
  }

  async function play() {
    if (mode==='retry') { void load(); return; }
    const id = user()?.id, token = session, demo = mode==='demo';
    const amount = pending?.stake ?? stake;
    if (!id || !validStake(amount) || busy || (!demo && mode!=='live' && !pending)) return;
    busy = true;
    request++;
    renderControls();
    delete status.dataset.result;
    status.textContent = 'Готовим спуск…';
    startGameCue(root, 'descent');
    try {
      let round;
      if (demo) {
        round = demoRound(amount);
      } else {
        pending ??= {stake:amount,operation:crypto.randomUUID()};
        try { sessionStorage.setItem(pendingKey(id),JSON.stringify(pending)); } catch {}
        const {data,error} = await client.rpc('skylon_play_crystal_drop',{p_stake:pending.stake,p_operation:pending.operation});
        if (session!==token || user()?.id!==id) return;
        if (error) {
          const note = message(error);
          if (note || error.code==='PGRST202') clearPending(id);
          status.textContent = note || 'Результат не получен. Проверьте этот же раунд.';
          if (error.code==='PGRST202') { mode='retry'; notice.textContent='Обновите игру.'; }
          return;
        }
        if (!validRound(data?.round)) { status.textContent = 'Результат не получен. Проверьте этот же раунд.'; return; }
        round = data.round;
        clearPending(id);
        applyBalance(data.balance);
      }

      resetBoard();
      status.textContent = 'Четыре импульса спускаются в шахту…';
      for (const [i,drop] of round.drops.entries()) {
        const animated = await dropProbe(drop);
        if (session!==token || user()?.id!==id) return;
        halves+=reveal(drop,i);
        if (animated) playGameCue(root, outcomes[drop.kind].cue || drop.kind);
        rate.textContent = multiplier(halves);
        payout.textContent = gold(amount*halves/2);
      }
      renderOutcome(round,demo);
      playGameCue(root, round.payout>round.stake ? 'reward' : 'settled');
    } catch {
      if (session===token) status.textContent = demo?'Не удалось запустить демо.':'Результат не получен. Проверьте этот же раунд.';
    } finally {
      if (session===token) { busy = false; renderControls(); }
    }
  }

  function clear() {
    session++;
    request++;
    animation?.cancel();
    animation = null;
    probe?.remove();
    probe = null;
    mode = undefined;
    busy = false;
    pending = null;
    status.textContent = '';
    notice.textContent = '';
    balance.textContent = '—';
    resetBoard();
    renderControls();
  }

  select.addEventListener('change',()=>{ stake=Number(select.value); renderControls(); });
  button.addEventListener('click',()=>void play());
  return {load,clear};
}
