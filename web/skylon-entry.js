(() => {
  const dialog = document.getElementById('skylon-entry');
  if (!dialog?.showModal) return;

  const query = new URLSearchParams(location.search);
  const fragment = new URLSearchParams(location.hash.slice(1));
  if (['recovery', 'code', 'error', 'stars', 'promo', 'ruler', 'profile'].some(key => query.has(key)) ||
      ['access_token', 'type', 'error', 'error_code'].some(key => fragment.has(key))) return;

  const storageKey = 'skylon.entry.seen.v2';
  let reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  try {
    if (sessionStorage.getItem(storageKey) === '1') return;
    reduced ||= localStorage.getItem('v11motion') === '1';
  } catch {}
  dialog.classList.toggle('entry-reduced', reduced);

  const lane = dialog.querySelector('.entry-lane');
  const knob = dialog.querySelector('.entry-knob');
  let pointer = null;
  let origin = 0;
  let offset = 0;
  let dragged = false;
  let entering = false;
  const travel = () => Math.max(0, lane.clientWidth - knob.offsetWidth);

  function move(value) {
    offset = Math.max(0, Math.min(value, travel()));
    lane.style.setProperty('--entry-offset', `${offset}px`);
  }

  function enter() {
    if (entering) return;
    entering = true;
    dialog.classList.remove('entry-dragging');
    dialog.classList.add('entry-entering');
    move(travel());
    knob.disabled = true;
    if (reduced) dialog.close();
    else setTimeout(() => dialog.close(), 410);
  }

  knob.addEventListener('pointerdown', event => {
    if (entering || !event.isPrimary || event.button !== 0 || pointer !== null) return;
    pointer = event.pointerId;
    origin = event.clientX;
    dragged = false;
    dialog.classList.add('entry-dragging');
    knob.setPointerCapture(pointer);
  });
  knob.addEventListener('pointermove', event => {
    if (event.pointerId !== pointer) return;
    dragged ||= Math.abs(event.clientX - origin) > 6;
    move(event.clientX - origin);
  });

  function release(event) {
    if (event.pointerId !== pointer) return;
    if (event.type === 'pointerup') {
      dragged ||= Math.abs(event.clientX - origin) > 6;
      move(event.clientX - origin);
    }
    pointer = null;
    dialog.classList.remove('entry-dragging');
    if (event.type === 'pointerup' && offset > 0 && offset >= travel() * .82) enter();
    else move(0);
  }
  for (const event of ['pointerup', 'pointercancel', 'lostpointercapture']) knob.addEventListener(event, release);

  // The thumb is also a native button for keyboard, assistive technology and tap access.
  knob.addEventListener('click', event => {
    if (event.detail === 0 || !dragged) enter();
  });
  dialog.addEventListener('cancel', event => { event.preventDefault(); enter(); });

  try { dialog.showModal(); } catch { return; }
  window.skylonEntryReady = new Promise(resolve => {
    dialog.addEventListener('close', () => {
      try { sessionStorage.setItem(storageKey, '1'); } catch {}
      resolve();
    }, { once: true });
  });
})();
