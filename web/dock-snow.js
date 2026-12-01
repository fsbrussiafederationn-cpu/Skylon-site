const binWidth = 6;
const collectionTime = 8.5;
const random = (min, max) => min + Math.random() * (max - min);

function drawSweeper(ctx, x, ledge, time) {
  const step = Math.sin(time * 21);
  const stroke = Math.sin(time * 15);
  ctx.save();
  ctx.translate(x, ledge - Math.abs(step));

  ctx.strokeStyle = '#30324d';
  ctx.lineWidth = 3.5;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(-2, -10);
  ctx.lineTo(-2 + step * 4, -2);
  ctx.lineTo(1 + step * 4, -2);
  ctx.moveTo(3, -10);
  ctx.lineTo(3 - step * 4, -2);
  ctx.lineTo(6 - step * 4, -2);
  ctx.stroke();

  ctx.fillStyle = '#7ce4d9';
  ctx.beginPath();
  ctx.roundRect(-7, -25, 16, 16, [6, 6, 4, 4]);
  ctx.fill();
  ctx.fillStyle = '#f6c5a9';
  ctx.beginPath();
  ctx.arc(1, -28, 6, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = '#9270e6';
  ctx.beginPath();
  ctx.roundRect(-7, -38, 15, 9, [5, 5, 2, 2]);
  ctx.fill();
  ctx.fillStyle = '#d8c6ff';
  ctx.fillRect(-6, -32, 15, 3);
  ctx.fillStyle = '#332443';
  ctx.fillRect(4, -28, 2, 2);
  ctx.fillStyle = '#d886ae';
  ctx.fillRect(-7, -24, 13, 3);

  const bristles = 20 + stroke * 3;
  ctx.strokeStyle = '#deb486';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(9, -23);
  ctx.lineTo(bristles, -5);
  ctx.stroke();
  ctx.strokeStyle = '#f1cc85';
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(bristles - 1, -4);
  ctx.lineTo(bristles + 5, -2);
  ctx.stroke();
  ctx.strokeStyle = '#b9fff0';
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(6, -19);
  ctx.lineTo(12, -16 + stroke);
  ctx.stroke();
  ctx.restore();
}

export function setupDockSnow(canvas, app) {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;

  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const wallet = canvas.parentElement.querySelector('.dock-wallet');
  let width = 0, height = 0, ledge = 0, snowColor;
  let bins = [], flakes = [], powder = [];
  let frame = 0, previous = 0, elapsed = 0, emission = 0;
  let sweeper = null;

  function resize() {
    const rect = canvas.getBoundingClientRect();
    const scale = Math.min(devicePixelRatio || 1, 2);
    width = rect.width;
    height = rect.height;
    if (!width || !height) return;
    canvas.width = Math.round(width * scale);
    canvas.height = Math.round(height * scale);
    ctx.setTransform(scale, 0, 0, scale, 0, 0);
    ledge = height - 5;
    const center = wallet.getBoundingClientRect();
    const gapLeft = center.left - rect.left - 4;
    const gapRight = center.right - rect.left + 4;
    bins = Array.from({length: Math.floor(width / binWidth)}, (_, i) => {
      const x = (i + .5) * binWidth;
      const collects = x > 9 && x < width - 9 && (x < gapLeft || x > gapRight);
      return {x, depth: 0, capacity: collects ? random(3.5, 7.5) : 0};
    });
    snowColor = ctx.createLinearGradient(0, ledge - 9, 0, ledge + 2);
    snowColor.addColorStop(0, '#f4f4ffc9');
    snowColor.addColorStop(1, '#a18de5b5');
    flakes = [];
    powder = [];
    sweeper = null;
    elapsed = emission = 0;
  }

  function tick(now) {
    const dt = previous ? Math.min((now - previous) / 1000, .05) : 0;
    previous = now;
    elapsed += dt;
    if (!sweeper && elapsed >= collectionTime) sweeper = {x: -30, time: 0};

    emission += dt * (width < 400 ? 14 : 19);
    while (emission >= 1) {
      emission--;
      flakes.push({x: random(0, width), y: -3, speed: random(49, 92), phase: random(0, 7), size: random(.65, 1.75)});
    }

    ctx.clearRect(0, 0, width, height);
    ctx.fillStyle = '#f3edff';
    flakes = flakes.filter(flake => {
      flake.y += flake.speed * dt;
      flake.x += Math.sin(elapsed * 2 + flake.phase) * 13 * dt;
      const bin = bins[Math.floor(flake.x / binWidth)];
      if (flake.y + flake.size >= ledge - (bin?.depth || 0)) {
        if (bin?.capacity && !sweeper) bin.depth = Math.min(bin.capacity, bin.depth + flake.size * 1.1);
        return false;
      }
      ctx.globalAlpha = Math.min(.9, .18 + flake.size * .4);
      ctx.beginPath();
      ctx.arc(flake.x, flake.y, flake.size, 0, Math.PI * 2);
      ctx.fill();
      return true;
    });
    ctx.globalAlpha = 1;

    if (sweeper) {
      sweeper.time += dt;
      sweeper.x += dt * (width + 48) / 4.6;
      for (const bin of bins) {
        if (!bin.depth || bin.x > sweeper.x + 23) continue;
        for (let i = 0; i < Math.ceil(bin.depth / 2); i++) {
          powder.push({x: bin.x, y: ledge - bin.depth, vx: random(20, 72), vy: random(-85, -30), life: random(.25, .6)});
        }
        bin.depth = 0;
      }
    }

    ctx.fillStyle = snowColor;
    ctx.beginPath();
    for (const bin of bins) {
      if (!bin.depth) continue;
      ctx.moveTo(bin.x - binWidth, ledge + 1);
      ctx.quadraticCurveTo(bin.x, ledge - bin.depth * 1.6, bin.x + binWidth, ledge + 1);
    }
    ctx.fill();

    ctx.fillStyle = '#e9e1ff';
    powder = powder.filter(particle => {
      particle.life -= dt;
      if (particle.life <= 0) return false;
      particle.x += particle.vx * dt;
      particle.y += particle.vy * dt;
      particle.vy += 220 * dt;
      ctx.globalAlpha = Math.min(1, particle.life * 3);
      ctx.fillRect(particle.x, particle.y, 1.7, 1.7);
      return true;
    });
    ctx.globalAlpha = 1;

    if (sweeper) {
      drawSweeper(ctx, sweeper.x, ledge, sweeper.time);
      if (sweeper.x > width + 18) {
        sweeper = null;
        elapsed = 0;
      }
    }
    frame = requestAnimationFrame(tick);
  }

  function sync() {
    const running = width && height && app.classList.contains('active') && !document.hidden &&
      !reduced.matches && !document.body.classList.contains('v11reduce') &&
      !document.body.classList.contains('astral-menu-open');
    if (running && !frame) frame = requestAnimationFrame(tick);
    if (!running && frame) {
      cancelAnimationFrame(frame);
      frame = previous = 0;
    }
  }

  new ResizeObserver(() => { resize(); sync(); }).observe(canvas);
  const observer = new MutationObserver(sync);
  observer.observe(app, {attributes: true, attributeFilter: ['class']});
  observer.observe(document.body, {attributes: true, attributeFilter: ['class']});
  reduced.addEventListener('change', sync);
  document.addEventListener('visibilitychange', sync);
}
