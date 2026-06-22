// app.jsx — 旅人 交互原型：液态玻璃底栏 · 进行中播放条 · 我的侧边栏 · 规划→对话输入
const { StatusBar, HomeIndicator, Icon } = window;
const { InProgressBar, GlassDock, ChatDock, MeSidebar, HomeContent, WatchContent, CreateContent } = window;
const { TripNowPage, AlbumPage, PlaceDetail } = window;
const { useState, useRef, useEffect, useCallback } = React;

const SCREEN_W = 440, SCREEN_H = 956, SIDE_W = 320;

function initialViewFromURL() {
  if (typeof window === 'undefined') return 'home';
  const view = new URLSearchParams(window.location.search).get('view');
  return ['home', 'watch', 'create'].includes(view) ? view : 'home';
}

function PhoneFrame({ children }) {
  const [scale, setScale] = useState(1);
  useEffect(() => {
    const fit = () => {
      const m = 32;
      setScale(Math.min(1, (window.innerHeight - m) / (SCREEN_H + 14), (window.innerWidth - m) / (SCREEN_W + 14)));
    };
    fit();
    window.addEventListener('resize', fit);
    return () => window.removeEventListener('resize', fit);
  }, []);
  return (
    <div style={{ minHeight: '100vh', width: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center',
      background: 'radial-gradient(120% 90% at 50% 0%, oklch(0.95 0.012 76), oklch(0.9 0.016 72))', overflow: 'hidden' }}>
      <div data-frame style={{ width: SCREEN_W + 14, height: SCREEN_H + 14, transform: 'scale(' + scale + ')', flexShrink: 0,
        borderRadius: 53, border: '7px solid #1c1a17', background: '#1c1a17',
        boxShadow: '0 30px 70px oklch(0.35 0.03 60 / 0.35)', position: 'relative' }}>
        <div style={{ width: SCREEN_W, height: SCREEN_H, borderRadius: 46, overflow: 'hidden', position: 'relative', background: 'var(--paper)' }}>
          {children}
        </div>
      </div>
    </div>
  );
}

function App() {
  const [view, setView] = useState(initialViewFromURL);       // home | watch | create
  const [meOpen, setMeOpen] = useState(false);
  const [dragX, setDragX] = useState(null);
  const [eventIdx, setEventIdx] = useState(0);     // 进行中播放条：行程中 / 盯盘中
  const [overlay, setOverlay] = useState(null);    // null | 'trip' | 'album'
  const [detailStop, setDetailStop] = useState(null);
  const scaleRef = useRef(1);
  const g = useRef({ on: false, decided: false, horiz: false, mode: null, sx: 0, sy: 0 });
  const rootRef = useRef(null);

  // keep scaleRef in sync by reading transform of the frame
  useEffect(() => {
    const read = () => {
      const f = document.querySelector('[data-frame]');
      if (f) { const m = /scale\(([0-9.]+)\)/.exec(f.style.transform); if (m) scaleRef.current = parseFloat(m[1]); }
    };
    read();
    window.addEventListener('resize', () => setTimeout(read, 0));
    const id = setInterval(read, 500);
    return () => clearInterval(id);
  }, []);

  const onDown = useCallback((e) => {
    const sc = scaleRef.current || 1;
    const rect = rootRef.current.getBoundingClientRect();
    const relX = (e.clientX - rect.left) / sc;
    if (meOpen) g.current = { on: true, decided: false, horiz: false, mode: 'close', sx: e.clientX, sy: e.clientY };
    else if (relX < 26) g.current = { on: true, decided: false, horiz: false, mode: 'open', sx: e.clientX, sy: e.clientY };
    else g.current = { on: false };
  }, [meOpen]);

  const onMove = useCallback((e) => {
    const st = g.current; if (!st.on) return;
    const sc = scaleRef.current || 1;
    const dx = (e.clientX - st.sx) / sc, dy = (e.clientY - st.sy) / sc;
    if (!st.decided) {
      if (Math.abs(dx) > 7 || Math.abs(dy) > 7) { st.decided = true; st.horiz = Math.abs(dx) > Math.abs(dy); if (!st.horiz) { st.on = false; return; } }
      else return;
    }
    if (!st.horiz) return;
    e.preventDefault();
    const base = st.mode === 'open' ? 0 : SIDE_W;
    setDragX(Math.max(0, Math.min(SIDE_W, base + dx)));
  }, []);

  const onUp = useCallback(() => {
    const st = g.current; if (!st.on) { return; }
    if (st.decided && st.horiz && dragX != null) setMeOpen(dragX > SIDE_W * 0.4);
    g.current = { on: false };
    setDragX(null);
  }, [dragX]);

  const isCreate = view === 'create';

  return (
    <PhoneFrame>
      <div ref={rootRef} className="lr-screen" data-screen-label={view}
        onPointerDown={onDown} onPointerMove={onMove} onPointerUp={onUp} onPointerCancel={onUp}
        style={{ width: '100%', height: '100%', position: 'relative', display: 'flex', flexDirection: 'column',
          background: isCreate ? 'var(--paper-2)' : 'var(--paper)', overflow: 'hidden', touchAction: 'pan-y' }}>
        <StatusBar />

        {/* content layers — cross-fade between views */}
        <div style={{ flex: 1, position: 'relative', overflow: 'hidden' }}>
          <ViewLayer show={view === 'home'}><HomeContent onOpenMe={() => setMeOpen(true)} /></ViewLayer>
          <ViewLayer show={view === 'watch'}><WatchContent onOpenMe={() => setMeOpen(true)} /></ViewLayer>
          <ViewLayer show={isCreate} up><CreateContent /></ViewLayer>
        </div>

        {/* floating glass layer: 进行中播放条 + 底栏 */}
        <div style={{ position: 'absolute', left: 16, right: 16, bottom: 14, zIndex: 40,
          display: 'flex', flexDirection: 'column', gap: 10, pointerEvents: 'none' }}>
          <div style={{ pointerEvents: 'auto' }}>
            <InProgressBar events={['trip', 'watch']} index={eventIdx} setIndex={setEventIdx}
              onOpen={(key) => { if (key === 'trip') setOverlay('trip'); else setView('watch'); }} />
          </div>
          <div style={{ position: 'relative', pointerEvents: 'auto' }}>
            <div style={{ transition: 'opacity .26s ease', opacity: isCreate ? 0 : 1, pointerEvents: isCreate ? 'none' : 'auto' }}>
              <GlassDock active={view} onTab={(k) => setView(k)} onPlan={() => setView('create')} />
            </div>
            <div style={{ position: 'absolute', inset: 0, transition: 'opacity .26s ease', opacity: isCreate ? 1 : 0, pointerEvents: isCreate ? 'auto' : 'none' }}>
              <ChatDock onHome={() => setView('home')} onSend={() => setView('home')} />
            </div>
          </div>
        </div>
        <div style={{ position: 'absolute', bottom: 0, left: 0, right: 0, zIndex: 41, pointerEvents: 'none' }}><HomeIndicator /></div>

        {/* 我的 侧边栏 */}
        <MeSidebar open={meOpen} onClose={() => setMeOpen(false)} dragX={dragX} />

        {/* 行程中 / 专辑 全屏页 */}
        {(overlay === 'trip' || overlay === 'album') && (
          <TripNowPage onClose={() => setOverlay(null)} onAlbum={() => setOverlay('album')} onOpenStop={setDetailStop} />
        )}
        {overlay === 'album' && (
          <AlbumPage onClose={() => setOverlay('trip')} onOpenStop={setDetailStop} />
        )}

        {/* 地点详情底片 */}
        {detailStop && <PlaceDetail stop={detailStop} onClose={() => setDetailStop(null)} />}
      </div>
    </PhoneFrame>
  );
}

function ViewLayer({ show, up, children }) {
  return (
    <div style={{ position: 'absolute', inset: 0,
      transition: 'opacity .3s ease, transform .34s cubic-bezier(.32,.72,0,1)',
      opacity: show ? 1 : 0, transform: show ? 'translateY(0)' : (up ? 'translateY(16px)' : 'translateY(0)'),
      pointerEvents: show ? 'auto' : 'none' }}>
      {children}
    </div>
  );
}

ReactDOM.createRoot(document.getElementById('root')).render(<App />);
