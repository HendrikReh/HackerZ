const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
const $ = id => document.getElementById(id);

// Films run only while they are on screen, and only if you want them to.
for (const button of document.querySelectorAll('[data-film]')) {
  const film = $(button.dataset.film);
  let wanted = !calm, visible = false;
  const update = () => {
    button.textContent = wanted ? 'Pause' : 'Play';
    if (wanted && visible) film.play().catch(() => {});
    else film.pause();
  };
  button.hidden = false;
  button.addEventListener('click', () => { wanted = !wanted; update(); });
  new IntersectionObserver(([entry]) => { visible = entry.isIntersecting; update(); }, { threshold: .15 }).observe(film);
}

// The trace rises as you read on. The clinic speaks at the same marks as in the game, once each.
const trace = $('trace'), bar = trace.querySelector('b'), percent = trace.querySelector('output');
const house = $('house'), marks = [
  [50, 'I know which floor you are on.'],
  [75, 'I know which room. Please do not run.'],
  [100, 'I am closing the doors now. Please stay where you are.'],
];
let hush;
function say(line) {
  house.querySelector('q').textContent = line;
  house.classList.add('on');
  clearTimeout(hush);
  hush = setTimeout(() => house.classList.remove('on'), 5500);
}
function follow() {
  const way = document.documentElement.scrollHeight - innerHeight;
  const share = way > 0 ? Math.min(1, Math.max(0, scrollY / way)) : 0;
  const now = share > .995 ? 100 : Math.floor(share * 100);
  bar.style.transform = `scaleX(${share})`;
  percent.textContent = now + '%';
  trace.classList.toggle('half', now >= 50 && now < 75);
  trace.classList.toggle('high', now >= 75);
  let line;
  while (marks.length && now >= marks[0][0]) line = marks.shift()[1];
  if (line) say(line);
}
addEventListener('scroll', follow, { passive: true });
addEventListener('resize', follow);
follow();

// The workbench. Same numbers as in the game, for a player who still has all five memories.
const parts = {
  breaker: { size: 3, noise: 14, work: 6, about: 'Opens locks, one after the other. Hard work for the processor.' },
  leech: { size: 2, noise: 8, work: 2, about: 'Copies data. The only way to take anything with you. You always forget the Leech.' },
  lull: { size: 2, noise: 5, work: 0, about: 'Puts guards to sleep, and nobody hears your other programs in that room.' },
  surveyor: { size: 2, noise: 3, work: 2, about: 'Looks into a place before you go there. Only of use where nobody has a map.' },
  bare: { size: 0, noise: 1, about: 'No mask. Loud, and they learn what it does twice as quickly.' },
  mirror: { size: 1, noise: .35, about: 'Poses as staff. Needs a badge that holds, and staff do not go everywhere.' },
  drift: { size: 1, noise: .45, about: 'Less than half the noise, half as much work again. Lulls end sooner.' },
  direct: { size: 0, about: 'From next door, and it stops if you walk away. A Leech has to be on the spot.' },
  planted: { size: 1, about: 'Keeps running when you walk away. A planted Lull waits for guards.' },
  relay: { size: 2, about: 'Reaches one room further, for a little more work.' },
};
const levels = [[7, 'blocked', 'blocked', Infinity], [5, 'profiled', 'louder ×2.25', 2.25], [3, 'noted', 'louder ×1.5', 1.5], [0, 'unknown', 'not known', 1]];
const remarks = { noted: ['You have done that before.', 'I am taking notes.'], profiled: ['That again.', 'I know how you do that now.'], blocked: ['That will not work on me again tonight.'] };
const bench = $('bench'), seen = {}, spoken = {};
const name = word => word[0].toUpperCase() + word.slice(1);
const level = part => levels.find(([from]) => (seen[part] || 0) >= from);
const chosen = () => ['payload', 'mask', 'delivery'].map(kind => bench.elements[kind].value);
const learnable = list => list.filter(part => !['bare', 'direct', 'surveyor'].includes(part));

function show() {
  const [payload, mask, delivery] = chosen(), all = [payload, mask, delivery];
  for (const [i, kind] of ['payload', 'mask', 'delivery'].entries()) bench.querySelector(`[data-about=${kind}]`).textContent = parts[all[i]].about;
  $('made-name').textContent = [mask === 'bare' ? '' : name(mask), delivery === 'direct' ? '' : name(delivery), name(payload)].join(' ').trim();
  $('made-size').textContent = `${all.reduce((sum, part) => sum + parts[part].size, 0)} of 6 memory`;
  const slow = mask === 'drift', far = delivery === 'relay';
  $('made-work').textContent = payload === 'lull'
    ? `works at once, for ${9 - (slow ? 2 : 0) - (far ? 1 : 0)} ticks`
    : `${Math.ceil(parts[payload].work * (slow ? 1.5 : 1) + (far ? 1 : 0))} ticks per ${{ breaker: 'lock', leech: 'copy', surveyor: 'place' }[payload]}`;
  const factor = Math.max(...all.map(part => level(part)[3]));
  const noise = Math.ceil(parts[payload].noise * factor * parts[mask].noise - 1e-9);
  const stopped = factor === Infinity;
  $('made-noise').textContent = stopped ? 'Nothing. It is blocked.' : `+${noise} trace`;
  $('made-loud').style.width = stopped ? 0 : Math.min(100, noise / 32 * 100) + '%';
  $('use').textContent = stopped ? 'Try it anyway' : 'Use it';
  const known = Object.keys(parts).filter(part => seen[part]);
  $('made-known').replaceChildren(...(known.length ? known : [null]).map(part => {
    const row = document.createElement('li');
    if (!part) { row.textContent = 'Nothing about you. Yet.'; return row; }
    const [, kind, label] = level(part), mark = document.createElement('span');
    mark.className = kind;
    mark.textContent = label;
    row.append(name(part), mark);
    return row;
  }));
}
bench.addEventListener('change', show);
bench.addEventListener('submit', event => event.preventDefault());
$('use').addEventListener('click', () => {
  const [payload, mask, delivery] = chosen(), used = learnable([payload, mask, delivery]);
  const stuck = used.find(part => level(part)[1] === 'blocked');
  if (stuck) { $('made-says').textContent = `Nothing happens. They block everything with ${name(stuck)} in it.`; return; }
  const before = used.map(part => level(part)[1]);
  for (const part of used) seen[part] = (seen[part] || 0) + (mask === 'bare' && part === payload ? 2 : 1);
  const news = used.map(part => level(part)[1]).filter((now, i) => now !== before[i]);
  const worst = ['blocked', 'profiled', 'noted'].find(kind => news.includes(kind));
  if (worst) {
    spoken[worst] = (spoken[worst] || 0) + 1;
    $('made-says').textContent = remarks[worst][(spoken[worst] - 1) % remarks[worst].length];
  } else $('made-says').textContent = 'The clinic says nothing.';
  show();
});
$('sleep').addEventListener('click', () => {
  for (const part of Object.keys(seen)) if ((seen[part] -= 2) <= 0) delete seen[part];
  $('made-says').textContent = Object.keys(seen).length ? 'They forget a little every night. Not everything.' : 'They have forgotten you. The city has moved on by a day.';
  show();
});
show();

// Voices, one at a time.
const player = new Audio(), voices = [...document.querySelectorAll('[data-voice]')];
const quiet = () => voices.forEach(button => button.setAttribute('aria-pressed', 'false'));
player.addEventListener('ended', quiet);
for (const button of voices) {
  button.setAttribute('aria-pressed', 'false');
  button.addEventListener('click', () => {
    const isOn = button.getAttribute('aria-pressed') === 'true';
    player.pause();
    quiet();
    if (isOn) return;
    player.src = `assets/voices/${button.dataset.voice}.m4a`;
    button.setAttribute('aria-pressed', 'true');
    player.play().catch(quiet);
  });
}

for (const block of document.querySelectorAll('.code')) {
  const button = document.createElement('button');
  button.type = 'button';
  button.className = 'copy';
  button.textContent = 'Copy';
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(block.querySelector('code').textContent);
      button.textContent = 'Copied';
    } catch {
      button.textContent = 'Please select';
    }
    setTimeout(() => { button.textContent = 'Copy'; }, 1800);
  });
  block.append(button);
}
