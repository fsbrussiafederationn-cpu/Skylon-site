(() => {
  const screen = document.getElementById('auth-screen');
  const canvas = screen?.querySelector('canvas.login-atmosphere');
  const motionButton = screen?.querySelector('.login-motion');
  motionButton?.addEventListener('click', () => {
    const paused = screen.toggleAttribute('data-still');
    motionButton.setAttribute('aria-pressed', String(paused));
    const label = paused ? 'Возобновить анимацию' : 'Приостановить анимацию';
    motionButton.setAttribute('aria-label', label);
    motionButton.title = label;
  });
  if (motionButton) motionButton.hidden = false;

  const ctx = canvas?.getContext('2d');
  if (!ctx) return;

  // Paint the curtain's folds once. The animation bends this texture in strips
  // so the light flows without a per-frame blur or a full-screen pixel filter.
  function makeCurtain() {
    const texture = document.createElement('canvas');
    texture.width = 720;
    texture.height = 144;
    const brush = texture.getContext('2d');
    const pixels = brush.createImageData(texture.width, texture.height);
    for (let x = 0; x < texture.width; x++) {
      const t = x / texture.width;
      const wave = .5 + .5 * Math.sin(t * 19 + Math.sin(t * 9) * 2.8);
      const folds = .5 + .5 * Math.sin(t * 98 + 5 * Math.sin(t * 16));
      const edge = .71 + .15 * Math.sin(t * 8) + .065 * Math.sin(t * 24);
      const strength = Math.pow(Math.sin(Math.PI * t), .8) * (.48 + .27 * wave + .25 * folds);
      const teal = .5 + .5 * Math.sin(t * 5.2 - 2.1);
      const height = .16 + .10 * folds + .08 * wave;
      for (let y = 0; y < texture.height; y++) {
        const d = edge - y / texture.height;
        const beam = Math.exp(-Math.abs(d) / (d > 0 ? height : .035));
        const rim = Math.exp(-d * d * 1200);
        const i = (y * texture.width + x) * 4;
        pixels.data[i] = 151 - teal * 83 + rim * 35;
        pixels.data[i + 1] = 81 + teal * 108 + rim * 28;
        pixels.data[i + 2] = 255;
        pixels.data[i + 3] = 145 * strength * (.76 * beam + .24 * rim) * Math.min(1, y / 22);
      }
    }
    brush.putImageData(pixels, 0, 0);
    return texture;
  }

  const dust = Array.from({length: 74}, () => ({
    x: Math.random(), y: Math.random(), depth: .22 + Math.random() * .78,
    phase: Math.random() * Math.PI * 2
  }));
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const pointer = { x: .5, y: .5, targetX: .5, targetY: .5 };
  let curtain, width = 0, height = 0, inView = false, running = false;
  let frame = 0, elapsed = 0, previous = 0, glint = 0;

  function drawCurtain(centerY, bandHeight, phase, opacity) {
    ctx.globalAlpha = opacity;
    const strips = 48;
    const span = width * 1.24;
    const x0 = (width - span) / 2 + (pointer.x - .5) * 18;
    const baseline = height * centerY + (pointer.y - .5) * 12;
    const sway = height * .028;
    const sliceWidth = span / strips;
    const edgeAt = t => baseline + (t - .5) * height * -.24 +
      Math.sin(t * 7.2 + elapsed * .5 + phase) * sway +
      Math.sin(t * 14 - elapsed * .26) * sway * .32;
    let y = edgeAt(0);
    for (let i = 0; i < strips; i++) {
      const next = edgeAt((i + 1) / strips);
      ctx.save();
      ctx.transform(1, (next - y) / sliceWidth, 0, 1, x0 + i * sliceWidth, y);
      ctx.drawImage(curtain, i * 15, 0, 15, curtain.height, 0, 0, sliceWidth + .12, bandHeight);
      ctx.restore();
      y = next;
    }
    ctx.globalAlpha = 1;
  }

  function paint() {
    ctx.clearRect(0, 0, width, height);
    ctx.globalCompositeOperation = 'screen';
    drawCurtain(.04, Math.min(height * .34, 310), .6, .84);
    drawCurtain(.72, Math.min(height * .36, 270), 3.9, .40);
    ctx.fillStyle = '#d7e3ff';
    for (const star of dust) {
      const x = ((star.x + elapsed * .0028 * star.depth) % 1) * width + (pointer.x - .5) * 15 * star.depth;
      const y = ((star.y + elapsed * .0012 * star.depth) % 1) * height + Math.sin(star.phase + elapsed * .36) * 3;
      ctx.globalAlpha = (.36 + .20 * Math.sin(star.phase + elapsed * .77)) * star.depth;
      ctx.beginPath();
      ctx.arc(x, y, .5 + star.depth * 1.1, 0, Math.PI * 2);
      ctx.fill();
    }
    // A single, short meteor occasionally crosses the upper sky.
    const progress = ((elapsed + 9.5) % 12) / 1.25;
    if (progress < 1) {
      const x = width * (.88 - .56 * progress);
      const y = height * (.07 + .24 * progress);
      const tail = Math.min(width * .091, 110);
      const beam = ctx.createLinearGradient(x, y, x + tail, y - tail * .45);
      beam.addColorStop(0, '#f2e7ff');
      beam.addColorStop(.2, '#c6b8ffc2');
      beam.addColorStop(1, '#a998ff00');
      ctx.globalAlpha = Math.sin(progress * Math.PI) * .85;
      ctx.strokeStyle = beam;
      ctx.lineWidth = 1.6;
      ctx.beginPath();
      ctx.moveTo(x, y);
      ctx.lineTo(x + tail, y - tail * .45);
      ctx.stroke();
    }
    if (glint > .015) {
      const x = pointer.targetX * width;
      const y = pointer.targetY * height;
      const radius = Math.min(width, 420) * .36;
      const halo = ctx.createRadialGradient(x, y, 0, x, y, radius);
      halo.addColorStop(0, 'rgba(177,160,255,.25)');
      halo.addColorStop(1, 'rgba(130,100,255,0)');
      ctx.globalAlpha = glint;
      ctx.fillStyle = halo;
      ctx.fillRect(x - radius, y - radius, 2 * radius, 2 * radius);
    }
    ctx.globalAlpha = 1;
    ctx.globalCompositeOperation = 'source-over';
  }

  function tick(now) {
    if (!running) return;
    if (!previous || now - previous >= 1000 / 25) {
      const dt = previous ? Math.min((now - previous) / 1000, .12) : 0;
      previous = now;
      elapsed += dt;
      const follow = 1 - Math.exp(-dt * 3.2);
      pointer.x += (pointer.targetX - pointer.x) * follow;
      pointer.y += (pointer.targetY - pointer.y) * follow;
      glint *= Math.exp(-dt * 1.7);
      paint();
    }
    frame = requestAnimationFrame(tick);
  }

  function sync() {
    cancelAnimationFrame(frame);
    running = false;
    previous = 0;
    if (!inView || document.hidden || !width || !height || screen.hidden ||
        screen.classList.contains('hidden') || document.querySelector('dialog[open]')) return;
    curtain ??= makeCurtain();
    running = !reduced.matches && !screen.hasAttribute('data-still') && !document.body.classList.contains('v11reduce');
    if (running) frame = requestAnimationFrame(tick);
    else {
      glint = 0;
      paint();
    }
  }

  function pointAt(clientX, clientY) {
    if (!running) return;
    const rect = canvas.getBoundingClientRect();
    pointer.targetX = (clientX - rect.left) / rect.width;
    pointer.targetY = (clientY - rect.top) / rect.height;
  }

  screen.addEventListener('pointermove', e => pointAt(e.clientX, e.clientY), { passive: true });
  screen.addEventListener('pointerdown', e => {
    pointAt(e.clientX, e.clientY);
    if (running) glint = 1;
  }, { passive: true });
  screen.addEventListener('pointerleave', () => { pointer.targetX = pointer.targetY = .5; });
  screen.addEventListener('focusin', e => {
    if (!running || !e.target.matches('input,button')) return;
    const rect = e.target.getBoundingClientRect();
    pointAt(rect.left + rect.width * .35, rect.top + rect.height / 2);
    glint = 1;
  });

  new ResizeObserver(([entry]) => {
    width = entry.contentRect.width;
    height = entry.contentRect.height;
    if (width > 0 && height > 0) {
      const scale = Math.min(devicePixelRatio || 1, 1.5, Math.sqrt(900000 / (width * height)));
      canvas.width = Math.max(1, Math.round(width * scale));
      canvas.height = Math.max(1, Math.round(height * scale));
      ctx.setTransform(canvas.width / width, 0, 0, canvas.height / height, 0, 0);
    }
    sync();
  }).observe(canvas);

  new IntersectionObserver(([entry]) => { inView = entry.isIntersecting; sync(); }).observe(canvas);
  const state = new MutationObserver(sync);
  state.observe(screen, { attributes: true, attributeFilter: ['class','hidden','data-still'] });
  state.observe(document.body, { attributes: true, attributeFilter: ['class'] });
  state.observe(document.documentElement, { subtree: true, attributes: true, attributeFilter: ['open'] });
  document.addEventListener('visibilitychange', sync);
  reduced.addEventListener('change', sync);
})();
