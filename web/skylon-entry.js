(() => {
  const dialog = document.getElementById('skylon-entry');
  if (!dialog?.showModal) return;

  const query = new URLSearchParams(location.search);
  const fragment = new URLSearchParams(location.hash.slice(1));
  if (['recovery', 'code', 'error', 'stars', 'promo', 'ruler', 'profile', 'circuit'].some(key => query.has(key)) ||
      ['access_token', 'type', 'error', 'error_code'].some(key => fragment.has(key))) return;

  const storageKey = 'skylon.entry.seen.video';
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  try {
    if (sessionStorage.getItem(storageKey) === '1' || localStorage.getItem('v11motion') === '1') return;
  } catch {}

  const video = dialog.querySelector('.entry-video');
  const playButton = dialog.querySelector('.entry-play');
  const standardIntro = '/web/intro/skylon-intro-60.mp4';
  const fullRateIntro = '/web/intro/skylon-intro-120.mp4';
  let bufferingTimer;

  function enterSite() {
    if (dialog.open) dialog.close();
  }

  function allowBuffering() {
    if (!dialog.open || !playButton.hidden) return;
    clearTimeout(bufferingTimer);
    bufferingTimer = setTimeout(enterSite, 8000);
  }

  function recoverPlayback() {
    if (!dialog.open) return;
    if (video.getAttribute('src') === standardIntro) {
      enterSite();
    } else {
      video.src = standardIntro;
      playIntro();
    }
  }

  function playIntro() {
    const source = video.getAttribute('src');
    playButton.hidden = true;
    allowBuffering();
    video.play().catch(error => {
      if (!dialog.open || source !== video.getAttribute('src')) return;
      if (error.name === 'NotAllowedError') {
        clearTimeout(bufferingTimer);
        playButton.hidden = false;
        playButton.focus();
      } else {
        recoverPlayback();
      }
    });
  }

  dialog.querySelector('.entry-skip').addEventListener('click', enterSite);
  dialog.addEventListener('cancel', event => { event.preventDefault(); enterSite(); });
  playButton.addEventListener('click', playIntro);
  video.addEventListener('waiting', allowBuffering);
  video.addEventListener('playing', () => clearTimeout(bufferingTimer));
  video.addEventListener('ended', enterSite);
  video.addEventListener('error', () => { if (video.error) recoverPlayback(); });

  try { dialog.showModal(); } catch { return; }
  const theme = document.createElement('meta');
  theme.name = 'theme-color';
  theme.content = '#000000';
  document.head.prepend(theme);

  window.skylonEntryReady = new Promise(resolve => {
    dialog.addEventListener('close', () => {
      clearTimeout(bufferingTimer);
      video.pause();
      video.removeAttribute('src');
      video.load();
      theme.remove();
      try { sessionStorage.setItem(storageKey, '1'); } catch {}
      resolve();
    }, { once: true });
  });

  video.src = matchMedia('(pointer: coarse)').matches ? standardIntro : fullRateIntro;
  playIntro();
})();
