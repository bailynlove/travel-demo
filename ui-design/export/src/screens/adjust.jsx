// adjust.jsx — 变更对话：旅途中调整行程 · 2 个方向
const { StatusBar, HomeIndicator, Photo, Icon, Chip, Badge } = window;

// ───────────────────────── A · 全屏对话 ─────────────────────────
function AdjustA() {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper-2)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      {/* header */}
      <div style={{ padding: '0 20px 10px', display: 'flex', alignItems: 'center', gap: 12, flexShrink: 0 }}>
        <div style={{ width: 40, height: 40, borderRadius: 13, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <Icon name="x" size={20} color="var(--ink-2)" stroke={2} />
        </div>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 16, fontWeight: 600 }}>调整行程</div>
          <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>第 3 天 · 京都东山</div>
        </div>
        <Badge color="var(--brand)"><Icon name="gauge" size={12} color="var(--brand)" stroke={2} />盯盘已暂停</Badge>
      </div>

      {/* context card */}
      <div style={{ margin: '0 20px 14px', background: 'var(--card)', borderRadius: 16, padding: '12px 14px', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', gap: 12, flexShrink: 0 }}>
        <div style={{ width: 38, height: 38, borderRadius: 12, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
          <Icon name="clock" size={19} color="var(--brand-deep)" stroke={2} />
        </div>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 13.5, fontWeight: 600 }}>当前：清水寺 · 14:20</div>
          <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 1 }}>原计划 13:30 离开 · 已超 50 分钟</div>
        </div>
        <div style={{ width: 10, height: 10, borderRadius: 6, background: 'var(--terra)', boxShadow: '0 0 0 3px color-mix(in oklch, var(--terra) 25%, transparent)' }} />
      </div>

      {/* chat */}
      <div style={{ flex: 1, padding: '0 20px', display: 'flex', flexDirection: 'column', gap: 16, overflow: 'hidden' }}>
        {/* AI opener */}
        <div style={{ display: 'flex', gap: 10, alignItems: 'flex-start' }}>
          <div style={{ width: 32, height: 32, borderRadius: 11, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
            <Icon name="sparkles" size={17} color="var(--brand-deep)" />
          </div>
          <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: '4px 18px 18px 18px', padding: '13px 15px', maxWidth: 300 }}>
            <div style={{ fontSize: 14.5, lineHeight: 1.55, color: 'var(--ink)' }}>
              看起来清水寺逛得比预期久 😊 后面怎么调？说说发生了什么。
            </div>
          </div>
        </div>

        {/* quick chips */}
        <div style={{ paddingLeft: 42, display: 'flex', flexWrap: 'wrap', gap: 8 }}>
          {['多逛了约 1 小时', '有个地方关门了', '太累想少一站', '天气变差了'].map((t, i) => (
            <Chip key={t} size="sm" active={i === 0}>{t}</Chip>
          ))}
        </div>

        {/* user reply */}
        <div style={{ display: 'flex', justifyContent: 'flex-end' }}>
          <div style={{ background: 'var(--brand)', color: '#fff', borderRadius: '18px 4px 18px 18px', padding: '12px 16px', maxWidth: 290 }}>
            <div style={{ fontSize: 14.5, lineHeight: 1.55 }}>多逛了约 1 小时，现在 14:20，还想去伏见稻荷追日落</div>
          </div>
        </div>

        {/* AI diff response */}
        <div style={{ display: 'flex', gap: 10, alignItems: 'flex-start' }}>
          <div style={{ width: 32, height: 32, borderRadius: 11, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
            <Icon name="sparkles" size={17} color="var(--brand-deep)" />
          </div>
          <div style={{ flex: 1 }}>
            <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: '4px 18px 18px 18px', padding: '14px 15px', marginBottom: 10 }}>
              <div style={{ fontSize: 14.5, lineHeight: 1.55, marginBottom: 12 }}>
                没问题，日落大约 19:10，伏见稻荷需要 2 小时。我帮你调整了：
              </div>
              {/* diff */}
              {[
                { icon: 'x', c: 'var(--terra)', bg: 'var(--terra-tint)', a: '删除', b: '二年坂午后闲逛', s: '省 45 分钟' },
                { icon: 'clock', c: 'oklch(0.55 0.1 70)', bg: 'var(--ochre-tint)', a: '压缩', b: '午餐至 30 分钟', s: '建议打包带走' },
                { icon: 'check', c: 'var(--brand)', bg: 'var(--brand-tint)', a: '保留', b: '伏见稻荷 · 17:00 到', s: '能赶上日落 ✓' },
              ].map((d, i) => (
                <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 10, background: d.bg, borderRadius: 11, padding: '9px 12px', marginBottom: i < 2 ? 7 : 0 }}>
                  <Icon name={d.icon} size={15} color={d.c} stroke={2.2} />
                  <div style={{ flex: 1 }}>
                    <span style={{ fontSize: 13, fontWeight: 700, color: d.c }}>{d.a}</span>
                    <span style={{ fontSize: 13, fontWeight: 600 }}> · {d.b}</span>
                  </div>
                  <span style={{ fontSize: 11.5, color: 'var(--ink-3)', whiteSpace: 'nowrap' }}>{d.s}</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      </div>

      {/* actions */}
      <div style={{ padding: '10px 20px 0', flexShrink: 0 }}>
        <div style={{ display: 'flex', gap: 10, marginBottom: 10 }}>
          <button style={{ flex: 1, border: '1.5px solid var(--hairline-2)', background: 'var(--card)', color: 'var(--ink)', fontFamily: 'var(--sans)', fontSize: 14, fontWeight: 600, padding: '13px', borderRadius: 14 }}>再改改</button>
          <button style={{ flex: 1.8, border: 'none', background: 'var(--brand)', color: '#fff', fontFamily: 'var(--sans)', fontSize: 14, fontWeight: 600, padding: '13px', borderRadius: 14, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7 }}>
            <Icon name="check" size={17} color="#fff" stroke={2.3} />采用新路线
          </button>
        </div>
        <div style={{ fontSize: 11, color: 'var(--ink-3)', textAlign: 'center', paddingBottom: 6 }}>建议仅供参考，变更不可强制要求最终结果</div>
      </div>
      <HomeIndicator />
    </div>
  );
}

// ───────────────────────── B · 半屏抽屉（浮在行程上方）─────────────────────────
function AdjustB() {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden', position: 'relative' }}>
      <StatusBar />
      {/* dimmed plan behind */}
      <div style={{ flex: 1, padding: '0 20px', opacity: 0.35, pointerEvents: 'none' }}>
        <div style={{ fontSize: 16, fontWeight: 600, marginBottom: 14 }}>关西の初夏</div>
        {[['09:00', '清水寺', 'terra'], ['11:00', '二年坂 · 三年坂', 'sand'], ['12:30', '京豆庵 汤豆腐', 'sage']].map(([t, n, tone], i) => (
          <div key={i} style={{ display: 'flex', gap: 12, marginBottom: 10 }}>
            <span className="lr-tnum" style={{ width: 40, fontSize: 13, fontWeight: 600, color: 'var(--ink-2)', paddingTop: 12, textAlign: 'right', flexShrink: 0 }}>{t}</span>
            <div style={{ flex: 1, background: 'var(--card)', borderRadius: 14, border: '1px solid var(--hairline)', padding: 10, display: 'flex', gap: 10, alignItems: 'center' }}>
              <div style={{ width: 44, height: 44, borderRadius: 11, background: `repeating-linear-gradient(135deg, oklch(0.85 0.05 ${tone === 'terra' ? 46 : tone === 'sand' ? 78 : 150}) 0 10px, oklch(0.78 0.06 ${tone === 'terra' ? 42 : tone === 'sand' ? 74 : 148}) 10px 20px)`, flexShrink: 0 }} />
              <div className="lr-serif" style={{ fontSize: 15, fontWeight: 600 }}>{n}</div>
            </div>
          </div>
        ))}
      </div>

      {/* scrim */}
      <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(to top, oklch(0.98 0.006 80 / 0.92) 55%, transparent)', pointerEvents: 'none' }} />

      {/* bottom sheet */}
      <div style={{ position: 'absolute', bottom: 0, left: 0, right: 0, background: 'var(--paper)', borderRadius: '28px 28px 0 0', boxShadow: '0 -12px 40px oklch(0.4 0.02 60 / 0.14)', padding: '14px 22px 0' }}>
        <div style={{ width: 38, height: 5, borderRadius: 3, background: 'var(--hairline-2)', margin: '0 auto 16px' }} />

        {/* context pill */}
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 14 }}>
          <div style={{ width: 8, height: 8, borderRadius: 4, background: 'var(--terra)' }} />
          <span style={{ fontSize: 13, color: 'var(--ink-2)' }}>清水寺 · 14:20 · 超出计划 50 分钟</span>
        </div>

        <h2 className="lr-serif" style={{ fontSize: 20, fontWeight: 600, margin: '0 0 14px' }}>告诉我发生了什么？</h2>

        {/* quick scenarios */}
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 9, marginBottom: 16 }}>
          {[
            { t: '多逛了约 1 小时', ic: 'clock', active: true },
            { t: '有地方关门了', ic: 'x', active: false },
            { t: '太累想少走', ic: 'heart', active: false },
            { t: '天气变差了', ic: 'sun', active: false },
          ].map(c => (
            <button key={c.t} style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '9px 14px', borderRadius: 999,
              border: c.active ? '1.5px solid var(--brand)' : '1.5px solid var(--hairline-2)',
              background: c.active ? 'var(--brand-tint)' : 'var(--card)',
              color: c.active ? 'var(--brand-deep)' : 'var(--ink-2)',
              fontFamily: 'var(--sans)', fontSize: 13.5, fontWeight: 500, cursor: 'pointer', whiteSpace: 'nowrap' }}>
              <Icon name={c.ic} size={14} color={c.active ? 'var(--brand-deep)' : 'var(--ink-3)'} stroke={2} />{c.t}
            </button>
          ))}
        </div>

        {/* free text */}
        <div style={{ background: 'var(--card)', border: '1.5px solid var(--brand-tint-2)', borderRadius: 14, padding: '12px 14px', marginBottom: 14, display: 'flex', alignItems: 'center', gap: 10 }}>
          <Icon name="compass" size={18} color="var(--ink-3)" />
          <span style={{ fontSize: 14.5, color: 'var(--ink-3)', flex: 1 }}>或者描述一下…</span>
          <div style={{ width: 34, height: 34, borderRadius: 17, background: 'var(--brand)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <Icon name="arrowRight" size={17} color="#fff" stroke={2.3} />
          </div>
        </div>

        <button style={{ width: '100%', border: 'none', background: 'var(--brand)', color: '#fff', fontFamily: 'var(--sans)', fontSize: 15, fontWeight: 600, padding: '15px', borderRadius: 15, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}>
          <Icon name="route" size={18} color="#fff" stroke={2} />帮我重新规划后半段
        </button>
        <div style={{ fontSize: 11, color: 'var(--ink-3)', textAlign: 'center', margin: '10px 0 4px' }}>建议仅供参考，由你做最终决定</div>
        <HomeIndicator />
      </div>
    </div>
  );
}

Object.assign(window, { AdjustA, AdjustB });
