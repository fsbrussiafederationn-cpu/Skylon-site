export function setupHolidayEggs() {
  if (!document.documentElement.classList.contains('holiday-season')) return;

  const rabbit = document.querySelector('.holiday-rabbit');
  const bauble = document.querySelector('.holiday-bauble');
  const message = document.querySelector('.holiday-message');
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  let dismissTimer, animation;

  function surprise(figure, frames, greeting) {
    clearTimeout(dismissTimer);
    animation?.cancel();
    if (!reduced.matches && !document.body.classList.contains('v11reduce')) {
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
}
