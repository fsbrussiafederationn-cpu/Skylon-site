export const circuitSizes = [4, 5, 6];
export const dailySize = 5;
export const archiveLength = 7;

export const directions = [
  {bit:1, opposite:4, dx:0, dy:-1, name:'вверх', css:'north'},
  {bit:2, opposite:8, dx:1, dy:0, name:'вправо', css:'east'},
  {bit:4, opposite:1, dx:0, dy:1, name:'вниз', css:'south'},
  {bit:8, opposite:2, dx:-1, dy:0, name:'влево', css:'west'}
];

const dayFormat = new Intl.DateTimeFormat('en-GB', {
  timeZone:'Europe/Moscow', year:'numeric', month:'2-digit', day:'2-digit'
});
const undoLimit = 96;

export function moscowDay(date = new Date()) {
  const values = Object.fromEntries(dayFormat.formatToParts(date).map(({type,value}) => [type,value]));
  return `${values.year}-${values.month}-${values.day}`;
}

export function recentDays(today) {
  const midday = Date.parse(today+'T12:00:00Z');
  return Array.from({length:archiveLength}, (_, offset) =>
    new Date(midday-offset*86400000).toISOString().slice(0,10));
}

export function isAvailableCircuitDay(day,today) {
  if (typeof day !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(day) || day > today) return false;
  const date = new Date(day+'T12:00:00Z');
  return Number.isFinite(date.getTime()) && date.toISOString().slice(0,10) === day;
}

function seededRandom(seed) {
  let state = 2166136261;
  for (const letter of seed) state = Math.imul(state ^ letter.codePointAt(0), 16777619);
  return limit => {
    state = (state + 0x6d2b79f5) | 0;
    let value = Math.imul(state ^ (state >>> 15), 1 | state);
    value = (value + Math.imul(value ^ (value >>> 7), 61 | value)) ^ value;
    return Math.floor(((value ^ (value >>> 14)) >>> 0) / 4294967296 * limit);
  };
}

function neighbor(index, size, {dx,dy}) {
  const x = index % size + dx;
  const y = Math.floor(index / size) + dy;
  return x < 0 || y < 0 || x >= size || y >= size ? -1 : y * size + x;
}

export function rotatePorts(mask, steps = 1) {
  const offset = steps & 3;
  return ((mask << offset) | (mask >>> (4-offset))) & 15;
}

export function makeCircuit(size, seed) {
  if (!circuitSizes.includes(size)) throw new RangeError('Unsupported circuit size');
  const select = seededRandom(seed);
  const count = size * size;
  const center = Math.floor((size-1)/2);
  const source = center * size + center;
  const solved = Array(count).fill(0);
  const order = [source];
  const visited = new Set(order);
  const frontier = [];

  function addEdges(index) {
    for (const direction of directions) {
      const next = neighbor(index,size,direction);
      if (next !== -1 && !visited.has(next)) frontier.push({index,next,direction});
    }
  }

  addEdges(source);
  // Add each tile to the powered tree once, so every generated board is solvable.
  while (order.length < count) {
    const pick = select(frontier.length);
    const edge = frontier[pick];
    frontier[pick] = frontier.at(-1);
    frontier.pop();
    const {index,next,direction} = edge;
    if (visited.has(next)) continue;
    solved[index] |= direction.bit;
    solved[next] |= direction.opposite;
    visited.add(next);
    order.push(next);
    addEdges(next);
  }

  const initial = solved.map((ports, index) => {
    if (index === source) return ports;
    const variants = [...new Set([0,1,2,3].map(step => rotatePorts(ports,step)))];
    return variants[select(variants.length)];
  });
  const circuit = {size,seed,source,solved,initial,order};
  if (traceCircuit(circuit,initial).complete) {
    const first = order.find(index => index !== source && rotatePorts(initial[index]) !== initial[index]);
    initial[first] = rotatePorts(initial[first]);
  }
  return circuit;
}

export function circuitPorts(circuit, turns) {
  return circuit.initial.map((ports,index) => rotatePorts(ports,turns[index]));
}

export function traceCircuit({size,source}, ports) {
  const powered = new Set([source]);
  const leaks = Array(ports.length).fill(0);
  const distance = Array(ports.length).fill(-1);
  distance[source] = 0;
  let broken = false;
  // Set iteration includes tiles reached later in this walk.
  for (const index of powered) {
    for (const direction of directions) {
      if (!(ports[index] & direction.bit)) continue;
      const next = neighbor(index,size,direction);
      if (next >= 0 && (ports[next] & direction.opposite)) {
        if (!powered.has(next)) {
          powered.add(next);
          distance[next] = distance[index]+1;
        }
      } else {
        leaks[index] |= direction.bit;
        broken = true;
      }
    }
  }
  return {powered,leaks,distance,complete:powered.size === ports.length && !broken};
}

const isTurn = value => Number.isInteger(value) && value >= 0 && value <= 3;
const isCounter = value => Number.isSafeInteger(value) && value >= 0;
const isRecord = value => isCounter(value?.moves) && isCounter(value.hints) &&
  value.hints <= value.moves && isCounter(value.elapsed);

function restoreAttempt(circuit,data) {
  const {source,initial} = circuit;
  const valid = Array.isArray(data?.turns) && data.turns.length === initial.length &&
    data.turns[source] === 0 && data.turns.every(isTurn);
  const moves = valid && isCounter(data.moves) ? data.moves : 0;
  const hints = valid && isCounter(data.hints) && data.hints <= moves ? data.hints : 0;
  const turns = valid ? [...data.turns] : Array(initial.length).fill(0);
  const past = valid && Array.isArray(data.past) ? data.past.slice(-undoLimit) : [];
  const validPast = past.length <= moves && past.every(step =>
    Array.isArray(step) && step.length === 3 && Number.isInteger(step[0]) &&
    step[0] >= 0 && step[0] < initial.length && step[0] !== source &&
    isTurn(step[1]) && (step[2] === 0 || step[2] === 1)) &&
    past.reduce((counts, step) => counts+step[2],0) <= hints;
  return {
    turns,moves,hints,
    elapsed: valid && isCounter(data.elapsed) ? data.elapsed : 0,
    past: validPast ? past.map(step => [...step]) : []
  };
}

export function restoreProgress(circuit,data = {}) {
  const attempt = restoreAttempt(circuit,data);
  const restart = data?.restart && attempt.moves===0 && attempt.turns.every(turn => turn===0)
    ? restoreAttempt(circuit,data.restart) : null;
  return {
    ...attempt,
    restart: restart?.moves || restart?.elapsed ? restart : null,
    best: isRecord(data?.best) ? {moves:data.best.moves,hints:data.best.hints,elapsed:data.best.elapsed} : null
  };
}

export function restartCircuit(circuit,progress) {
  return restoreProgress(circuit,{best:progress.best,restart:progress});
}

export function turnCircuit(circuit, progress, index, step = 1) {
  if (!Number.isInteger(index) || index < 0 || index >= circuit.initial.length ||
      index === circuit.source) return false;
  const before = progress.turns[index];
  const after = (before+step) & 3;
  const base = circuit.initial[index];
  if (rotatePorts(base,before) === rotatePorts(base,after)) return false;
  changeTurn(progress,index,after,0);
  return true;
}

function changeTurn(progress,index,turn,hint) {
  progress.restart = null;
  progress.past.push([index,progress.turns[index],hint]);
  if (progress.past.length > undoLimit) progress.past.shift();
  progress.turns[index] = turn;
  progress.moves++;
  progress.hints += hint;
}

export function undoCircuit(progress) {
  const last = progress.past.pop();
  if (!last) {
    if (!progress.restart) return false;
    Object.assign(progress,progress.restart,{restart:null});
    return true;
  }
  const [index,turn,hint] = last;
  progress.turns[index] = turn;
  progress.moves--;
  progress.hints -= hint;
  return true;
}

export function hintCircuit(circuit, progress) {
  const ports = circuitPorts(circuit,progress.turns);
  const index = circuit.order.find(tile => ports[tile] !== circuit.solved[tile]);
  if (index === undefined) return null;
  const turn = [0,1,2,3].find(step => rotatePorts(circuit.initial[index],step) === circuit.solved[index]);
  changeTurn(progress,index,turn,1);
  return index;
}

export function recordCircuit(progress,elapsed) {
  const result = {moves:progress.moves,hints:progress.hints,elapsed};
  const previous = progress.best;
  if (previous && ((previous.hints-result.hints) || (previous.moves-result.moves) ||
      (previous.elapsed-result.elapsed)) <= 0) return false;
  progress.best = result;
  return true;
}
