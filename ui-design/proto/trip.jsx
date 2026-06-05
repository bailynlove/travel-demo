// trip.jsx — 行程中 · 今日行程（类播放器全屏页：Day 横滑切换 + 下滑退出）与 专辑 页
const { Icon, Photo, Badge, StatusBar } = window;
const { TRIP, tripDates, fmtDate, StopList, MiniMap, catColor } = window;
const { useState, useRef } = React;

// ───────────── 行程中：今日行程（默认今天，可横滑切换 Day，可下滑退出）─────────────
function TripNowPage({ onClose, onAlbum, onOpenStop }) {
  const dates = tripDates();
  const [dayIdx, setDayIdx] = useState(TRIP.todayIndex);
  const [dx, setDx] = useState(0);            // 横向拖拽 px
  const [dragYpx, setDragYpx] = useState(0);  // 下滑退出 px
  const [closing, setClosing] = useState(false);
  const pager = useRef(null);
  const hg = useRef({ on: false, decided: false, horiz: false, sx: 0, sy: 0, w: 1 });
  const vg = useRef({ on: false, sy: 0 });

  const reqClose = () => { setClosing(true); setTimeout(onClose, 300); };

  // 顶部把手：下滑退出
  const vDown = (e) => { vg.current = { on: true, sy: e.clientY }; };
  const vMove = (e) => { if (!vg.current.on) return; const d = e.clientY - vg.current.sy; if (d > 0) { e.preventDefault(); setDragYpx(d); } };
  const vUp = () => { if (!vg.current.on) return; vg.current.on = false; if (dragYpx > 130) reqClose(); else setDragYpx(0); };

  // 内容区：横滑切换 Day（竖向交给原生滚动）
  const hDown = (e) => { hg.current = { on: true, decided: false, horiz: false, sx: e.clientX, sy: e.clientY, w: pager.current ? pager.current.clientWidth : 1 }; };
  const hMove = (e) => {
    const st = hg.current; if (!st.on) return;
    const ddx = e.clientX - st.sx, ddy = e.clientY - st.sy;
    if (!st.decided) { if (Math.abs(ddx) > 8 || Math.abs(ddy) > 8) { st.decided = true; st.horiz = Math.abs(ddx) > Math.abs(ddy); if (!st.horiz) { st.on = false; return; } } else return; }
    if (!st.horiz) return;
    e.preventDefault();
    let v = ddx;
    if ((dayIdx === 0 && v > 0) || (dayIdx === TRIP.days.length - 1 && v < 0)) v *= 0.32; // 边界阻尼
    setDx(v);
  };
  const hUp = () => {
    const st = hg.current; if (!st.on) return; st.on = false;
    const th = st.w * 0.22;
    let n = dayIdx;
    if (dx < -th && dayIdx < TRIP.days.length - 1) n++;
    else if (dx > th && dayIdx > 0) n--;
    setDayIdx(n); setDx(0);
  };

  const tone = TRIP.days[dayIdx].tone;

  return (
    <div style={{ position: 'absolute', inset: 0, zIndex: 80,
      background: 'color-mix(in oklch, var(--' + tone + ') 9%, var(--paper))',
      transform: closing ? 'translateY(100%)' : 'translateY(' + dragYpx + 'px)',
      transition: (hg.current.on || vg.current.on)
        ? 'background .34s ease'
        : 'transform .32s cubic-bezier(.32,.72,0,1), background .34s ease',
      animation: closing ? 'none' : 'sheetUp .4s cubic-bezier(.32,.72,0,1)',
      display: 'flex', flexDirection: 'column', overflow: 'hidden',
      borderRadius: dragYpx > 0 ? '26px 26px 46px 46px' : 0,
      boxShadow: '0 -10px 40px oklch(0.3 0.03 60 / 0.2)' }}>

    <StatusBar />
    {/* 顶部把手 + 标题（下滑退出区域） */}
    <div onPointerDown={vDown} onPointerMove={vMove} onPointerUp={vUp} onPointerCancel={vUp}
      style={{ flexShrink: 0, padding: '8px 18px 6px', touchAction: 'none', cursor: 'grab' }}>
      <div style={{ width: 40, height: 5, borderRadius: 3, background: 'var(--hairline-2)', margin: '0 auto 8px' }} />
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
        <div style={{ width: 38 }} />
        <div style={{ textAlign: 'center' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, justifyContent: 'center' }}>
            <span style={{ width: 7, height: 7, borderRadius: 4, background: 'var(--brand)', boxShadow: '0 0 0 3px color-mix(in oklch,var(--brand) 22%,transparent)' }} />
            <span style={{ fontSize: 11.5, fontWeight: 700, color: 'var(--brand)', letterSpacing: '0.06em' }}>行程中</span>
          </div>
          <button onClick={onAlbum} className="lr-serif"
            style={{ background: 'none', border: 'none', cursor: 'pointer', padding: '2px 0 0',
                     fontSize: 15, fontWeight: 600, color: 'var(--ink)', display: 'block', textAlign: 'center', lineHeight: 1.3 }}>
            {TRIP.title}
          </button>
        </div>
        <button onClick={onAlbum} aria-label="专辑"
          style={{ width: 38, height: 38, borderRadius: 19, border: '1px solid var(--hairline)', background: 'var(--card)',
                   display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
          <Icon name="moreH" size={22} color="var(--ink-2)" />
        </button>
      </div>
    </div>

    {/* Day 横滑 pager（包含 DayHeader + MiniMap + 地点列表，整体滑动）*/}
    <div ref={pager} onPointerDown={hDown} onPointerMove={hMove} onPointerUp={hUp} onPointerCancel={hUp}
      style={{ flex: 1, overflow: 'hidden', position: 'relative', touchAction: 'pan-y' }}>
      <div style={{ display: 'flex', height: '100%', width: TRIP.days.length * 100 + '%',
        transform: 'translateX(calc(' + (-dayIdx * 100 / TRIP.days.length) + '% + ' + dx + 'px))',
        transition: hg.current.on ? 'none' : 'transform .34s cubic-bezier(.32,.72,0,1)' }}>
        {TRIP.days.map((day, i) => (
          <div key={i} style={{ width: (100 / TRIP.days.length) + '%', height: '100%', display: 'flex', flexDirection: 'column' }}>
            {/* 固定区：Day N + 行程标题 + 地图（列表滚动时不动）*/}
            <div style={{ flexShrink: 0, padding: '4px 18px 0' }}>
              <DayHeader day={day} idx={i} date={dates[i]} />
              <div style={{ margin: '12px 0 10px' }}><MiniMap pins={day.pins} tone={day.tone} /></div>
            </div>
            {/* 滚动区：仅地点列表 */}
            <div style={{ flex: 1, overflowY: 'auto', overflowX: 'hidden', padding: '0 18px 30px' }}>
              <StopList stops={day.stops} onOpen={onOpenStop} />
            </div>
          </div>
        ))}
      </div>
    </div>
  </div>
  );
}

function DayHeader({ day, idx, date }) {
  const isToday = idx === TRIP.todayIndex;
  return (
    <div style={{ paddingTop: 4 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
        <span style={{ fontSize: 10.5, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.12em' }}>DAY</span>
        <span className="lr-tnum lr-serif" style={{ fontSize: 27, fontWeight: 700, color: 'var(--ink)', lineHeight: 1 }}>{String(idx + 1).padStart(2, '0')}</span>
        <span style={{ fontSize: 10.5, color: 'var(--ink-3)', opacity: 0.7 }}>/ {TRIP.days.length}</span>
        {isToday && <Badge color="var(--brand)" soft={false} style={{ padding: '2px 8px' }}>今天</Badge>}
      </div>
      <h1 className="lr-serif" style={{ fontSize: 27, fontWeight: 600, margin: '7px 0 0', lineHeight: 1.15 }}>{day.theme}</h1>
      <div style={{ fontSize: 12.5, color: 'var(--ink-3)', marginTop: 6, display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, whiteSpace: 'nowrap', flexShrink: 0 }}><Icon name="calendar" size={14} color="var(--ink-3)" stroke={1.9} />{fmtDate(date)}</span>
        <span style={{ opacity: 0.5 }}>·</span>
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, whiteSpace: 'nowrap', flexShrink: 0 }}><Icon name="mapPin" size={14} color="var(--ink-3)" stroke={1.9} />{day.city}</span>
        <span style={{ opacity: 0.5 }}>·</span>
        <span style={{ whiteSpace: 'nowrap', flexShrink: 0 }}>{day.stops.length} 站</span>
      </div>
    </div>
  );
}

// ───────────── 专辑：整段旅行以连续列表呈现（像一张专辑）─────────────
function AlbumPage({ onClose, onOpenStop }) {
  const dates = tripDates();
  return (
    <div style={{ position: 'absolute', inset: 0, zIndex: 80, background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden',
      animation: 'sheetUp .4s cubic-bezier(.32,.72,0,1)' }}>
      <StatusBar />
      <div style={{ flexShrink: 0, padding: '0 16px 6px', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
        <button onClick={onClose} style={{ width: 38, height: 38, borderRadius: 19, border: '1px solid var(--hairline)', background: 'var(--card)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
          <Icon name="chevronLeft" size={22} color="var(--ink-2)" />
        </button>
        <button style={{ width: 38, height: 38, borderRadius: 19, border: '1px solid var(--hairline)', background: 'var(--card)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
          <Icon name="share" size={19} color="var(--ink-2)" />
        </button>
      </div>

      <div style={{ flex: 1, overflowY: 'auto', padding: '4px 20px 36px' }}>
        {/* 专辑封面区 */}
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', textAlign: 'center', marginBottom: 22 }}>
          <Photo label="旅行专辑封面" height={236} radius={22} tone={TRIP.coverTone} style={{ width: 236, boxShadow: '0 16px 40px oklch(0.4 0.04 50 / 0.25)' }}>
            <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(160deg, oklch(1 0 0/0.12), transparent 50%, oklch(0.25 0.04 40/0.35))' }} />
          </Photo>
          <h1 className="lr-serif" style={{ fontSize: 27, fontWeight: 600, margin: '18px 0 0' }}>{TRIP.title}</h1>
          <div style={{ fontSize: 14, color: 'var(--brand-deep)', fontWeight: 600, marginTop: 4 }}>{TRIP.subtitle}</div>
          <div className="lr-mono" style={{ fontSize: 11.5, color: 'var(--ink-3)', marginTop: 6 }}>{TRIP.meta}</div>
          <div style={{ display: 'flex', gap: 10, marginTop: 16, width: '100%' }}>
            <button style={{ flex: 1, border: 'none', background: 'var(--brand)', color: '#fff', fontFamily: 'var(--sans)', fontSize: 15, fontWeight: 600, padding: '13px', borderRadius: 14, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8, cursor: 'pointer', boxShadow: '0 6px 16px color-mix(in oklch,var(--brand) 35%,transparent)' }}>
              <Icon name="navigation" size={17} color="#fff" stroke={2.2} />开始行程
            </button>
            <button style={{ border: '1.5px solid var(--hairline-2)', background: 'var(--card)', color: 'var(--ink-2)', padding: '13px 17px', borderRadius: 14, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}><Icon name="sliders" size={18} color="var(--ink-2)" /></button>
          </div>
        </div>

        {/* 按天 连续列表（曲目表）*/}
        {TRIP.days.map((day, i) => (
          <div key={i} style={{ marginBottom: 18 }}>
            <div style={{ display: 'flex', alignItems: 'baseline', gap: 9, margin: '4px 2px 12px' }}>
              <span className="lr-serif" style={{ fontSize: 19, fontWeight: 600 }}>第 {i + 1} 天</span>
              <span style={{ fontSize: 12.5, color: 'var(--ink-3)' }}>{day.city} · {day.theme}</span>
              <span className="lr-mono" style={{ fontSize: 11, color: 'var(--ink-3)', marginLeft: 'auto' }}>{fmtDate(dates[i]).slice(0, fmtDate(dates[i]).indexOf(' '))}</span>
            </div>
            <StopList stops={day.stops} onOpen={onOpenStop} />
          </div>
        ))}
      </div>
    </div>
  );
}

if (typeof document !== 'undefined' && !document.getElementById('lr-noscroll-st')) {
  const st = document.createElement('style'); st.id = 'lr-noscroll-st';
  st.textContent = '.lr-noscroll::-webkit-scrollbar{display:none}.lr-noscroll{scrollbar-width:none}';
  document.head.appendChild(st);
}

Object.assign(window, { TripNowPage, AlbumPage });
