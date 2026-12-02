import { catalog, rarity } from './ruler-catalog.js';

const duration = 4500;
const normalized = angle => ((angle % 360) + 360) % 360;
const rotate = angle => `rotate(${angle}deg)`;
const reducedMotion = () => matchMedia('(prefers-reduced-motion: reduce)').matches || document.body.classList.contains('v11reduce');

export function setupRulerWheel(root, sound) {
  const rotor = root.querySelector('.roulette-rotor');
  let codes = [], step = 0, angle = 0, signature, animation;

  function render(classifications) {
    const present = [...catalog.keys()].filter(code => Object.hasOwn(rarity, classifications[code]));
    const next = present.map(code => `${code}:${classifications[code]}`).join(',');
    if (!present.length || next === signature) return;
    signature = next;
    codes = present;
    step = 360 / codes.length;
    rotor.style.setProperty('--slice-step', `${step}deg`);
    rotor.style.setProperty('--slice-start', `${-step / 2}deg`);
    rotor.style.setProperty('--slice-edge', `${50 * Math.tan(step * Math.PI / 360)}%`);
    rotor.style.setProperty('--slice-colors', codes.map((code, index) => {
      const color = rarity[classifications[code]].tone;
      return `var(--wheel-${color}) ${index * step}deg ${(index + 1) * step}deg`;
    }).join(', '));
    rotor.replaceChildren(...codes.map((code, index) => {
      const segment = document.createElement('span');
      segment.className = 'roulette-sector';
      segment.dataset.item = code;
      segment.style.transform = rotate(index * step);
      const art = new Image(200, 100);
      art.alt = '';
      art.loading = 'lazy';
      art.decoding = 'async';
      art.referrerPolicy = 'no-referrer';
      art.src = catalog.get(code).image;
      segment.append(art);
      return segment;
    }));
  }

  async function spinTo(code) {
    const index = codes.indexOf(code);
    if (index < 0) return;
    const sector = rotor.children[index];
    rotor.querySelector('.is-selected')?.classList.remove('is-selected');
    const target = normalized(-index * step);
    if (!reducedMotion() && rotor.animate) {
      const from = angle;
      // Each sector is centered on the twelve o'clock pointer after the last turn.
      const to = from + 5 * 360 + normalized(target - from);
      const spin = rotor.animate([{ transform: rotate(from) }, { transform: rotate(to) }],
        { duration, easing: 'cubic-bezier(.14,.55,.22,1)', fill: 'forwards' });
      animation = spin;
      root.classList.add('is-spinning');
      let frame, lastSector = Math.floor((from + step / 2) / step), lastTick = 0;
      sound.click(0);
      function tick(time) {
        if (spin.playState !== 'running') return;
        const progress = spin.effect.getComputedTiming().progress || 0;
        const currentSector = Math.floor((from + (to - from) * progress + step / 2) / step);
        if (currentSector !== lastSector && time - lastTick >= 38) {
          sound.click(progress);
          lastTick = time;
        }
        lastSector = currentSector;
        frame = requestAnimationFrame(tick);
      }
      frame = requestAnimationFrame(tick);
      try { await spin.finished; } catch { return; }
      finally { cancelAnimationFrame(frame); }
      if (animation !== spin) return;
      rotor.style.transform = rotate(target);
      spin.cancel();
      animation = null;
      root.classList.remove('is-spinning');
    } else rotor.style.transform = rotate(target);
    angle = target;
    sector.classList.add('is-selected');
  }

  function reset() {
    animation?.cancel();
    animation = null;
    angle = 0;
    root.classList.remove('is-spinning');
    rotor.style.transform = rotate(0);
    rotor.querySelector('.is-selected')?.classList.remove('is-selected');
  }
  return { render, spinTo, reset, finish: () => animation?.finish() };
}
