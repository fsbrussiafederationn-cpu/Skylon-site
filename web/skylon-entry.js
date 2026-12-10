(() => {
  const dialog = document.getElementById('skylon-entry');
  const back = document.getElementById('auth-back-entry');
  const query = new URLSearchParams(location.search);
  const fragment = new URLSearchParams(location.hash.slice(1));
  const isCallback = ['recovery', 'code', 'error', 'stars', 'promo', 'ruler', 'profile'].some(key => query.has(key)) ||
    ['access_token', 'type', 'error', 'error_code'].some(key => fragment.has(key));

  if (!dialog?.showModal || isCallback) {
    if (back) back.hidden = true;
    return;
  }

  const storageKey = 'skylon.entry.seen.v2';
  const nav = dialog.querySelector('.entry-nav');
  const overview = document.getElementById('entry-overview');
  const sections = document.getElementById('entry-sections');
  const links = [...nav.querySelectorAll('a')];

  function setCurrent(section) {
    for (const link of links) {
      if (link.hash === '#' + section.id) link.setAttribute('aria-current', 'location');
      else link.removeAttribute('aria-current');
    }
  }

  function show() {
    delete dialog.dataset.destination;
    dialog.showModal();
    dialog.scrollTop = 0;
    setCurrent(overview);
  }

  function enter(page) {
    dialog.dataset.destination = page;
    dialog.close();
    try { sessionStorage.setItem(storageKey, '1'); } catch {}
    const email = document.getElementById('email');
    if (!document.querySelector('dialog[open]') && email?.getClientRects().length) {
      email.focus({ preventScroll: true });
    }
  }

  for (const button of dialog.querySelectorAll('[data-entry-page]')) {
    button.addEventListener('click', () => enter(button.dataset.entryPage));
  }
  for (const anchor of dialog.querySelectorAll('a[href^="#entry-"]')) {
    anchor.addEventListener('click', event => {
      event.preventDefault();
      const section = anchor.hash === '#entry-sections' ? sections : overview;
      const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
      dialog.scrollTo({ top: section === sections ? sections.offsetTop - 16 : 0, behavior: reduced ? 'instant' : 'smooth' });
      setCurrent(section);
      if (section === sections) sections.querySelector('button').focus({ preventScroll: true });
    });
  }

  dialog.addEventListener('cancel', event => {
    event.preventDefault();
    enter('home');
  });
  back?.addEventListener('click', show);

  try { if (sessionStorage.getItem(storageKey) === '1') return; } catch {}
  window.skylonEntryReady = new Promise(resolve => {
    dialog.addEventListener('close', resolve, { once: true });
  });
  show();
})();
