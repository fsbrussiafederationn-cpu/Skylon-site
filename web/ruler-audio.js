export function rouletteSound(enabled) {
  let context;
  let ticks = 0;
  let notes = 0;
  function ready() {
    if (!enabled()) return;
    const Audio = window.AudioContext || window.webkitAudioContext;
    if (!Audio) return;
    try {
      context ||= new Audio();
      if (context.state === 'suspended') void context.resume().catch(() => {});
    } catch { context = null; }
  }
  function tone(hz, offset, duration, level, type = 'sine') {
    if (!enabled() || context?.state !== 'running') return;
    const oscillator = context.createOscillator();
    const volume = context.createGain();
    const time = context.currentTime + offset;
    oscillator.type = type;
    oscillator.frequency.value = hz;
    volume.gain.setValueAtTime(.0001, time);
    volume.gain.exponentialRampToValueAtTime(level, time + .009);
    volume.gain.exponentialRampToValueAtTime(.0001, time + duration);
    oscillator.connect(volume).connect(context.destination);
    oscillator.onended = () => { oscillator.disconnect(); volume.disconnect(); };
    oscillator.start(time);
    oscillator.stop(time + duration);
  }
  function start(duration) {
    if (!enabled() || context?.state !== 'running') return;
    const startTime = performance.now();
    function tick() {
      const elapsed = performance.now() - startTime;
      if (elapsed >= duration || !enabled()) return;
      const progress = elapsed / duration;
      tone(810 - progress * 300, 0, .037, .033, 'triangle');
      ticks = setTimeout(tick, 52 + 290 * progress ** 3);
    }
    tick();
  }
  function finish(rarity) {
    clearTimeout(ticks);
    const chord = rarity === 'arcane' ? [293.66, 369.99, 440, 587.33] : [329.63, 440, 554.37];
    let next = 0;
    function chime() {
      if (next >= chord.length || !enabled()) return;
      tone(chord[next++], 0, .32, .055, 'triangle');
      notes = setTimeout(chime, 76);
    }
    chime();
  }
  function stop() { clearTimeout(ticks); clearTimeout(notes); }
  return { ready, start, finish, stop };
}
