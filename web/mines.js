import { gameSoundOutput, gameSoundsEnabled, onGameSoundsChange } from './game-sound.js';

const size = 9;
const validBombCount = value=>Number.isInteger(value) && value>=1 && value<size;
const validStake = value=>Number.isInteger(value) && value>=10 && value<=1000;
const numbers = new Intl.NumberFormat('ru-RU',{maximumFractionDigits:2});
const money = amount=>numbers.format(amount)+' G';
const odds = rate=>'×'+numbers.format(rate/100);
const errors = {
  mines_input:'Ставка от 10 до 1 000 G. Выберите от 1 до 8 бомб.',
  mines_balance:'Недостаточно Gold для ставки.',
  mines_closed:'Новые раунды временно закрыты.',
  mines_empty:'Откройте хотя бы одну безопасную клетку.',
  mines_active:'У вас уже открыт раунд. Загружаем поле.',
  mines_round:'Раунд больше не доступен. Загружаем поле.',
  mines_replay:'Этот запрос уже обработан. Загружаем поле.',
  mines_forbidden:'Игра недоступна для этого аккаунта.'
};

function coefficient(bombs,opened) {
  if (!opened) return 100;
  let rate = 97.9;
  for (let i=0;i<opened;i++) rate *= (size-i)/(size-bombs-i);
  return Math.round(rate);
}
const payoutFor = (stake,rate)=>Math.floor(stake*rate/100);

function createDemo(stake,bombs) {
  const available=Array.from({length:size},(_,i)=>i);
  const hidden=Array.from({length:bombs},()=>available.splice(Math.floor(Math.random()*available.length),1)[0]);
  return {id:crypto.randomUUID(),stake,bomb_count:bombs,opened:[],hidden,status:'active',rate:100,payout:0,bombs:null,hit:null};
}

function demoTurn(round,action,cell) {
  if (action==='pick') {
    if (round.hidden.includes(cell)) {
      return {...round,status:'busted',hit:cell,bombs:round.hidden};
    }
    round = {...round,opened:[...round.opened,cell]};
    round.rate=coefficient(round.bomb_count,round.opened.length);
    if (round.opened.length<size-round.bomb_count) return round;
  }
  return {...round,status:'paid',bombs:round.hidden,payout:payoutFor(round.stake,round.rate)};
}

function setupSound(button) {
  let context, buffer, enabled = true;
  try { enabled=localStorage.getItem('skylon.mines-sound')!=='off'; } catch {}
  function update() {
    const available=gameSoundsEnabled();
    button.disabled = !available;
    button.title = available ? '' : 'Общий звук выключен в разделе «Игры»';
    button.setAttribute('aria-pressed',String(available && enabled));
    button.textContent = available && enabled ? 'Звук вкл.' : 'Звук выкл.';
  }
  function tone(audio,from,to,length,volume) {
    const start=audio.currentTime;
    const oscillator=audio.createOscillator(), gain=audio.createGain();
    oscillator.frequency.setValueAtTime(from,start);
    oscillator.frequency.exponentialRampToValueAtTime(to,start+length);
    gain.gain.setValueAtTime(.001,start);
    gain.gain.exponentialRampToValueAtTime(volume,start+.007);
    gain.gain.exponentialRampToValueAtTime(.001,start+length);
    oscillator.connect(gain).connect(gameSoundOutput(audio));
    oscillator.onended = () => { oscillator.disconnect(); gain.disconnect(); };
    oscillator.start(start);
    oscillator.stop(start+length);
  }
  function boom(audio) {
    tone(audio,94,30,.43,.22);
    if (!buffer) {
      buffer=audio.createBuffer(1,Math.floor(audio.sampleRate*.46),audio.sampleRate);
      const samples=buffer.getChannelData(0);
      for (let i=0;i<samples.length;i++) samples[i]=(Math.random()*2-1)*(1-i/samples.length)**2;
    }
    const source=audio.createBufferSource(), lowpass=audio.createBiquadFilter(), gain=audio.createGain();
    source.buffer=buffer;
    lowpass.type='lowpass';
    lowpass.frequency.setValueAtTime(930,audio.currentTime);
    lowpass.frequency.exponentialRampToValueAtTime(94,audio.currentTime+.36);
    gain.gain.value=.29;
    source.connect(lowpass).connect(gain).connect(gameSoundOutput(audio));
    source.onended = () => { source.disconnect(); lowpass.disconnect(); gain.disconnect(); };
    source.start();
  }
  function play(kind) {
    if (!enabled || !gameSoundsEnabled() || document.hidden) return;
    const Audio = window.AudioContext || window.webkitAudioContext;
    if (!Audio) return;
    try {
      context ??= new Audio();
      void context.resume().then(()=>{
        if (!enabled || !gameSoundsEnabled() || document.hidden) return;
        if (kind==='boom') boom(context);
        else tone(context,520,285,.065,.09);
      }).catch(()=>{});
    } catch {}
  }
  button.addEventListener('click',()=>{
    enabled=!enabled;
    try { localStorage.setItem('skylon.mines-sound',enabled?'on':'off'); } catch {}
    update();
    if (enabled) play('tap');
  });
  onGameSoundsChange(update);
  update();
  return play;
}

const messages = round=>{
  if (!round) return 'Выберите число бомб и начните раунд.';
  if (round.status==='busted') return `БУМ! Ставка ${money(round.stake)} проиграна.`;
  if (round.status==='paid') return `Выплата ${money(round.payout)} при коэффициенте ${odds(round.rate)}.`;
  if (round.opened.length) return 'Откройте ещё клетку или заберите выплату.';
  return 'Выберите клетку.';
};

export function setupMines(root,client,{user,updateBalance}) {
  const sound = setupSound(root.querySelector('[data-mines-sound]'));
  const tiles = [...root.querySelectorAll('[data-mines-cell]')];
  const choices = [...root.querySelectorAll('[data-mines-count]')];
  const stakeInput = root.querySelector('[data-mines-stake]');
  const startButton = root.querySelector('[data-mines-start]');
  const cashButton = root.querySelector('[data-mines-cash]');
  const wallet = root.querySelector('[data-mines-wallet]');
  const rateLabel = root.querySelector('[data-mines-rate]');
  const rateTitle = root.querySelector('[data-mines-rate-title]');
  const payoutLabel = root.querySelector('[data-mines-payout]');
  const safeLabel = root.querySelector('[data-mines-safe]');
  const ladder = root.querySelector('.mines-ladder');
  const status = root.querySelector('[data-mines-status]');
  const notice = root.querySelector('[data-mines-notice]');
  const keyFor = id=>`skylon.mines.${id}`;
  let mode, enabled = false, round, pending, selected = 1, busy = false, session = 0;

  function render() {
    const active = round?.status==='active';
    const locked = !mode || busy || active || !!pending || !['demo','live'].includes(mode);
    const bombs = active ? round.bomb_count : selected;
    const opened = round?.opened ?? [];
    const amount = active ? round.stake : Number(stakeInput.value);
    const safeCells = size-bombs;
    safeLabel.textContent = active ? `${safeCells-opened.length} из ${safeCells}` : String(safeCells);
    choices.forEach(button=>{
      button.disabled = locked;
      button.setAttribute('aria-pressed',String(Number(button.dataset.minesCount)===bombs));
    });
    stakeInput.disabled = locked;
    const first = active ? Math.min(opened.length+1,safeCells) : 1;
    const next = Array.from({length:safeCells-first+1},(_,i)=>first+i);
    ladder.replaceChildren(...next.map(hit=>{
      const item=document.createElement('span');
      item.innerHTML = `<small>Открыто ${hit}</small><strong>${odds(coefficient(bombs,hit))}</strong>`;
      return item;
    }));

    for (const [i,tile] of tiles.entries()) {
      const match = opened.includes(i) ? 'safe' : round?.hit===i ? 'hit' : round?.bombs?.includes(i) ? 'bomb' : '';
      tile.dataset.result = match;
      const label = {safe:'безопасно',hit:'взрыв',bomb:'бомба'};
      tile.setAttribute('aria-label',`Клетка ${i+1}${match ? ' · '+label[match] : ''}`);
      tile.disabled = busy || !active || opened.includes(i);
    }
    rateTitle.textContent = round ? 'Коэффициент' : 'Первая клетка';
    rateLabel.textContent = odds(round?.rate ?? coefficient(selected,1));
    const gain = active && opened.length ? payoutFor(amount,round.rate) : round?.payout ?? 0;
    payoutLabel.textContent = money(gain);
    cashButton.hidden = !active;
    cashButton.disabled = busy || !opened.length;
    cashButton.textContent = opened.length ? `Забрать ${money(gain)}` : 'Забрать';
    startButton.hidden = !!active;
    startButton.disabled = busy || !mode || (mode==='live' && !enabled && !pending);
    startButton.textContent = busy ? 'Загрузка…' : mode==='retry'?'Обновить игру':pending?'Проверить ставку':
      mode==='demo'?'Демо-раунд':'Начать раунд';
  }

  function apply(data) {
    enabled = data.enabled===true;
    round = data.round;
    if (round) {
      selected=round.bomb_count;
      stakeInput.value=String(round.stake);
    }
    const amount=Number(data.balance);
    if(data.balance!=null && Number.isSafeInteger(amount) && amount>=0) {
      wallet.textContent=money(amount);
      updateBalance(amount);
    }
    notice.textContent=enabled ? '' : errors.mines_closed;
    status.textContent=messages(round);
  }

  function clearPending(id) {
    pending = null;
    try { sessionStorage.removeItem(keyFor(id)); } catch {}
  }

  async function load() {
    const id=user()?.id, token=session;
    if (!id || busy) return;
    busy=true;
    render();
    try {
      const {data,error}=await client.rpc('skylon_play_mines',{p_action:'state'});
      if (session!==token || user()?.id!==id) return;
      if (error?.code==='PGRST202') {
        if (mode!=='demo') round=null;
        pending=null;
        mode='demo';
        wallet.textContent='Демо';
        notice.textContent='Демо использует условные ставки. Игра за Gold появится после обновления сервера.';
        status.textContent=messages(round);
        return;
      }
      if (error || typeof data?.enabled!=='boolean') {
        if (mode==='demo') round=null;
        mode='retry';
        status.textContent=errors[error?.message] || 'Не удалось загрузить игру.';
        return;
      }
      mode='live';
      try {
        const saved=JSON.parse(sessionStorage.getItem(keyFor(id)));
        if (typeof saved?.id==='string' && validStake(saved.stake) && validBombCount(saved.bombs)) pending=saved;
      } catch {}
      if (data.round?.id===pending?.id || data.round?.status==='active') clearPending(id);
      apply(data);
    } catch {
      if (session===token) {
        mode='retry';
        status.textContent='Не удалось загрузить игру.';
      }
    } finally { if (session===token) { busy=false; render(); } }
  }

  async function turn(action,cell=null) {
    if (busy) return;
    const id=user()?.id, token=session, demo=mode==='demo';
    const amount=pending?.stake ?? Number(stakeInput.value);
    const bombs=pending?.bombs ?? selected;
    if (!id || !mode) return;
    if (action==='start' && mode==='retry') { void load(); return; }
    if (action==='start' && (round?.status==='active' || (!enabled && !demo && !pending))) return;
    if (action==='start' && !validStake(amount)) { status.textContent=errors.mines_input; return; }
    if (action!=='start' && round?.status!=='active') return;
    if ((action==='pick' && round.opened.includes(cell)) || (action==='cash' && !round.opened.length)) return;
    sound('tap');

    if (demo) {
      round=action==='start'?createDemo(amount,bombs):demoTurn(round,action,cell);
      status.textContent=messages(round);
      if (round.status==='busted') sound('boom');
      render();
      return;
    }

    busy=true;
    render();
    let reload = false;
    try {
      if (action==='start') {
        pending ??= {id:crypto.randomUUID(),stake:amount,bombs};
        try { sessionStorage.setItem(keyFor(id),JSON.stringify(pending)); } catch {}
      }
      const {data,error}=await client.rpc('skylon_play_mines',{
        p_action:action,p_round:action==='start'?pending.id:round.id,
        p_stake:action==='start'?amount:null,p_bombs:action==='start'?bombs:null,p_cell:cell
      });
      if (session!==token || user()?.id!==id) return;
      if (error) {
        if (errors[error.message] || error.code==='PGRST202') clearPending(id);
        reload=['mines_active','mines_round','mines_replay'].includes(error.message) || error.code==='PGRST202';
        status.textContent=errors[error.message] || 'Нет ответа сервера. Повторите запрос.';
        return;
      }
      if (!data?.round) {
        status.textContent='Нет результата раунда. Повторите запрос.';
        return;
      }
      clearPending(id);
      apply(data);
      if (round.status==='busted' && action==='pick' && root.classList.contains('active')) sound('boom');
    } catch {
      if (session===token) status.textContent='Нет ответа сервера. Повторите запрос.';
    } finally {
      if (session===token) { busy=false; render(); if (reload) void load(); }
    }
  }

  for (const button of choices) button.addEventListener('click',()=>{
    sound('tap');
    selected=Number(button.dataset.minesCount);
    round=null;
    status.textContent=messages(round);
    render();
  });
  for (const tile of tiles) tile.addEventListener('click',()=>void turn('pick',Number(tile.dataset.minesCell)));
  startButton.addEventListener('click',()=>void turn('start'));
  cashButton.addEventListener('click',()=>void turn('cash'));
  function clear() {
    session++;
    mode=round=pending=null;
    busy=enabled=false;
    wallet.textContent='—';
    status.textContent=notice.textContent='';
    selected=1;
    stakeInput.value='20';
    render();
  }
  render();
  return {load,clear};
}
