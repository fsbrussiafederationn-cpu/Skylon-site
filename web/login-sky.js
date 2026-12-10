(() => {
  const screen = document.getElementById('auth-screen');
  const button = screen?.querySelector('.login-motion');
  if (!button) return;
  button.hidden = false;
  button.addEventListener('click', () => {
    const paused = screen.toggleAttribute('data-still');
    const label = paused ? 'Возобновить блики' : 'Приостановить блики';
    button.setAttribute('aria-pressed', String(paused));
    button.setAttribute('aria-label', label);
    button.title = label;
  });
})();
