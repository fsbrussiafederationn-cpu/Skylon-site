export function setupHolidayEggs() {
  if (!document.documentElement.classList.contains('holiday-season')) return;

  const rabbit = document.querySelector('.holiday-rabbit');
  const bauble = document.querySelector('.holiday-bauble');
  const message = document.querySelector('.holiday-message');
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const hover = matchMedia('(hover: hover) and (pointer: fine)');
  const reduceMotion = () => reduced.matches || document.body.classList.contains('v11reduce');
  let dismissTimer, animation;

  function surprise(figure, frames, greeting) {
    clearTimeout(dismissTimer);
    animation?.cancel();
    if (!reduceMotion()) {
      animation = figure.animate(frames, {duration: 840, easing: 'ease-in-out'});
    }
    message.textContent = greeting;
    dismissTimer = setTimeout(() => { message.textContent = ''; }, 4800);
  }

  rabbit.addEventListener('click', () => surprise(rabbit.querySelector('.holiday-rabbit-art'), [
    {transform: 'scale(1.13,.89)', offset: .1},
    {transform: 'translate(-11px,-23px) rotate(-12deg)', offset: .38},
    {transform: 'translate(-15px,0) scale(1.08,.91)', offset: .6},
    {transform: 'translate(-6px,-10px) rotate(8deg)', offset: .8},
    {transform: 'none'}
  ], 'Заяц найден! С Новым годом!'));

  bauble.addEventListener('click', () => surprise(bauble, [
    {transform: 'none'},
    {transform: 'rotate(-18deg)'},
    {transform: 'rotate(15deg)'},
    {transform: 'rotate(-8deg)'},
    {transform: 'none'}
  ], 'Пусть в новом году выпадет то, что ты давно ждёшь!'));

  // The cover and foreground respond separately without moving the avatar or its gift buttons.
  for (const root of [document.getElementById('profile-view'), document.getElementById('pm-body')]) {
    let active;
    function settle() {
      if (!active) return;
      for (const property of ['--portrait-roll','--portrait-tilt','--portrait-shift-x','--portrait-shift-y']) {
        active.style.removeProperty(property);
      }
      active = null;
    }

    root.addEventListener('pointermove', event => {
      const scene = event.target.closest('.profile-hero');
      if (!scene || !hover.matches || event.pointerType === 'touch' || reduceMotion() ||
          document.body.classList.contains('nicotine-track')) {
        settle();
        return;
      }

      const bounds = scene.getBoundingClientRect();
      const x = 2 * (event.clientX - bounds.left) / bounds.width - 1;
      const y = 2 * (event.clientY - bounds.top) / bounds.height - 1;
      if (active !== scene) settle();
      active = scene;
      scene.style.setProperty('--portrait-roll', `${(-4 * x).toFixed(2)}deg`);
      scene.style.setProperty('--portrait-tilt', `${(3 * y).toFixed(2)}deg`);
      scene.style.setProperty('--portrait-shift-x', `${(7 * x).toFixed(2)}px`);
      scene.style.setProperty('--portrait-shift-y', `${(4 * y).toFixed(2)}px`);
    }, {passive: true});
    root.addEventListener('pointerleave', settle);
    reduced.addEventListener('change', settle);
  }
}
