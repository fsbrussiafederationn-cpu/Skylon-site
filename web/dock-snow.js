const binWidth = 6;
const collectionTime = 13;
const random = (min, max) => min + Math.random() * (max - min);

export function drawMop(ctx, x, y, angle, length = 22) {
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(angle);
  ctx.lineCap = 'round';
  ctx.strokeStyle = '#deb486';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(0, 0);
  ctx.lineTo(length, 0);
  ctx.stroke();
  ctx.strokeStyle = '#f1cc85';
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(length - 1, -3);
  ctx.lineTo(length + 4, 2);
  ctx.stroke();
  ctx.restore();
}

export function drawSweeper(ctx, x, ledge, time, fleeing = false) {
  const step = Math.sin(time * (fleeing ? 35 : 21));
  const stroke = Math.sin(time * 15);
  ctx.save();
  ctx.translate(x, ledge - Math.abs(step));
  if (fleeing) ctx.scale(-1.06, 1);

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

  if (!fleeing) drawMop(ctx, 9, -23, 1-stroke*.12);
  ctx.strokeStyle = '#b9fff0';
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(6, -19);
  ctx.lineTo(12, -16 + stroke * (fleeing ? 4 : 1));
  ctx.stroke();
  ctx.restore();
}

export function setupDockSnow(canvas, dock, app) {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;

  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const wallet = dock.querySelector('.dock-wallet');
  let width = 0, height = 0, ledge = 0, left = 0, right = 0, snowColor;
  let bins = [], flakes = [], powder = [];
  let frame = 0, previous = 0, elapsed = 0, emission = 0;
  let sweeper = null;
  let winter = false;

  function resize() {
    const rect = canvas.getBoundingClientRect();
    const scale = Math.min(devicePixelRatio || 1, 2);
    width = rect.width;
    height = rect.height;
    if (!width || !height) return;
    canvas.width = Math.round(width * scale);
    canvas.height = Math.round(height * scale);
    ctx.setTransform(scale, 0, 0, scale, 0, 0);
    const edge = dock.getBoundingClientRect();
    ledge = edge.top - rect.top + 1;
    left = edge.left - rect.left + 12;
    right = edge.right - rect.left - 12;
    const center = wallet.getBoundingClientRect();
    const gapLeft = center.left - rect.left - 4;
    const gapRight = center.right - rect.left + 4;
    bins = Array.from({length: Math.floor(width / binWidth)}, (_, i) => {
      const x = (i + .5) * binWidth;
      const collects = x > left && x < right && (x < gapLeft || x > gapRight);
      return {x, depth: 0, capacity: collects ? random(3.5, 7.5) : 0};
    });
    snowColor = ctx.createLinearGradient(0, ledge - 9, 0, ledge + 2);
    snowColor.addColorStop(0, '#f4f4ffc9');
    snowColor.addColorStop(1, '#a18de5b5');
    flakes = Array.from({length: 15},()=>snowflake(random(0,Math.max(0,ledge-6))));
    powder = [];
    sweeper = null;
    elapsed = emission = 0;
  }

  function snowflake(y) {
    return {x:random(0,width),y,speed:Math.max(1,height/720)*random(91,154),
      phase:random(0,7),size:random(.55,winter ? 2.1 : 1.8),crystal:Math.random()<(winter ? .21 : .12)};
  }

  function tick(now) {
    const dt = previous ? Math.min((now - previous) / 1000, .05) : 0;
    previous = now;
    elapsed += dt;
    if (!sweeper && elapsed >= collectionTime) sweeper = {x: left - 25, time: 0};

    emission += dt * Math.min(24, 7 + width / 42) * (winter ? 1.2 : 1);
    while (emission >= 1) {
      emission--;
      flakes.push(snowflake(-7));
    }

    ctx.clearRect(0, 0, width, height);
    ctx.fillStyle = winter ? '#d2ebff' : '#e5dcff';
    flakes = flakes.filter(flake => {
      flake.y += flake.speed * dt;
      flake.x += Math.sin(elapsed * 2 + flake.phase) * 13 * dt;
      const bin = bins[Math.floor(flake.x / binWidth)];
      if (flake.y + flake.size >= ledge - (bin?.depth || 0)) {
        if (bin?.capacity && !sweeper) bin.depth = Math.min(bin.capacity, bin.depth + flake.size * 1.1);
        return false;
      }
      ctx.globalAlpha = .15 + flake.size * .17;
      ctx.beginPath();
      if (flake.crystal) {
        const radius = flake.size + 1.7;
        for (let arm=0; arm<3; arm++) {
          const angle = flake.phase + now*.00035 + arm*Math.PI/3;
          const dx = Math.cos(angle)*radius, dy = Math.sin(angle)*radius;
          ctx.moveTo(flake.x-dx,flake.y-dy);
          ctx.lineTo(flake.x+dx,flake.y+dy);
        }
        ctx.lineWidth = .75;
        ctx.strokeStyle = ctx.fillStyle;
        ctx.stroke();
      } else {
        ctx.arc(flake.x, flake.y, flake.size*.72, 0, Math.PI * 2);
        ctx.fill();
      }
      return true;
    });
    ctx.globalAlpha = 1;

    if (sweeper) {
      sweeper.time += dt;
      sweeper.x += dt * (right - left + 50) / 4.6;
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
      if (sweeper.x > right + 25) {
        sweeper = null;
        elapsed = 0;
      }
    }
    frame = requestAnimationFrame(tick);
  }

  function sync() {
    winter = document.body.classList.contains('winter-track');
    const running = width && height && app.classList.contains('active') && !document.hidden &&
      !reduced.matches && !document.body.classList.contains('v11reduce') &&
      !document.body.classList.contains('astral-menu-open') && !document.body.classList.contains('nicotine-track');
    if (running && !frame) frame = requestAnimationFrame(tick);
    if (!running && frame) {
      cancelAnimationFrame(frame);
      frame = previous = 0;
    }
  }

  const layout = new ResizeObserver(() => { resize(); sync(); });
  layout.observe(canvas);
  layout.observe(dock);
  const observer = new MutationObserver(sync);
  observer.observe(app, {attributes: true, attributeFilter: ['class']});
  observer.observe(document.body, {attributes: true, attributeFilter: ['class']});
  reduced.addEventListener('change', sync);
  document.addEventListener('visibilitychange', sync);
}
