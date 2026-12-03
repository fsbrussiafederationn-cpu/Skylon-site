const preferenceKey = 'skylon.game-sounds';
const changeEvent = 'skylon:game-sounds';
let soundEnabled = true;
try { soundEnabled = localStorage.getItem(preferenceKey) !== 'off'; } catch {}

const outputs = new Map();
let sceneAudio;

export const gameSoundsEnabled = () => soundEnabled;
export const onGameSoundsChange = listener => window.addEventListener(changeEvent, listener);

export function gameSoundOutput(context) {
  if (!outputs.has(context)) {
    const output = context.createGain();
    output.gain.value = soundEnabled && !document.hidden ? 1 : 0;
    output.connect(context.destination);
    outputs.set(context, output);
  }
  return outputs.get(context);
}

function syncOutputs() {
  for (const [context, output] of outputs) {
    if (context.state === 'closed') {
      outputs.delete(context);
      continue;
    }
    output.gain.setTargetAtTime(soundEnabled && !document.hidden ? 1 : 0, context.currentTime, .015);
  }
}

function setSoundEnabled(enabled) {
  if (soundEnabled === enabled) return;
  soundEnabled = enabled;
  syncOutputs();
  window.dispatchEvent(new Event(changeEvent));
}

export function setupGameSounds(root = document) {
  const controls = [...root.querySelectorAll('[data-game-sound]')];
  function syncControls() {
    for (const button of controls) {
      button.setAttribute('aria-pressed', String(soundEnabled));
      button.querySelector('span').textContent = soundEnabled ? 'Вкл.' : 'Выкл.';
    }
  }
  for (const button of controls) button.addEventListener('click', () => {
    setSoundEnabled(!soundEnabled);
    try { localStorage.setItem(preferenceKey, soundEnabled ? 'on' : 'off'); } catch {}
  });
  onGameSoundsChange(syncControls);
  window.addEventListener('storage', event => {
    if (event.key === preferenceKey || event.key === null) setSoundEnabled(event.newValue !== 'off');
  });
  document.addEventListener('visibilitychange', syncOutputs);
  syncControls();
}

// Frequencies, delay, duration, and peak gain for each short synthesized cue.
const cues = {
  descent: [[284, 175, 0, .16, .055], [480, 340, .04, .13, .029]],
  rock: [[165, 104, 0, .10, .049]],
  quartz: [[659, 659, 0, .12, .055], [988, 988, .025, .16, .026]],
  amber: [[440, 440, 0, .18, .058], [660, 660, .045, .18, .036]],
  nova: [[523, 523, 0, .26, .060], [784, 784, .055, .23, .046], [1047, 1047, .115, .26, .035]],
  lunar: [[370, 440, 0, .11, .047]],
  solar: [[494, 587, 0, .11, .047]],
  orbit: [[196, 370, 0, .23, .055], [294, 554, .055, .16, .028]],
  reward: [[392, 392, 0, .18, .049], [494, 494, .07, .19, .035], [587, 587, .14, .22, .029]],
  settled: [[262, 196, 0, .14, .036]],
  'circuit-turn': [[428, 620, 0, .067, .035]],
  'circuit-power': [[523, 523, 0, .11, .047], [784, 784, .043, .14, .031]],
  'circuit-win': [[392, 392, 0, .24, .047], [523, 523, .075, .24, .041],
    [659, 659, .148, .28, .036], [784, 784, .226, .32, .032]]
};

const canPlay = page => soundEnabled && !document.hidden && page?.classList.contains('active');

export function playGameCue(page, cue) {
  if (!canPlay(page) || sceneAudio?.state !== 'running' || !Object.hasOwn(cues, cue)) return;
  try {
    const output = gameSoundOutput(sceneAudio);
    for (const [from, to, delay, duration, level] of cues[cue]) {
      const oscillator = sceneAudio.createOscillator(), envelope = sceneAudio.createGain();
      const time = sceneAudio.currentTime + delay;
      oscillator.type = 'triangle';
      oscillator.frequency.setValueAtTime(from, time);
      oscillator.frequency.exponentialRampToValueAtTime(to, time + duration);
      envelope.gain.setValueAtTime(.0001, time);
      envelope.gain.exponentialRampToValueAtTime(level, time + .009);
      envelope.gain.exponentialRampToValueAtTime(.0001, time + duration);
      oscillator.connect(envelope).connect(output);
      oscillator.onended = () => { oscillator.disconnect(); envelope.disconnect(); };
      oscillator.start(time);
      oscillator.stop(time + duration);
    }
  } catch {} // Playback can become unavailable while the browser suspends audio.
}

export function startGameCue(page, cue) {
  if (!canPlay(page)) return;
  const Audio = window.AudioContext || window.webkitAudioContext;
  if (!Audio) return;
  try {
    if (!sceneAudio || sceneAudio.state === 'closed') sceneAudio = new Audio();
    if (sceneAudio.state === 'running') playGameCue(page, cue);
    else void sceneAudio.resume().then(() => playGameCue(page, cue)).catch(() => {});
  } catch {}
}
