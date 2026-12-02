// Map the original clip timestamps to the music track that supplies the sound.
const clips = new Map([
  ['big-dawgs', [12.80, .950]],
  ['big-baby-tape-topboy', [.008]],
  ['cupreous-nicotine', [31.71]],
  ['icegergert-mat-imperatritsa', [6.759]],
  ['last-christmas', [116.17, 2.015]],
  ['madk1d-tak-pohuy', [7.311]],
  ['madk1d-temnyi-prints-ty-che-obidelas', [8.779]],
  ['rockabye-x-mylancore', [14.79, 1.176]],
  ['save-that-shit', [68.464]],
  ['skwlkr-sireny', [91.254]],
  ['troetochie-chto-takoe-lyubov', [1.14]],
  ['xxxmanera-skazhi', [.045]]
]);

export function setupMusicVideo(root, panel, video) {
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const app = root.closest('.app');
  let audio, slug, cue, playRequest;
  let started=false, finished=false, blocked=false;
  video.muted = video.defaultMuted = true;

  function hide() {
    panel.removeAttribute('data-video-active');
    if (!video.paused) video.pause();
  }

  function sync() {
    if (!cue || finished || blocked) { hide(); return; }
    const [start, rate=1] = cue;
    const target = (audio.currentTime - start) * rate;
    if (started && !audio.seeking && target >= video.duration) {
      finished = true;
      hide();
      return;
    }
    if (document.hidden || !app.classList.contains('active') || !root.classList.contains('active') ||
        reduced.matches || document.body.classList.contains('v11reduce')) {
      hide();
      return;
    }
    if (!video.hasAttribute('src')) {
      video.src = '/web/music-video/' + slug + '.mp4';
      return;
    }
    if (!Number.isFinite(video.duration)) return;

    if (target < 0 || target >= video.duration || audio.ended || audio.error) {
      hide();
      return;
    }
    const paused = audio.paused || audio.seeking || audio.readyState < 3;
    if (video.playbackRate !== audio.playbackRate * rate) video.playbackRate = audio.playbackRate * rate;
    if (!video.seeking && Math.abs(video.currentTime - target) > (paused ? .035 : .16)) video.currentTime = target;

    if (paused && !video.paused) video.pause();
    else if (!paused && video.paused && !playRequest) {
      const request = video.play();
      playRequest = request;
      void request.catch(error => {
        if (playRequest === request && error.name === 'NotAllowedError') {
          blocked = true;
          hide();
        }
      }).finally(() => {
        if (playRequest === request) playRequest = null;
      });
    }
    const hasFrame = !video.seeking && video.readyState >= 2;
    started ||= hasFrame;
    panel.toggleAttribute('data-video-active', hasFrame);
  }

  function select(track, source) {
    hide();
    audio = source;
    slug = track?.slug;
    cue = clips.get(slug);
    playRequest = null;
    started = finished = blocked = false;
    if (video.hasAttribute('src')) {
      video.removeAttribute('src');
      video.load();
    }
  }

  for (const event of ['loadedmetadata','loadeddata','seeked','playing']) video.addEventListener(event,sync);
  video.addEventListener('ended',()=>{
    finished = started;
    hide();
  });
  video.addEventListener('error',()=>{
    if (!video.error) return;
    blocked = true;
    hide();
  });
  root.addEventListener('pointerdown',()=>{
    if (!blocked || video.error) return;
    blocked = false;
    sync();
  });
  const visibility = new MutationObserver(sync);
  for (const element of [root,app,document.body]) {
    visibility.observe(element,{attributes:true,attributeFilter:['class']});
  }
  reduced.addEventListener('change',sync);
  document.addEventListener('visibilitychange',sync);
  return {select,sync};
}
