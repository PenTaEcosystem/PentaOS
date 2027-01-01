// Nối trang PentaMusic / PentaClip với dịch vụ chạy nền của app. Trang giữ nguyên giao diện và phiên đăng nhập của nó.
(() => {
  if (window.__penta) return;
  const handlers = {}, P = window.__penta = {};
  let meta = null, last = '';
  const media = () => Array.from(document.querySelectorAll('audio,video'));
  const playing = () => media().find(m => !m.paused && !m.ended);
  const wait = async (test, ms = 12000) => {
    for (const end = Date.now() + ms; Date.now() < end;) {
      const value = test();
      if (value) return value;
      await new Promise(done => setTimeout(done, 150));
    }
    return null;
  };

  // WebView không có Media Session, nên trang tưởng không có nút trên màn hình khoá. Dựng lại để nối vào nút của Android.
  const session = {
    playbackState: 'none',
    get metadata() { return meta; },
    set metadata(value) { meta = value; report(); },
    setActionHandler(name, fn) { if (fn) handlers[name] = fn; else delete handlers[name]; },
    setPositionState() {}, setCameraActive() {}, setMicrophoneActive() {}
  };
  try { Object.defineProperty(navigator, 'mediaSession', { get: () => session, configurable: true }); } catch (_) {}
  if (typeof window.MediaMetadata !== 'function') window.MediaMetadata = function (init) { Object.assign(this, { title: '', artist: '', album: '', artwork: [] }, init); };

  function report() {
    const on = playing(), any = on || media().find(m => m.currentSrc && m.readyState > 0);
    const art = meta && meta.artwork && meta.artwork.length ? meta.artwork[meta.artwork.length - 1].src : '';
    const state = {
      playing: !!on, has: !!any,
      title: (meta && meta.title) || (any ? document.title.replace(/ - PentaClip$/, '') : ''),
      artist: (meta && meta.artist) || '',
      art: art ? new URL(art, location.href).href : ''
    };
    const text = JSON.stringify(state);
    if (text !== last) { last = text; PentaApp.event(text); }
  }
  for (const name of ['play', 'playing', 'pause', 'ended', 'emptied', 'loadedmetadata'])
    document.addEventListener(name, () => setTimeout(report, 60), true);
  setInterval(report, 5000);   // Thẻ âm thanh tạo bằng mã, không nằm trong trang, thì không có sự kiện ở trên.

  P.act = name => {
    if (handlers[name]) { handlers[name]({ action: name }); return true; }
    const m = playing() || media().find(x => x.currentSrc);
    if (name === 'play' && m) { m.play(); return true; }
    if ((name === 'pause' || name === 'stop') && m) { media().forEach(x => x.pause()); return true; }
    return false;
  };

  const musicTitle = () => (document.getElementById('player-title')?.textContent || meta?.title || '').trim();
  const signedIn = () => { if (!localStorage.getItem('penta_auth_token')) throw Error('Mở PentaMusic trên điện thoại và đăng nhập'); };
  const api = {
    async playlists() {
      signedIn();
      const res = await fetch('/api/user/playlists');
      if (!res.ok) throw Error('PentaMusic báo lỗi ' + res.status);
      const list = await res.json();
      return (Array.isArray(list) ? list : []).filter(p => p.track_count > 0 && p.name)
        .map(p => ({ key: String(p.id), title: p.name, note: p.track_count + ' bài' }));
    },
    // Bấm đúng nút phát của trang, để hàng chờ và trình phát của trang vẫn là một.
    async playlist(id) {
      const button = () => document.querySelector(`#main-playlists-grid .btn-play-all-pl[data-plid="${CSS.escape(id)}"]`);
      if (!button()) document.getElementById('nav-playlists-tab')?.click();
      const found = await wait(button);
      if (!found) throw Error('Không mở được playlist này');
      const before = musicTitle(), had = playing();
      found.click();
      await wait(() => playing() && (!had || musicTitle() !== before), 15000);
      if (!playing()) throw Error('Playlist chưa phát được');
      return musicTitle();
    },
    async step(name) {
      const had = playing(), before = musicTitle();
      if (name === 'previoustrack' && had) had.currentTime = 0;   // Trang chỉ lùi bài khi mới phát dưới 3 giây.
      signedIn();
      P.act(name);
      if (!had && !await wait(() => media().some(m => m.currentSrc), 3000)) throw Error('Chưa có bài nào. Bấm Mở playlist trước');
      await wait(() => musicTitle() !== before && playing(), 10000);
      if (!playing()) throw Error('Bài này chưa phát được');
      return musicTitle();
    },
    async video() {
      const m = await wait(() => document.querySelector('video'), 15000);
      if (!m) throw Error('Video này không mở được');
      await wait(() => m.readyState >= 2, 15000);
      if (m.paused) await m.play().catch(() => {});
      if (!await wait(() => !m.paused && m.readyState >= 2, 5000)) throw Error('Video này chưa phát được');
      return (meta && meta.title) || document.title;
    }
  };
  P.call = (ticket, name, arg) => {
    Promise.resolve().then(() => api[name](arg))
      .then(value => PentaApp.reply(ticket, true, JSON.stringify(value === undefined ? null : value)),
        error => PentaApp.reply(ticket, false, String(error && error.message || error)));
  };
  P.pip = on => {
    let style = document.getElementById('penta-pip');
    if (on && !style) {
      style = document.createElement('style');
      style.id = 'penta-pip';
      style.textContent = 'body *{visibility:hidden!important}video{visibility:visible!important;position:fixed!important;inset:0!important;width:100vw!important;height:100vh!important;z-index:2147483647!important;background:#000!important;object-fit:contain!important}';
      document.head.appendChild(style);
    } else if (!on && style) style.remove();
  };
  report();
})();
