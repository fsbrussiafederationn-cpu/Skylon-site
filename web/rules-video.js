const source = '/web/legal-media/rules-video.mp4';

export function setupRulesVideo({ button, dialog, closeMenu, setVideoAudioActive }) {
  const video = dialog.querySelector('video');
  const status = dialog.querySelector('[role=status]');
  let playback = 0;

  button.addEventListener('click', () => {
    if (dialog.open) return;
    closeMenu();
    status.hidden = true;
    dialog.showModal();
    setVideoAudioActive(true);
    const attempt = ++playback;
    video.src = source;
    void video.play().catch(error => {
      if (dialog.open && attempt === playback && error.name !== 'NotAllowedError' && error.name !== 'AbortError') {
        status.hidden = false;
      }
    });
  });
  video.addEventListener('error', () => {
    if (dialog.open) status.hidden = false;
  });
  dialog.addEventListener('click', event => {
    if (event.target === dialog) dialog.close();
  });
  dialog.addEventListener('close', () => {
    if (dialog.open) return;
    playback++;
    video.pause();
    video.removeAttribute('src');
    video.load();
    status.hidden = true;
    setVideoAudioActive(false);
  });
}
