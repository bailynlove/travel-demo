// journal.jsx — 旅后打卡 + 游记 · 3 个方向
const { StatusBar, HomeIndicator, TabBar, Photo, Icon, Chip, Badge } = window;

// ───────────────────────── A · 打卡清单 ─────────────────────────
function JournalA() {
  const stops = [
    { n: '清水寺', t: '09:00', tone: 'terra', done: true },
    { n: '二年坂 · 三年坂', t: '11:00', tone: 'sand', done: true, open: true },
    { n: '京豆庵 汤豆腐', t: '12:30', tone: 'sage', done: true },
    { n: '伏见稻荷大社', t: '15:00', tone: 'terra', done: false },
    { n: '鸭川夜色', t: '19:00', tone: 'sky', done: false },
  ];
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      <div style={{ padding: '0 22px 6px', display: 'flex', alignItems: 'center', gap: 12, flexShrink: 0 }}>
        <div style={{ width: 40, height: 40, borderRadius: 13, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="chevronLeft" size={22} color="var(--ink-2)" /></div>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 16, fontWeight: 600 }}>打卡 · 第 3 天</div>
          <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>京都东山 · 6 月 26 日</div>
        </div>
        <span className="lr-tnum" style={{ fontSize: 13, fontWeight: 700, color: 'var(--brand-deep)' }}>3 / 5</span>
      </div>

      <div style={{ padding: '8px 22px 0', overflow: 'hidden' }}>
        {stops.map((s, i, arr) => (
          <div key={i} style={{ display: 'flex', gap: 13 }}>
            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
              <div style={{ width: 28, height: 28, borderRadius: 15, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center',
                background: s.done ? 'var(--brand)' : 'var(--card)', border: s.done ? 'none' : '1.5px solid var(--hairline-2)' }}>
                {s.done && <Icon name="check" size={16} color="#fff" stroke={2.4} />}
              </div>
              {i < arr.length - 1 && <div style={{ width: 2, flex: 1, background: 'var(--hairline-2)', minHeight: 18 }} />}
            </div>
            <div style={{ flex: 1, paddingBottom: s.open ? 12 : 16 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                <Photo label="" height={42} style={{ width: 42, flexShrink: 0 }} radius={11} tone={s.tone}><div /></Photo>
                <div style={{ flex: 1 }}>
                  <div className="lr-serif" style={{ fontSize: 16, fontWeight: 600, color: s.done ? 'var(--ink)' : 'var(--ink-3)' }}>{s.n}</div>
                  <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>{s.t}{s.done ? ' · 已打卡' : ''}</div>
                </div>
                {!s.done && <button style={{ border: '1.5px solid var(--brand)', background: 'transparent', color: 'var(--brand-deep)', fontFamily: 'var(--sans)', fontSize: 12.5, fontWeight: 600, padding: '7px 13px', borderRadius: 10 }}>打卡</button>}
              </div>
              {s.open && (
                <div style={{ marginTop: 11, background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 14, padding: 13 }}>
                  <div style={{ fontSize: 13.5, color: 'var(--ink-2)', lineHeight: 1.55 }}>石板坂道上人很多，和 <span style={{ color: 'var(--brand-deep)', fontWeight: 600 }}>@阿 May</span> 在 <span style={{ color: 'var(--terra)', fontWeight: 600 }}>@三年坂</span> 吃了抹茶可丽饼 🍵</div>
                  <div style={{ display: 'flex', gap: 8, marginTop: 11 }}>
                    <Photo label="" height={62} style={{ width: 62 }} radius={11} tone="sand"><div /></Photo>
                    <Photo label="" height={62} style={{ width: 62 }} radius={11} tone="terra"><div /></Photo>
                    <div style={{ width: 62, height: 62, borderRadius: 11, border: '1.5px dashed var(--hairline-2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name="camera" size={20} color="var(--ink-3)" /></div>
                  </div>
                </div>
              )}
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

// ───────────────────────── B · 照片批量归类 ─────────────────────────
function JournalB() {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      <div style={{ padding: '0 22px 6px', display: 'flex', alignItems: 'center', gap: 12, flexShrink: 0 }}>
        <div style={{ width: 40, height: 40, borderRadius: 13, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="chevronLeft" size={22} color="var(--ink-2)" /></div>
        <span style={{ fontSize: 16, fontWeight: 600, flex: 1 }}>整理照片</span>
        <span style={{ fontSize: 14, color: 'var(--brand-deep)', fontWeight: 600 }}>完成</span>
      </div>
      <div style={{ padding: '6px 22px 0', overflow: 'hidden' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, background: 'var(--brand-tint)', borderRadius: 14, padding: '12px 14px', marginBottom: 16 }}>
          <Icon name="sparkles" size={19} color="var(--brand-deep)" />
          <span style={{ fontSize: 13.5, color: 'var(--ink-2)', flex: 1 }}>已按 <b>拍摄位置 + 时间</b> 自动归类 <b className="lr-tnum">86</b> 张照片</span>
        </div>

        {[
          { d: '6/24 · 大阪 道顿堀', n: 12, tone: 'terra' },
          { d: '6/26 · 京都 清水寺', n: 20, tone: 'sand' },
        ].map((g, i) => (
          <div key={i} style={{ marginBottom: 16 }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 9 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}><Icon name="mapPin" size={15} color="var(--terra)" stroke={2} /><span style={{ fontSize: 13.5, fontWeight: 600 }}>{g.d}</span></div>
              <span className="lr-tnum" style={{ fontSize: 12, color: 'var(--ink-3)', flexShrink: 0, whiteSpace: 'nowrap' }}>{g.n} 张</span>
            </div>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4,1fr)', gap: 6 }}>
              {Array.from({ length: 4 }).map((_, j) => <Photo key={j} label="" height={78} radius={10} tone={g.tone}>{j === 3 ? <div style={{ position: 'absolute', inset: 0, background: 'oklch(0.3 0.02 60/0.45)', display: 'flex', alignItems: 'center', justifyContent: 'center', color: '#fff', fontWeight: 700, fontSize: 15 }} className="lr-tnum">+{g.n - 3}</div> : <div />}</Photo>)}
            </div>
          </div>
        ))}

        {/* no-GPS fallback */}
        <div style={{ background: 'var(--ochre-tint)', borderRadius: 14, padding: '13px 14px', border: '1px solid color-mix(in oklch, var(--ochre) 30%, transparent)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 7, marginBottom: 9 }}>
            <Icon name="info" size={16} color="oklch(0.55 0.1 70)" stroke={2.1} />
            <span style={{ fontSize: 13, fontWeight: 600, color: 'oklch(0.45 0.08 70)' }}>12 张无定位 · 已按时间就近匹配</span>
          </div>
          <div style={{ fontSize: 12.5, color: 'var(--ink-2)', marginBottom: 10 }}>请确认这些照片属于哪个地点：</div>
          <div style={{ display: 'flex', gap: 8 }}>
            {['二年坂', '伏见稻荷', '其它'].map((t, i) => <Chip key={t} size="sm" active={i === 0}>{t}</Chip>)}
          </div>
        </div>

        {/* privacy */}
        <div style={{ display: 'flex', alignItems: 'center', gap: 11, marginTop: 14, padding: '0 2px' }}>
          <Icon name="eye" size={17} color="var(--ink-3)" />
          <span style={{ fontSize: 12.5, color: 'var(--ink-2)', flex: 1, lineHeight: 1.45 }}>照片含精确位置，公开前自动去除位置信息</span>
          <div style={{ width: 42, height: 25, borderRadius: 13, background: 'var(--brand)', position: 'relative', flexShrink: 0 }}><div style={{ position: 'absolute', top: 2.5, right: 2.5, width: 20, height: 20, borderRadius: 10, background: '#fff' }} /></div>
        </div>
      </div>
    </div>
  );
}

// ───────────────────────── C · 游记编辑 + 一键分享 ─────────────────────────
function JournalC() {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      <div style={{ padding: '0 22px 10px', display: 'flex', alignItems: 'center', gap: 12, flexShrink: 0 }}>
        <div style={{ width: 40, height: 40, borderRadius: 13, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="chevronLeft" size={22} color="var(--ink-2)" /></div>
        <span style={{ fontSize: 16, fontWeight: 600, flex: 1 }}>游记</span>
        <Badge color="var(--ink-3)">草稿</Badge>
      </div>

      <div style={{ flex: 1, overflow: 'hidden' }}>
        {/* cover with location stamp */}
        <div style={{ margin: '0 22px' }}>
          <Photo label="封面照片" height={150} radius={16} tone="terra">
            <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, transparent 50%, oklch(0.25 0.04 40/0.45))' }} />
            <div style={{ position: 'absolute', bottom: 12, left: 12, background: 'oklch(0.2 0.02 60/0.55)', backdropFilter: 'blur(6px)', borderRadius: 11, padding: '8px 11px', color: '#fff', display: 'flex', alignItems: 'center', gap: 9 }}>
              <Icon name="mapPin" size={18} color="#fff" stroke={2} />
              <div>
                <div className="lr-serif" style={{ fontSize: 13.5, fontWeight: 600, lineHeight: 1.2 }}>京都 · 清水寺</div>
                <div className="lr-mono" style={{ fontSize: 9.5, opacity: 0.85 }}>34.9948°N 135.785°E · 6.26</div>
              </div>
            </div>
            <div style={{ position: 'absolute', top: 10, right: 10 }}><Badge color="#fff" soft={false} style={{ background: 'oklch(0.3 0.02 60/0.5)', backdropFilter: 'blur(6px)' }}>地点烙印</Badge></div>
          </Photo>
        </div>

        <div style={{ padding: '14px 22px 0' }}>
          <div className="lr-serif" style={{ fontSize: 23, fontWeight: 600, marginBottom: 8 }}>京都，慢走东山</div>
          <div style={{ fontSize: 14, color: 'var(--ink-2)', lineHeight: 1.65, textWrap: 'pretty' }}>
            清晨人少，沿石板坂道一路向上。和 <span style={{ color: 'var(--brand-deep)', fontWeight: 600 }}>@阿 May</span> 在 <span style={{ color: 'var(--terra)', fontWeight: 600 }}>@二年坂</span> 喝了碗汤豆腐，午后去 <span style={{ color: 'var(--terra)', fontWeight: 600 }}>@伏见稻荷</span> 追日落。
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 7, marginTop: 13 }}>
            <Photo label="" height={84} radius={11} tone="sand"><div /></Photo>
            <Photo label="" height={84} radius={11} tone="sage"><div /></Photo>
          </div>
        </div>
      </div>

      {/* share bar */}
      <div style={{ borderTop: '1px solid var(--hairline)', background: 'var(--card)', padding: '12px 22px 0' }}>
        <div style={{ fontSize: 11.5, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.1em', marginBottom: 10 }}>一键拼图分享</div>
        <div style={{ display: 'flex', gap: 10, marginBottom: 12 }}>
          {[['网格', 'image'], ['拼贴', 'layers'], ['时间线', 'clock'], ['地图路线', 'route']].map(([t, ic], i) => (
            <div key={t} style={{ flex: 1, textAlign: 'center' }}>
              <div style={{ aspectRatio: '1', borderRadius: 13, marginBottom: 5, display: 'flex', alignItems: 'center', justifyContent: 'center',
                background: i === 3 ? 'var(--brand-tint)' : 'var(--paper-2)', border: i === 3 ? '1.5px solid var(--brand)' : '1px solid var(--hairline)' }}>
                <Icon name={ic} size={23} color={i === 3 ? 'var(--brand-deep)' : 'var(--ink-2)'} />
              </div>
              <span style={{ fontSize: 11, color: i === 3 ? 'var(--brand-deep)' : 'var(--ink-3)', fontWeight: i === 3 ? 600 : 500 }}>{t}</span>
            </div>
          ))}
        </div>
        <button style={{ width: '100%', border: 'none', background: 'var(--brand)', color: '#fff', fontFamily: 'var(--sans)', fontSize: 15, fontWeight: 600, padding: '14px', borderRadius: 14, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}><Icon name="share" size={17} color="#fff" stroke={2} />生成并分享</button>
        <HomeIndicator />
      </div>
    </div>
  );
}

Object.assign(window, { JournalA, JournalB, JournalC });
