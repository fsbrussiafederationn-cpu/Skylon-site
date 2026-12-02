export const MAX_LEVEL = 3000;
export const FRAME_STEP = 20;
export const progressChannelName = 'skylon-web-progress';
const number = new Intl.NumberFormat('ru-RU');

export function parseProgress(data) {
  if (!data || !Number.isInteger(data.level) || data.level < 1 || data.level > MAX_LEVEL ||
      !Number.isInteger(data.xp) || data.xp < 0 ||
      !Number.isInteger(data.required_xp) || data.required_xp < 0 ||
      data.frame_level !== Math.floor(data.level / FRAME_STEP) * FRAME_STEP ||
      typeof data.frame_on !== 'boolean') return null;
  return data;
}

export function progressView(profile) {
  const progress = profile.webProgress;
  if (progress) return { ...progress, max: MAX_LEVEL };
  const level = Math.max(1, Number(profile.level) || 1);
  return {
    level,
    max: 50,
    xp: Math.max(0, Number(profile.xp) || 0),
    required_xp: profile.prestige >= 5 ? 0 : 50 + 10 * (level - 1),
    frame_level: 0,
    frame_on: false
  };
}

export function frameArtwork(frameLevel) {
  const tier = frameLevel / FRAME_STEP - 1;
  const asset = tier % 30 + 1;
  const hue = [0, 27, -34, 78, 148][Math.floor(tier / 30)];
  return `<img class="earned-frame" src="/web/skycases/frames/frame-${asset}.webp" width="172" height="172"
    alt="" style="--frame-hue:${hue}deg" decoding="async">`;
}

export function frameControl(progress) {
  if (!progress.frame_level) return '<p class="frame-controls">Первая рамка на 20-м уровне.</p>';
  const next = progress.frame_level + FRAME_STEP;
  return `<div class="frame-controls">
    <span>Рамка уровня ${number.format(progress.frame_level)}${next <= MAX_LEVEL ? ` · Следующая на ${number.format(next)}` : ''}</span>
    <button type="button" class="btn bo" data-frame="${progress.frame_level}" aria-pressed="${progress.frame_on}">
      ${progress.frame_on ? 'Снять рамку' : 'Надеть рамку'}
    </button>
  </div>`;
}
