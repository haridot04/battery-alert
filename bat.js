// The demo. Same loop as the app: low battery calls the bat, plugging in sends it home,
// and at 80% it comes back to ask you to unplug. Timings follow BatOverlay.swift.
{
  const $ = id => document.getElementById(id);
  const screen = $('screen'), bat = $('bat'), sprite = $('sprite'), bubble = $('bubble'), plug = $('plug');
  const still = matchMedia('(prefers-reduced-motion: reduce)');

  const FRAMES = ['fly_0', 'fly_1', 'fly_2', 'fly_3', 'land_0', 'land_1', 'land_2', 'idle_0', 'idle_1', 'idle_2', 'shake_0', 'shake_1', 'shake_2', 'shake_3'];
  // From the app's copy.json
  const LINES = {
    low: ['Psst. Snack time?\nCable, please.', 'I could go for\na little juice.', 'Feeling peckish.\nPlug me in?', 'Hungry bat.\nHint, hint.'],
    full: ["I'm stuffed.\nUnplug me?", "Any more and\nI'll pop.", "Battery's happy.\nFree me."],
    bye: ['Ahh.\nMuch better.', 'Nom. Bye!'],
  };
  const LOW = 20, FULL = 80;

  let run = 0;            // each new action cancels the one before it
  let level = LOW, plugged = false;
  let state = 'perched';  // perched | flying | away
  let pos = { x: 0, y: 0 };
  let lastLine = '';

  const frame = name => { sprite.style.backgroundPositionX = `${-160 * FRAMES.indexOf(name)}px`; };
  const place = p => { pos = p; bat.style.transform = `translate(${Math.round(p.x)}px,${Math.round(p.y)}px)`; };
  const curve = (a, c, b, t) => ({
    x: (1 - t) ** 2 * a.x + 2 * (1 - t) * t * c.x + t * t * b.x,
    y: (1 - t) ** 2 * a.y + 2 * (1 - t) * t * c.y + t * t * b.y,
  });

  // Calls step(0..1, now) every frame. Resolves to false if another action took over.
  const tween = (id, ms, step = () => {}) => new Promise(done => {
    let start;
    const tick = now => {
      if (id !== run) return done(false);
      start ??= now;
      const t = Math.min((now - start) / ms, 1);
      step(t, now);
      t < 1 ? requestAnimationFrame(tick) : done(true);
    };
    requestAnimationFrame(tick);
  });

  const say = pool => {
    const options = LINES[pool].filter(l => l !== lastLine);
    lastLine = options[Math.floor(Math.random() * options.length)];
    bubble.textContent = lastLine;
    bubble.classList.remove('off');
  };
  const hush = () => bubble.classList.add('off');

  const show = value => {
    level = value;
    $('big').textContent = value;
    $('small').textContent = `${value}%`;
    $('cell').setAttribute('width', Math.max(2, 19 * value / 100));
    $('gauge').style.setProperty('--on', Math.round(value / 5));
  };

  const idle = async id => {
    while (await tween(id, 3000 + Math.random() * 1500)) {
      frame(Math.random() < .3 ? 'idle_2' : 'idle_1');
      if (!await tween(id, 160)) return;
      frame('idle_0');
    }
  };

  const arrive = async (id, pool) => {
    bat.classList.remove('off');
    if (!still.matches) {
      const from = state === 'away' ? { x: -Math.min(650, screen.clientWidth - 60), y: -screen.clientHeight } : pos;
      const via = { x: from.x * .75, y: -60 };
      state = 'flying';
      const landed = await tween(id, 2200, (t, now) => {
        const p = curve(from, via, { x: 0, y: 0 }, 1 - (1 - t) ** 2);
        p.y += Math.sin(now / 1000 * Math.PI * 3) * 8 * (1 - t);
        place(p);
        frame(`fly_${Math.floor(now / 100) % 4}`);
      });
      if (!landed || !await tween(id, 300, t => frame(`land_${Math.min(2, Math.floor(t * 3))}`))) return;
    }
    place({ x: 0, y: 0 });
    frame('idle_0');
    state = 'perched';
    if (!await tween(id, 300)) return;
    say(pool);
    idle(id);
  };

  const leave = async (id, pool) => {
    if (state === 'away') return;
    if (state === 'perched') {
      if (pool) { say(pool); if (!await tween(id, 1200)) return; }
      hush();
      if (!await tween(id, 150)) return;
      if (!still.matches && !await tween(id, 300, t => frame(`land_${2 - Math.min(2, Math.floor(t * 3))}`))) return;
    }
    if (!still.matches) {
      state = 'flying';
      const from = pos, to = { x: 180, y: -screen.clientHeight - 60 }, via = { x: from.x - 150, y: from.y - 250 };
      const gone = await tween(id, 1600, (t, now) => {
        place(curve(from, via, to, t * t));
        frame(`fly_${Math.floor(now / 100) % 4}`);
      });
      if (!gone) return;
    }
    state = 'away';
    bat.classList.add('off');
  };

  const charge = (id, to) => {
    const from = level;
    return tween(id, still.matches ? 1 : Math.abs(to - from) * 45, t => show(Math.round(from + (to - from) * t)));
  };

  plug.addEventListener('click', async () => {
    const id = ++run;
    plugged = !plugged;
    plug.textContent = plugged ? 'Unplug' : 'Plug in';
    await Promise.all([leave(id, plugged ? 'bye' : null), charge(id, plugged ? FULL : LOW)]);
    if (id === run) arrive(id, plugged ? 'full' : 'low');
  });

  bat.addEventListener('click', () => leave(++run));

  $('copy').addEventListener('click', async e => {
    const button = e.currentTarget;
    try {
      await navigator.clipboard.writeText($('command').textContent.trim());
      button.classList.add('copied');
      setTimeout(() => button.classList.remove('copied'), 1600);
    } catch {
      getSelection().selectAllChildren($('command')); // leave it selected to copy by hand
    }
  });

  // First visit: fly in once the screen is in view.
  if (!still.matches) {
    state = 'away';
    bat.classList.add('off');
    hush();
    const seen = new IntersectionObserver(([entry]) => {
      if (!entry.isIntersecting) return;
      seen.disconnect();
      if (run === 0) arrive(++run, 'low');
    }, { threshold: .4 });
    seen.observe(screen);
  }
}
