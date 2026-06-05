// create.jsx — 新建行程页面内容（嵌在 规划 展开界面里，底部常驻对话输入坞）
const { Icon, Chip } = window;

function CSectionLabel({ children, hint }) {
  return (
    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', margin: '0 0 11px' }}>
      <span style={{ fontSize: 12, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.12em' }}>{children}</span>
      {hint && <span style={{ fontSize: 12, color: 'var(--ink-3)' }}>{hint}</span>}
    </div>
  );
}

function CStepper({ value = 2, unit = '人' }) {
  const btn = { width: 30, height: 30, borderRadius: 9, border: '1px solid var(--hairline-2)', background: 'var(--paper)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 };
  return (
    <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 14, padding: '7px 9px', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
      <button style={btn}><Icon name="minus" size={16} color="var(--ink-2)" stroke={2.2} /></button>
      <span style={{ fontSize: 15.5, fontWeight: 600 }}>{value}<span style={{ fontSize: 12.5, color: 'var(--ink-3)', fontWeight: 500, marginLeft: 3 }}>{unit}</span></span>
      <button style={btn}><Icon name="plus" size={16} color="var(--brand-deep)" stroke={2.2} /></button>
    </div>
  );
}

function CreateContent() {
  const themes = ['自然风光', '美食探店', '历史古迹', '摄影出片', '户外徒步', '人文艺术', '夜生活', '温泉康养'];
  const activeThemes = ['自然风光', '美食探店', '摄影出片'];
  const transport = [['飞机', 'plane'], ['轨道', 'train'], ['水路', 'sailboat'], ['公路', 'car'], ['推荐', 'sparkles']];
  const stay = [['酒店', 'bed'], ['民宿', 'home'], ['推荐', 'sparkles']];
  const PAD_BOTTOM = 150;
  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <div style={{ padding: '2px 22px ' + PAD_BOTTOM + 'px' }}>
        {/* 你想去哪？ 大框 */}
        <h1 className="lr-serif" style={{ fontSize: 30, fontWeight: 600, margin: '4px 0 16px', letterSpacing: '0.01em' }}>你想去哪？</h1>
        <div style={{ background: 'var(--card)', borderRadius: 22, border: '1px solid var(--hairline)', boxShadow: '0 10px 28px oklch(0.5 0.03 60 / 0.08)', padding: '6px 18px', marginBottom: 24 }}>
          {[
            { ic: 'navigation', c: 'var(--brand)', lab: '出发地', v: '上海（当前定位）', sub: true },
            { ic: 'mapPin', c: 'var(--terra)', lab: '目的地', v: '大阪 · 京都 · 奈良' },
          ].map((r, i) => (
            <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 14, padding: '16px 0', borderBottom: i === 0 ? '1px solid var(--hairline)' : 'none' }}>
              <Icon name={r.ic} size={22} color={r.c} stroke={2} />
              <div style={{ flex: 1 }}>
                <div style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{r.lab}</div>
                <div style={{ fontSize: 17, fontWeight: 600, marginTop: 2 }}>{r.v}</div>
              </div>
              {r.sub ? <Icon name="target" size={19} color="var(--ink-3)" /> : <Icon name="plus" size={21} color="var(--brand-deep)" stroke={2.2} />}
            </div>
          ))}
        </div>

        {/* 节奏 */}
        <CSectionLabel hint="继承上次">节奏</CSectionLabel>
        <div style={{ marginBottom: 22 }}>
          <div style={{ position: 'relative', height: 8, background: 'var(--paper-2)', borderRadius: 4, margin: '14px 6px 10px' }}>
            <div style={{ position: 'absolute', left: 0, width: '52%', height: '100%', borderRadius: 4, background: 'var(--brand)' }} />
            <div style={{ position: 'absolute', left: '52%', top: '50%', transform: 'translate(-50%,-50%)', width: 24, height: 24, borderRadius: 12, background: '#fff', border: '2px solid var(--brand)', boxShadow: '0 2px 8px rgba(0,0,0,.18)' }} />
          </div>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12.5, color: 'var(--ink-3)', padding: '0 2px' }}>
            <span>休闲</span><span style={{ color: 'var(--brand-deep)', fontWeight: 600 }}>适中</span><span>特种兵</span>
          </div>
        </div>

        {/* 主题 */}
        <CSectionLabel hint="多选">主题</CSectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 22 }}>
          {themes.map((t) => <Chip key={t} size="sm" active={activeThemes.includes(t)}>{t}</Chip>)}
        </div>

        {/* 交通偏好 */}
        <CSectionLabel hint="单选">交通偏好</CSectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 22 }}>
          {transport.map(([t, ic]) => <Chip key={t} size="sm" icon={ic} active={t === '飞机'}>{t}</Chip>)}
        </div>

        {/* 住宿偏好 */}
        <CSectionLabel hint="单选">住宿偏好</CSectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 22 }}>
          {stay.map(([t, ic]) => <Chip key={t} size="sm" icon={ic} active={t === '民宿'}>{t}</Chip>)}
        </div>

        {/* 总人数 + 预算 */}
        <div style={{ display: 'flex', gap: 12 }}>
          <div style={{ flex: 1 }}>
            <CSectionLabel>总人数</CSectionLabel>
            <CStepper value={2} unit="人" />
          </div>
          <div style={{ flex: 1 }}>
            <CSectionLabel>预算</CSectionLabel>
            <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 14, padding: '13px 14px', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
              <span style={{ fontSize: 14.5, fontWeight: 600 }}>舒适</span><Icon name="chevronDown" size={17} color="var(--ink-3)" />
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

Object.assign(window, { CreateContent });
