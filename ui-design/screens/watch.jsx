// watch.jsx — 盯盘与价格预测：折线 + 阴影预测区间 + 建议下单时段 · 3 个方向
const { StatusBar, HomeIndicator, TabBar, Photo, Icon, Chip, Badge } = window;

// ── price-trend chart with shaded prediction band + buy window ────────────
function TrendChart({ w = 392, h = 184 }) {
  const hist = [560, 548, 572, 540, 520, 535, 510, 498, 505, 488, 476, 492, 470, 455, 462, 448, 440, 452, 438];
  const pred = [438, 433, 440, 449, 458, 472, 486, 480, 492, 506, 515, 520];
  const band = 28;
  const N = hist.length + pred.length - 1; // shared joint
  const padL = 8, padR = 8, padT = 14, padB = 26;
  const lo = 400, hi = 590;
  const x = (i) => padL + (i / (N)) * (w - padL - padR);
  const y = (p) => padT + (1 - (p - lo) / (hi - lo)) * (h - padT - padB);
  const histPts = hist.map((p, i) => [x(i), y(p)]);
  const predPts = pred.map((p, i) => [x(hist.length - 1 + i), y(p)]);
  const line = (pts) => pts.map((p, i) => (i ? 'L' : 'M') + p[0].toFixed(1) + ' ' + p[1].toFixed(1)).join(' ');
  const bandUp = pred.map((p, i) => [x(hist.length - 1 + i), y(p + band)]);
  const bandDn = pred.map((p, i) => [x(hist.length - 1 + i), y(p - band)]);
  const bandPath = line(bandUp) + ' ' + bandDn.slice().reverse().map((p) => 'L' + p[0].toFixed(1) + ' ' + p[1].toFixed(1)).join(' ') + ' Z';
  // buy window: predicted-low region (joint .. +3 days)
  const bwX0 = x(hist.length - 1), bwX1 = x(hist.length - 1 + 3);
  const nowPt = histPts[histPts.length - 1];
  return (
    <svg viewBox={`0 0 ${w} ${h}`} width="100%" style={{ display: 'block' }}>
      {[450, 500, 550].map((p) => (
        <g key={p}>
          <line x1={padL} y1={y(p)} x2={w - padR} y2={y(p)} stroke="var(--hairline)" strokeWidth="1" strokeDasharray="2 5" />
          <text x={w - padR} y={y(p) - 3} textAnchor="end" fontSize="9" fill="var(--ink-3)" fontFamily="var(--mono)">¥{p}</text>
        </g>
      ))}
      {/* buy window */}
      <rect x={bwX0} y={padT} width={bwX1 - bwX0} height={h - padT - padB} fill="var(--brand)" opacity="0.10" />
      <rect x={bwX0} y={padT} width={bwX1 - bwX0} height={h - padT - padB} fill="none" stroke="var(--brand)" strokeWidth="1" strokeDasharray="3 3" opacity="0.5" />
      {/* prediction band */}
      <path d={bandPath} fill="var(--terra)" opacity="0.13" />
      {/* history line */}
      <path d={line(histPts)} fill="none" stroke="var(--ink)" strokeWidth="2.4" strokeLinejoin="round" strokeLinecap="round" />
      {/* prediction median */}
      <path d={line(predPts)} fill="none" stroke="var(--terra)" strokeWidth="2.4" strokeDasharray="1 6" strokeLinejoin="round" strokeLinecap="round" />
      {/* now dot */}
      <circle cx={nowPt[0]} cy={nowPt[1]} r="4.5" fill="var(--brand)" stroke="#fff" strokeWidth="2" />
      <text x={(bwX0 + bwX1) / 2} y={h - 9} textAnchor="middle" fontSize="9.5" fill="var(--brand-deep)" fontWeight="700" fontFamily="var(--sans)">建议下单</text>
      <text x={padL + 2} y={h - 9} fontSize="9" fill="var(--ink-3)" fontFamily="var(--mono)">近 18 天</text>
      <text x={w - padR - 2} y={h - 9} textAnchor="end" fontSize="9" fill="var(--ink-3)" fontFamily="var(--mono)">预测 12 天</text>
    </svg>
  );
}

function Spark({ data, up, w = 88, h = 36 }) {
  const lo = Math.min(...data), hi = Math.max(...data) || 1;
  const x = (i) => (i / (data.length - 1)) * w;
  const y = (p) => h - ((p - lo) / (hi - lo || 1)) * (h - 6) - 3;
  const d = data.map((p, i) => (i ? 'L' : 'M') + x(i).toFixed(1) + ' ' + y(p).toFixed(1)).join(' ');
  const col = up ? 'var(--terra)' : 'var(--brand)';
  return (
    <svg viewBox={`0 0 ${w} ${h}`} width={w} height={h}>
      <path d={d + ` L${w} ${h} L0 ${h} Z`} fill={col} opacity="0.10" />
      <path d={d} fill="none" stroke={col} strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" />
    </svg>
  );
}

// ───────────────────────── A · 价格预测详情 ─────────────────────────
function WatchA() {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      <div style={{ padding: '0 20px 6px', display: 'flex', alignItems: 'center', gap: 12, flexShrink: 0 }}>
        <div style={{ width: 40, height: 40, borderRadius: 13, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="chevronLeft" size={22} color="var(--ink-2)" /></div>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 16, fontWeight: 600 }}>上海 → 大阪</div>
          <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>单程 · 6.24 · 经济舱</div>
        </div>
        <Badge color="var(--brand)"><Icon name="gauge" size={12} color="var(--brand)" stroke={2} />盯盘中</Badge>
      </div>

      <div style={{ padding: '10px 20px 0', overflow: 'hidden' }}>
        {/* price summary */}
        <div style={{ display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between', marginBottom: 4 }}>
          <div>
            <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>当前价</div>
            <div className="lr-tnum" style={{ fontSize: 36, fontWeight: 700, letterSpacing: '-0.01em', lineHeight: 1.1 }}>¥438</div>
          </div>
          <div style={{ textAlign: 'right' }}>
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, color: 'var(--brand-deep)', fontWeight: 600, fontSize: 14, whiteSpace: 'nowrap' }}><Icon name="trendingDown" size={16} color="var(--brand-deep)" stroke={2.2} />较昨日 ¥220</span>
            <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 3, whiteSpace: 'nowrap' }}>近 30 天最低 ¥438</div>
          </div>
        </div>

        <div style={{ background: 'var(--card)', borderRadius: 18, border: '1px solid var(--hairline)', padding: '14px 12px 6px', margin: '12px 0' }}>
          <TrendChart />
          <div style={{ display: 'flex', gap: 16, justifyContent: 'center', padding: '8px 0 4px', borderTop: '1px solid var(--hairline)', marginTop: 6 }}>
            {[['历史价', 'var(--ink)', false], ['预测中值', 'var(--terra)', true], ['波动区间', 'var(--terra)', 'band'], ['建议下单', 'var(--brand)', 'box']].map(([t, c, k]) => (
              <span key={t} style={{ display: 'flex', alignItems: 'center', gap: 5, fontSize: 11, color: 'var(--ink-2)' }}>
                <span style={{ width: 14, height: k === 'band' ? 8 : 0, borderRadius: 2, background: k === 'band' ? 'color-mix(in oklch,' + c + ' 22%, transparent)' : 'transparent', borderTop: k === 'band' ? 'none' : (k === true ? '2px dashed ' + c : '2px solid ' + c), display: 'inline-block' }} />{t}
              </span>
            ))}
          </div>
        </div>

        {/* recommendation */}
        <div style={{ display: 'flex', gap: 11, background: 'var(--brand-tint)', borderRadius: 16, padding: '14px 15px', border: '1px solid var(--brand-tint-2)' }}>
          <Icon name="sparkles" size={20} color="var(--brand-deep)" style={{ marginTop: 1 }} />
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 14.5, fontWeight: 600, color: 'var(--brand-deep)' }}>建议 6/12–6/15 下单 · 置信度 中</div>
            <div style={{ fontSize: 13, color: 'var(--ink-2)', lineHeight: 1.55, marginTop: 3, textWrap: 'pretty' }}>未来 7 天大概率在 <span className="lr-tnum">¥438–¥520</span> 波动，临近出行通常回升。</div>
          </div>
        </div>

        <div style={{ display: 'flex', gap: 11, marginTop: 12 }}>
          <button style={{ flex: 1, border: '1.5px solid var(--hairline-2)', background: 'var(--card)', color: 'var(--ink)', fontFamily: 'var(--sans)', fontSize: 14.5, fontWeight: 600, padding: '14px', borderRadius: 14, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7 }}><Icon name="target" size={17} color="var(--ink-2)" />设目标价</button>
          <button style={{ flex: 1.4, border: 'none', background: 'var(--brand)', color: '#fff', fontFamily: 'var(--sans)', fontSize: 14.5, fontWeight: 600, padding: '14px', borderRadius: 14, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7 }}>去官方渠道下单<Icon name="arrowUpRight" size={16} color="#fff" stroke={2.2} /></button>
        </div>
        <div style={{ fontSize: 10.5, color: 'var(--ink-3)', lineHeight: 1.5, marginTop: 11, textWrap: 'pretty' }}>
          预测仅供参考，不构成购买建议。价格受航司调价、节假日等多因素影响，Freego 不对准确性负责。
        </div>
      </div>
    </div>
  );
}

// ───────────────────────── B · 盯盘列表 ─────────────────────────
function WatchB() {
  const items = [
    { ic: 'plane', t: '上海 → 大阪', s: '机票 · 6.24', price: '¥438', delta: '↓ ¥220', up: false, data: [560, 540, 520, 505, 488, 470, 455, 440, 438], tag: '建议下单', tc: 'var(--brand)' },
    { ic: 'bed', t: 'MIMARU 京都', s: '住宿 · 3 晚', price: '¥1,860', delta: '↑ ¥140', up: true, data: [1600, 1650, 1700, 1720, 1780, 1800, 1860], tag: '价格回升', tc: 'var(--terra)' },
    { ic: 'mapPin', t: '环球影城门票', s: '门票 · 1 日券', price: '¥520', delta: '持平', up: false, data: [520, 518, 522, 520, 519, 520, 520], tag: '已达目标价', tc: 'var(--brand)' },
  ];
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      <div style={{ flex: 1, overflow: 'hidden' }}>
        <div style={{ padding: '4px 24px 16px', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <div>
            <h1 className="lr-serif" style={{ fontSize: 26, fontWeight: 600, margin: 0 }}>盯盘</h1>
            <div style={{ fontSize: 13, color: 'var(--ink-3)', marginTop: 2 }}>关西の初夏 · 3 项监控中</div>
          </div>
          <div style={{ width: 42, height: 42, borderRadius: 14, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="plus" size={22} color="var(--brand-deep)" stroke={2.1} /></div>
        </div>

        <div style={{ margin: '0 24px 16px', background: 'var(--brand)', borderRadius: 18, padding: '16px 18px', color: '#fff', display: 'flex', alignItems: 'center', gap: 13 }}>
          <div style={{ width: 42, height: 42, borderRadius: 13, background: 'oklch(1 0 0/0.2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name="trendingDown" size={22} color="#fff" stroke={2.1} /></div>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 15, fontWeight: 600 }}>本次旅行已为你省下 ¥360</div>
            <div style={{ fontSize: 12.5, opacity: 0.9, marginTop: 1 }}>2 项处于建议下单时段</div>
          </div>
        </div>

        <div style={{ padding: '0 24px', display: 'flex', flexDirection: 'column', gap: 12 }}>
          {items.map((it, i) => (
            <div key={i} style={{ background: 'var(--card)', borderRadius: 18, border: '1px solid var(--hairline)', padding: 14, display: 'flex', alignItems: 'center', gap: 13 }}>
              <div style={{ width: 44, height: 44, borderRadius: 13, background: 'var(--paper-2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name={it.ic} size={22} color="var(--ink-2)" /></div>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: 15, fontWeight: 600 }}>{it.t}</div>
                <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 1 }}>{it.s}</div>
                <div style={{ marginTop: 5 }}><Badge color={it.tc}>{it.tag}</Badge></div>
              </div>
              <div style={{ textAlign: 'right' }}>
                <Spark data={it.data} up={it.up} />
                <div className="lr-tnum" style={{ fontSize: 16, fontWeight: 700, marginTop: 2 }}>{it.price}</div>
                <div className="lr-tnum" style={{ fontSize: 11.5, fontWeight: 600, color: it.up ? 'var(--terra)' : 'var(--brand-deep)' }}>{it.delta}</div>
              </div>
            </div>
          ))}
        </div>
      </div>
      <TabBar active="watch" />
    </div>
  );
}

// ───────────────────────── C · 低价日历 ─────────────────────────
function WatchC() {
  // price heat for a month; lower = greener
  const days = Array.from({ length: 35 }, (_, i) => {
    const d = i - 2; // offset so month starts mid-week
    if (d < 1 || d > 30) return null;
    const base = 520 + Math.round(Math.sin(d / 3) * 60 + (d > 22 ? (d - 22) * 14 : 0));
    return { d, p: base };
  });
  const tone = (p) => p <= 460 ? 'var(--brand)' : p <= 520 ? 'oklch(0.78 0.06 130)' : p <= 580 ? 'var(--ochre)' : 'var(--terra)';
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      <div style={{ padding: '0 22px 6px', display: 'flex', alignItems: 'center', gap: 12, flexShrink: 0 }}>
        <div style={{ width: 40, height: 40, borderRadius: 13, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="chevronLeft" size={22} color="var(--ink-2)" /></div>
        <span style={{ fontSize: 16, fontWeight: 600, flex: 1 }}>低价日历 · 上海→大阪</span>
        <Icon name="info" size={20} color="var(--ink-3)" />
      </div>
      <div style={{ padding: '8px 22px 0', overflow: 'hidden' }}>
        <div style={{ display: 'flex', alignItems: 'baseline', gap: 10, marginBottom: 4 }}>
          <h2 className="lr-serif" style={{ fontSize: 21, fontWeight: 600, margin: 0 }}>六月</h2>
          <span style={{ fontSize: 13, color: 'var(--ink-3)' }}>颜色越绿越便宜</span>
        </div>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(7,1fr)', gap: 6, margin: '14px 0 8px' }}>
          {['一', '二', '三', '四', '五', '六', '日'].map((d) => <div key={d} style={{ textAlign: 'center', fontSize: 11, color: 'var(--ink-3)', fontWeight: 600 }}>{d}</div>)}
          {days.map((c, i) => c ? (
            <div key={i} style={{ aspectRatio: '1', borderRadius: 11, background: 'color-mix(in oklch, ' + tone(c.p) + ' 16%, var(--card))',
              border: c.d === 12 ? '2px solid var(--brand)' : '1px solid var(--hairline)', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', position: 'relative' }}>
              <span className="lr-tnum" style={{ fontSize: 13, fontWeight: 600 }}>{c.d}</span>
              <span className="lr-tnum" style={{ fontSize: 9, color: tone(c.p), fontWeight: 700 }}>{c.p}</span>
              {c.d === 12 && <span style={{ position: 'absolute', top: -7, right: -5, width: 16, height: 16, borderRadius: 8, background: 'var(--brand)', color: '#fff', fontSize: 9, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="check" size={10} color="#fff" stroke={3} /></span>}
            </div>
          ) : <div key={i} />)}
        </div>
        <div style={{ display: 'flex', gap: 11, background: 'var(--brand-tint)', borderRadius: 16, padding: '14px 15px', border: '1px solid var(--brand-tint-2)', marginTop: 10 }}>
          <Icon name="sparkles" size={19} color="var(--brand-deep)" style={{ marginTop: 1 }} />
          <div style={{ fontSize: 13.5, color: 'var(--ink-2)', lineHeight: 1.55, textWrap: 'pretty' }}>
            <span style={{ fontWeight: 600, color: 'var(--brand-deep)' }}>6/12 周四最低 ¥440</span>，比周末均价低约 ¥120。置信度 中，仅供参考。
          </div>
        </div>
      </div>
    </div>
  );
}

Object.assign(window, { WatchA, WatchB, WatchC });
