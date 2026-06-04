// decide.jsx — 旅途中 · 实时重规划 + 决策辅助 · 3 个方向
const { StatusBar, HomeIndicator, Photo, Icon, Chip, Badge } = window;

// ───────────────────────── A · 方案对比 ─────────────────────────
function DecideA() {
  const opts = [
    { tag: '推荐', rec: true, name: '方案 A · 保清水寺，舍景山', save: '省 1.5h',
      pts: [['check', '仍可赶上伏见稻荷日落'], ['check', '步行更少，节奏轻松'], ['x', '本次错过景山夜景']] },
    { name: '方案 B · 两个都去', save: '压缩午餐 30 分',
      pts: [['check', '景点全保留'], ['x', '伏见稻荷可能错过日落'], ['x', '全天偏赶'] ] },
  ];
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      <div style={{ padding: '0 20px 6px', display: 'flex', alignItems: 'center', gap: 12, flexShrink: 0 }}>
        <div style={{ width: 40, height: 40, borderRadius: 13, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="chevronLeft" size={22} color="var(--ink-2)" /></div>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 16, fontWeight: 600 }}>决策助手</div>
          <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>京都 · 第 3 天 14:20</div>
        </div>
        <Badge color="var(--terra)"><Icon name="clock" size={12} color="var(--terra)" stroke={2} />快速</Badge>
      </div>

      <div style={{ padding: '8px 20px 0', overflow: 'hidden' }}>
        <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 16, padding: '13px 15px', marginBottom: 16 }}>
          <div style={{ fontSize: 12, color: 'var(--ink-3)', marginBottom: 3 }}>你的问题</div>
          <div className="lr-serif" style={{ fontSize: 16.5, fontWeight: 600, lineHeight: 1.5 }}>时间不太够，故宫和景山只能去一个，怎么选？</div>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 13 }}>
          {opts.map((o, i) => (
            <div key={i} style={{ borderRadius: 18, padding: '15px 16px', position: 'relative',
              background: o.rec ? 'var(--brand-tint)' : 'var(--card)', border: o.rec ? '1.5px solid var(--brand)' : '1px solid var(--hairline)' }}>
              {o.rec && <div style={{ position: 'absolute', top: -10, left: 16 }}><Badge color="var(--brand)" soft={false}><Icon name="sparkles" size={12} color="#fff" stroke={2} />推荐</Badge></div>}
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', marginBottom: 11 }}>
                <div className="lr-serif" style={{ fontSize: 16.5, fontWeight: 600 }}>{o.name}</div>
                <span className="lr-tnum" style={{ fontSize: 12.5, fontWeight: 700, color: o.rec ? 'var(--brand-deep)' : 'var(--ink-2)', flexShrink: 0, marginLeft: 8, whiteSpace: 'nowrap' }}>{o.save}</span>
              </div>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 7 }}>
                {o.pts.map(([ic, t], j) => (
                  <div key={j} style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 13.5, color: ic === 'x' ? 'var(--ink-3)' : 'var(--ink-2)' }}>
                    <Icon name={ic === 'x' ? 'x' : 'check'} size={15} color={ic === 'x' ? 'var(--terra)' : 'var(--brand)'} stroke={2.3} />{t}
                  </div>
                ))}
              </div>
              <button style={{ width: '100%', marginTop: 13, border: o.rec ? 'none' : '1.5px solid var(--hairline-2)', background: o.rec ? 'var(--brand)' : 'transparent',
                color: o.rec ? '#fff' : 'var(--ink)', fontFamily: 'var(--sans)', fontSize: 14.5, fontWeight: 600, padding: '12px', borderRadius: 13 }}>
                采用此方案
              </button>
            </div>
          ))}
        </div>
        <div style={{ fontSize: 11, color: 'var(--ink-3)', textAlign: 'center', marginTop: 14 }}>建议仅供参考，由你做最终决定</div>
      </div>
    </div>
  );
}

// ───────────────────────── B · 实时重规划 + diff ─────────────────────────
function DecideB() {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <div style={{ position: 'relative', height: 300, flexShrink: 0, background: 'radial-gradient(circle at 40% 40%, oklch(0.85 0.04 150), oklch(0.74 0.05 152))' }}>
        <StatusBar dark />
        <div style={{ position: 'absolute', top: 56, left: 20 }}><div style={{ width: 40, height: 40, borderRadius: 13, background: 'oklch(1 0 0/0.2)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="chevronLeft" size={22} color="#fff" /></div></div>
        <div style={{ position: 'absolute', inset: 0, backgroundImage: 'repeating-linear-gradient(90deg, oklch(0 0 0/0.05) 0 1px, transparent 1px 30px), repeating-linear-gradient(0deg, oklch(0 0 0/0.05) 0 1px, transparent 1px 30px)' }} />
        <svg style={{ position: 'absolute', inset: 0 }} width="100%" height="100%" viewBox="0 0 440 300" preserveAspectRatio="none" fill="none">
          <path d="M110 110 C 170 130, 210 120, 250 150" stroke="var(--brand-deep)" strokeWidth="3" strokeDasharray="2 9" strokeLinecap="round" />
          <path d="M250 150 C 290 175, 300 220, 330 235" stroke="var(--terra)" strokeWidth="3" strokeDasharray="2 9" strokeLinecap="round" />
        </svg>
        {[[110, 110, '1', 'var(--brand)'], [250, 150, '2', 'var(--brand)'], [330, 235, '3', 'var(--terra)']].map(([x, y, n, c], i) => (
          <div key={i} style={{ position: 'absolute', left: x, top: y, transform: 'translate(-50%,-50%)', width: 26, height: 26, borderRadius: 14, background: c, color: '#fff', fontSize: 13, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', border: '3px solid #fff', boxShadow: '0 3px 8px rgba(0,0,0,.25)' }}>{n}</div>
        ))}
        <div style={{ position: 'absolute', top: 60, right: 20 }}><Badge color="#fff" soft={false} style={{ background: 'var(--terra)' }}><Icon name="route" size={12} color="#fff" stroke={2} />已重新规划</Badge></div>
      </div>

      <div style={{ flex: 1, marginTop: -22, background: 'var(--paper)', borderRadius: '26px 26px 0 0', padding: '14px 22px 0', overflow: 'hidden' }}>
        <div style={{ width: 38, height: 5, borderRadius: 3, background: 'var(--hairline-2)', margin: '0 auto 14px' }} />
        <h2 className="lr-serif" style={{ fontSize: 20, fontWeight: 600, margin: '0 0 14px' }}>已为你调整下午路线</h2>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          {[
            { ic: 'x', c: 'var(--terra)', bg: 'var(--terra-tint)', a: '删除', b: '景山公园', s: '时间不够' },
            { ic: 'plus', c: 'var(--brand)', bg: 'var(--brand-tint)', a: '新增', b: '南锣鼓巷', s: '顺路 · 步行 8 分' },
            { ic: 'route', c: 'var(--ink-2)', bg: 'var(--paper-2)', a: '顺序', b: '先故宫后晚餐', s: '更省时' },
          ].map((d, i) => (
            <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 12, background: d.bg, borderRadius: 14, padding: '12px 14px' }}>
              <Icon name={d.ic} size={18} color={d.c} stroke={2.2} />
              <div style={{ flex: 1 }}>
                <div style={{ fontSize: 14.5, fontWeight: 600 }}><span style={{ color: d.c }}>{d.a}</span> · {d.b}</div>
                <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 1 }}>{d.s}</div>
              </div>
            </div>
          ))}
        </div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 12, color: 'var(--ink-3)', marginTop: 14, padding: '0 2px' }}>
          <Icon name="check" size={14} color="var(--brand)" stroke={2.2} />已记录这次调整，下次会更懂你的偏好
        </div>
        <div style={{ display: 'flex', gap: 11, marginTop: 12 }}>
          <button style={{ flex: 1, border: '1.5px solid var(--hairline-2)', background: 'var(--card)', color: 'var(--ink)', fontFamily: 'var(--sans)', fontSize: 14.5, fontWeight: 600, padding: '14px', borderRadius: 14 }}>撤销</button>
          <button style={{ flex: 1.6, border: 'none', background: 'var(--brand)', color: '#fff', fontFamily: 'var(--sans)', fontSize: 14.5, fontWeight: 600, padding: '14px', borderRadius: 14 }}>采用新路线</button>
        </div>
      </div>
    </div>
  );
}

// ───────────────────────── C · 快速模式浮层 ─────────────────────────
function DecideC() {
  const cards = [
    { name: '继续逛', rec: true, big: '+45 分', sub: '错过日落，晚餐顺延', tone: 'green' },
    { name: '现在走', big: '准时', sub: '赶上伏见稻荷日落', tone: 'terra' },
  ];
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: '#1c1a17', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <div style={{ position: 'relative', flex: 1, background: 'radial-gradient(circle at 50% 30%, oklch(0.5 0.04 152), oklch(0.36 0.03 150))' }}>
        <StatusBar dark />
        <div style={{ position: 'absolute', inset: 0, backgroundImage: 'repeating-linear-gradient(90deg, oklch(1 0 0/0.05) 0 1px, transparent 1px 32px), repeating-linear-gradient(0deg, oklch(1 0 0/0.05) 0 1px, transparent 1px 32px)' }} />
        <div style={{ position: 'absolute', left: '50%', top: 150, transform: 'translate(-50%,-50%)' }}>
          <div style={{ width: 30, height: 30, borderRadius: 16, background: 'var(--terra)', border: '3px solid #fff', boxShadow: '0 3px 10px rgba(0,0,0,.4)' }} />
        </div>
      </div>

      {/* floating decision sheet */}
      <div style={{ background: 'var(--paper)', borderRadius: '26px 26px 0 0', padding: '16px 22px 0', boxShadow: '0 -10px 40px rgba(0,0,0,.3)' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 9, marginBottom: 4 }}>
          <div style={{ width: 30, height: 30, borderRadius: 10, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="sparkles" size={17} color="var(--brand-deep)" /></div>
          <span style={{ fontSize: 13, fontWeight: 600, color: 'var(--ink-2)' }}>拿不准？我帮你比一下</span>
        </div>
        <h2 className="lr-serif" style={{ fontSize: 19, fontWeight: 600, margin: '8px 0 14px' }}>清水寺还没逛完，要继续吗？</h2>
        <div style={{ display: 'flex', gap: 12 }}>
          {cards.map((c, i) => (
            <div key={i} style={{ flex: 1, borderRadius: 16, padding: '15px 14px', position: 'relative', textAlign: 'center',
              background: c.rec ? 'var(--brand-tint)' : 'var(--card)', border: c.rec ? '1.5px solid var(--brand)' : '1px solid var(--hairline)' }}>
              {c.rec && <div style={{ position: 'absolute', top: -10, left: '50%', transform: 'translateX(-50%)' }}><Badge color="var(--brand)" soft={false}>推荐</Badge></div>}
              <div style={{ fontSize: 13.5, fontWeight: 600, marginBottom: 6 }}>{c.name}</div>
              <div className="lr-tnum lr-serif" style={{ fontSize: 24, fontWeight: 700, color: c.tone === 'green' ? 'var(--brand-deep)' : 'var(--terra)' }}>{c.big}</div>
              <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 5, lineHeight: 1.4, textWrap: 'pretty' }}>{c.sub}</div>
            </div>
          ))}
        </div>
        <button style={{ width: '100%', marginTop: 14, border: 'none', background: 'var(--brand)', color: '#fff', fontFamily: 'var(--sans)', fontSize: 15, fontWeight: 600, padding: '15px', borderRadius: 15 }}>就按「继续逛」调整行程</button>
        <HomeIndicator />
      </div>
    </div>
  );
}

Object.assign(window, { DecideA, DecideB, DecideC });
