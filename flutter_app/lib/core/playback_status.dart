/// Status is an advisory hint only. It never navigates or starts a download.
/// Send only a small state enum up the visible iframe chain, without captions,
/// playback URLs, request headers or other page contents.
const playbackStatusScript = r'''
(() => {
  const key = 'monkey-playback-v1';
  const statuses = ['playing','paused','waiting','error','unavailable'];
  const large = node => node && node.clientWidth >= 140 && node.clientHeight >= 76 &&
    getComputedStyle(node).visibility !== 'hidden';
  let status = '', since = 0, lastTick = -1, ticks = 0, menu = false;
  const reportMenu = () => {
    if (menu) return;
    menu = true;
    if (window !== window.top) parent.postMessage({kind:key, value:'download'},'*');
  };
  // Forward a request to open the *quality chooser* down the same visible
  // player chain. This never chooses a quality, passes a challenge or saves.
  const chooser = () => document.querySelector('#player button#dlBtn.jw-btn');
  let menuFrame = null;
  const openMenu = () => {
    if (!menu) return false;
    // Some embeds also relay parent messages to their descendants. One
    // request must only open the chooser once, never immediately toggle it off.
    if (Date.now() - (window.__monkeyMenuAt || 0) < 750) return true;
    window.__monkeyMenuAt=Date.now();
    if (menuFrame && large(menuFrame)) {
      menuFrame.contentWindow.postMessage({kind:key,value:'quality'},'*');
      return true;
    }
    const button = chooser();
    if (!button || button.closest('a,form') || button.disabled) return false;
    if (document.querySelector('#player .jw-menu.is-open')?.innerText.includes('MP4')) return true;
    button.click();
    return true;
  };
  const report = value => {
    if (value === status) return;
    status = value;
    since = Date.now();
    if (window !== window.top) parent.postMessage({kind:key,value},'*');
  };
  if (window === window.top) {
    window.__monkeyDownload = () => menu;
    window.__monkeyQuality = openMenu;
    window.__monkeyPlayback = () => {
      const age = Date.now() - since;
      if (status === 'waiting') return age >= 15000 ? 'stalled' : '';
      if (status === 'error' && age < 3500) return '';
      return status;
    };
  }
  addEventListener('message', event => {
    const data = event.data;
    if (data?.kind===key && data.value==='quality' && window!==top && event.source===parent) {
      openMenu();return;
    }
    if (data?.kind !== key || !(statuses.includes(data.value) || data.value==='download')) return;
    const frame=Array.from(document.getElementsByTagName('iframe')).find(frame =>
      frame.contentWindow === event.source && large(frame));
    if (frame) {
        if (data.value === 'download') {menuFrame=frame; reportMenu()} else report(data.value);
    }
  });
  const observe = e => {
    const v = e.target;
    if (v.tagName !== 'VIDEO' || !large(v)) return;
    if (v.error && v.error.code !== 1) return report('error');
    if (v.paused || v.ended || v.seeking) {
      ticks = 0; lastTick = -1;
      return report('paused');
    }
    if (e.type === 'timeupdate' && v.currentTime > 0 && v.currentTime !== lastTick &&
        v.readyState >= 2 && !v.seeking) {
      if (!menu && chooser()) reportMenu();
      ticks = v.currentTime > lastTick && v.currentTime-lastTick < 3 ? ticks+1 : 1;
      lastTick = v.currentTime;
      if (ticks >= 3 && v.videoWidth > 0 && (!Number.isFinite(v.duration) || v.duration >= 60)) report('playing');
      return;
    }
    if (e.type === 'waiting' || e.type === 'play' || (e.type === 'stalled' && v.readyState < 3)) {
      report('waiting');
    }
  };
  for (const kind of ['timeupdate','pause','ended','play','waiting','stalled','error','seeking']) {
    document.addEventListener(kind, observe, true);
  }
  // Some players render an error inside a successful HTTP 200 document.
  const check = () => {
    if (status === 'playing' || !document.body || Array.from(document.querySelectorAll('video')).some(large)) return;
    const text = document.body.innerText.slice(0,500);
    if (/404[\s)]{1,8}oops! something went wrong|video (?:is )?(?:unavailable|not found)|no (?:playable )?sources? (?:found|available)/i.test(text)) {
      report('unavailable');
    }
  };
  for (const ms of [4000,12000,20000,30000,45000]) setTimeout(check, ms);
})();
''';

enum PlaybackStatus {
  playing,
  paused,
  stalled,
  error,
  unavailable;

  static PlaybackStatus? read(Object? value) => values.where((item) => item.name == value).firstOrNull;

  String? get problem => switch (this) {
    stalled => 'Видео долго загружается',
    error => 'Плеер сообщил об ошибке видео',
    unavailable => 'Источник не нашёл видео',
    _ => null,
  };
}
