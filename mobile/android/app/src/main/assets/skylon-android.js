(function () {
  if (location.origin !== 'https://skylon-orpin.vercel.app' || location.pathname !== '/') return;
  if (document.getElementById('skylon-android-style')) return;
  var auth = document.getElementById('auth-screen');
  var app = document.getElementById('app-screen');
  if (!auth || !app) return;
  var style = document.createElement('style');
  style.id = 'skylon-android-style';
  style.textContent = [
    '#auth-screen:not(.hidden){min-height:100vh;box-sizing:border-box;padding:36px 24px 24px!important;background:radial-gradient(ellipse at 50% 12%,#242454,transparent 58%),#0b0e19!important;color:#f7f8ff!important;font-family:system-ui,sans-serif}',
    '#auth-screen .logo{font-size:clamp(25px,8vw,42px);color:#f7f8ff!important;-webkit-text-fill-color:#f7f8ff;letter-spacing:.28em;animation:none;background:none}',
    '#auth-screen .skylon-emblem{display:grid;place-items:center;margin:0 0 18px;width:136px;height:136px;border-radius:50%;border:1px solid #40446c;background:radial-gradient(circle,#252657 37%,#40446c 38%,#252657 39%,#252657 56%,#40446c 57%,transparent 58%)}',
    '#auth-screen .skylon-emblem i{width:62px;height:60px;background:#b7bfff;clip-path:polygon(14% 0,100% 0,79% 25%,46% 25%,34% 45%,92% 45%,50% 100%,7% 100%,29% 73%,46% 73%,60% 57%,0 57%)}',
    '#auth-screen .v13brand{color:#acb7ff!important;text-transform:uppercase;letter-spacing:.35em;margin:8px 0 30px}',
    '#auth-screen .v13brand img{display:none}#auth-screen h3{font-size:24px;font-weight:750!important;margin-bottom:6px!important;text-align:center}',
    '#auth-screen .v13hint{color:#adb6cf!important;text-align:center;margin-bottom:18px}',
    '#auth-screen input,#auth-screen #auth-btn,#auth-screen .bo{width:min(100%,420px)!important;max-width:420px!important;min-height:48px;box-sizing:border-box;border-radius:14px!important}',
    '#auth-screen input{background:#141a2a!important;border:1px solid #3a425f!important;color:#fff!important;margin-bottom:12px}',
    '#auth-screen input::placeholder{color:#adb6cf}#auth-screen #auth-btn{background:#5754be!important;color:#fff!important;border:1px solid #8d8af2!important;font-weight:750}',
    '#auth-screen .bo{background:transparent!important;color:#b6c1ff!important;border:0!important}',
    '#music-player{display:none!important}'
  ].join('\n');
  document.head.appendChild(style);
  var logo = auth.querySelector('.logo');
  if (logo) {
    var emblem = document.createElement('div');
    emblem.className = 'skylon-emblem';
    emblem.setAttribute('aria-hidden', 'true');
    emblem.appendChild(document.createElement('i'));
    auth.insertBefore(emblem, logo);
  }
  var heading = auth.querySelector('h3');
  if (heading) heading.textContent = 'С возвращением';
  var hints = auth.querySelectorAll('.v13hint');
  if (hints.length) hints[0].textContent = 'Твоя вселенная ждёт тебя';
  var email = auth.querySelector('#email');
  var password = auth.querySelector('#password');
  if (email) {
    email.placeholder = 'Электронная почта';
    email.autocomplete = 'username';
    email.setAttribute('aria-label', 'Электронная почта');
  }
  if (password) {
    password.placeholder = 'Пароль';
    password.autocomplete = 'current-password';
    password.setAttribute('aria-label', 'Пароль');
  }
  var login = auth.querySelector('#auth-btn');
  if (login) {
    var updateLoginText = function () {
      if (!login.disabled && login.textContent !== 'Войти в SKYLON') login.textContent = 'Войти в SKYLON';
    };
    new MutationObserver(updateLoginText).observe(login, {childList:true, subtree:true, attributes:true});
    updateLoginText();
    auth.addEventListener('keydown', function (event) {
      if (event.key === 'Enter' && (event.target === email || event.target === password) && !login.disabled) {
        event.preventDefault();
        login.click();
      }
    });
  }
  var music = document.getElementById('page-music');
  if (music) {
    var audio = music.querySelector('audio');
    if (audio) {
      audio.pause();
      audio.addEventListener('play', function () { audio.pause(); });
    }
    Array.prototype.forEach.call(music.querySelectorAll('input,button,li,a'), function (element) {
      element.hidden = true;
      element.style.display = 'none';
    });
    var help = music.querySelector('p');
    if (help) help.textContent = 'Открой музыкальный центр кнопкой плеера внизу.';
    var status = document.getElementById('now-playing');
    if (status) status.style.display = 'none';
  }
})();
