// create.jsx — 新建行程页面内容（对齐当前 iOS 真机原型）
const { Icon, Chip, FreegoAppIconMark } = window;

function CSectionLabel({ children, hint }) {
  return (
    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', margin: '0 0 11px' }}>
      <span style={{ fontSize: 12, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.12em' }}>{children}</span>
      {hint && <span style={{ fontSize: 12, color: 'var(--ink-3)', fontWeight: 500 }}>{hint}</span>}
    </div>
  );
}

function CStepper({ value = 2, unit = '人' }) {
  const btn = { width: 30, height: 30, borderRadius: 9, border: '1px solid var(--hairline-2)', background: 'var(--paper)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 };
  return (
    <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 14, padding: '7px 9px', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
      <button style={btn}><Icon name="minus" size={16} color="var(--ink-2)" stroke={2.2} /></button>
      <span style={{ fontSize: 15.5, fontWeight: 700 }}>{value}<span style={{ fontSize: 12.5, color: 'var(--ink-3)', fontWeight: 500, marginLeft: 3 }}>{unit}</span></span>
      <button style={btn}><Icon name="plus" size={16} color="var(--brand-deep)" stroke={2.2} /></button>
    </div>
  );
}

function CreateContent() {
  const themes = ['推荐', '自然风光', '美食探店', '历史古迹', '摄影出片', '户外徒步', '人文艺术', '温泉康养'];
  const activeThemes = ['推荐', '自然风光', '美食探店', '摄影出片'];
  const transport = [['飞机', 'plane'], ['轨道', 'train'], ['水路', 'sailboat'], ['公路', 'car'], ['推荐', 'sparkles']];
  const stay = [['酒店', 'bed'], ['民宿', 'home'], ['推荐', 'sparkles']];
  const PAD_BOTTOM = 150;
  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <div style={{ padding: '4px 22px ' + PAD_BOTTOM + 'px' }}>
        <div style={{ display: 'flex', alignItems: 'center', margin: '0 0 16px' }}>
          <h1 className="lr-serif" style={{ fontSize: 30, fontWeight: 600, margin: 0, letterSpacing: 0, color: 'var(--ink)' }}>你想去哪？</h1>
          <div style={{ flex: 1 }} />
          <button aria-label="打开对话" style={{ width: 42, height: 42, border: 'none', background: 'transparent', padding: 0, cursor: 'pointer' }}>
            <FreegoAppIconMark size={40} showsBackground={false} />
          </button>
        </div>

        <RouteCard />
        <ModeToggle />

        <div style={{ marginBottom: 22 }}>
          <CSectionLabel hint="52%">节奏</CSectionLabel>
          <div style={{ position: 'relative', height: 8, background: 'var(--paper)', borderRadius: 4, margin: '14px 6px 10px' }}>
            <div style={{ position: 'absolute', left: 0, width: '52%', height: '100%', borderRadius: 4, background: 'var(--brand)' }} />
            <div style={{ position: 'absolute', left: '52%', top: '50%', transform: 'translate(-50%,-50%)', width: 24, height: 24, borderRadius: 12, background: '#fff', border: '2px solid var(--brand)', boxShadow: '0 2px 8px rgba(59,53,45,.18)' }} />
          </div>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12.5, color: 'var(--ink-3)', padding: '0 2px' }}>
            <span>休闲</span><span style={{ color: 'var(--brand-deep)', fontWeight: 700 }}>适中</span><span>特种兵</span>
          </div>
        </div>

        <DurationCard />

        <CSectionLabel hint="多选">主题</CSectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 22 }}>
          {themes.map((t) => <Chip key={t} size="sm" active={activeThemes.includes(t)} icon={t === '推荐' ? 'sparkles' : null}>{t}</Chip>)}
        </div>

        <CSectionLabel hint="单选">交通方式</CSectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 22 }}>
          {transport.map(([t, ic]) => <Chip key={t} size="sm" icon={ic} active={t === '飞机'}>{t}</Chip>)}
        </div>

        <CSectionLabel hint="单选">住宿偏好</CSectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 22 }}>
          {stay.map(([t, ic]) => <Chip key={t} size="sm" icon={ic} active={t === '民宿'}>{t}</Chip>)}
        </div>

        <div style={{ display: 'flex', gap: 12 }}>
          <div style={{ flex: 1 }}>
            <CSectionLabel>总人数</CSectionLabel>
            <CStepper value={2} unit="人" />
          </div>
          <div style={{ flex: 1 }}>
            <CSectionLabel>预算</CSectionLabel>
            <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 14, padding: '13px 14px', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
              <span style={{ fontSize: 14.5, fontWeight: 700 }}>舒适</span><Icon name="chevronDown" size={17} color="var(--ink-3)" />
            </div>
          </div>
        </div>

        <div style={{ textAlign: 'center', fontSize: 11, fontWeight: 600, color: 'var(--ink-3)', marginTop: 22 }}>
          下方按「生成行程」开始 · MNN + Qwen 本地推理
        </div>
      </div>
    </div>
  );
}

function RouteCard() {
  const rows = [
    { ic: 'navigation', c: 'var(--brand-deep)', lab: '出发地', v: '上海（当前定位）', trailing: 'target' },
    { ic: 'mapPin', c: 'var(--terra)', lab: '目的地', v: '大阪 · 京都 · 奈良', trailing: 'plus' },
  ];
  return (
    <div style={{ background: 'var(--card)', borderRadius: 22, border: '1px solid var(--hairline)', boxShadow: '0 10px 28px rgba(59,53,45,.08)', padding: '6px 18px', marginBottom: 14 }}>
      {rows.map((r, i) => (
        <div key={r.lab} style={{ display: 'flex', alignItems: 'center', gap: 14, padding: '16px 0', borderBottom: i === 0 ? '1px solid var(--hairline)' : 'none' }}>
          <Icon name={r.ic} size={22} color={r.c} stroke={2} />
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{r.lab}</div>
            <div style={{ fontSize: 17, fontWeight: 700, marginTop: 2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{r.v}</div>
          </div>
          <Icon name={r.trailing} size={20} color={r.trailing === 'plus' ? 'var(--brand-deep)' : 'var(--ink-3)'} stroke={2.2} />
        </div>
      ))}
    </div>
  );
}

function ModeToggle() {
  const modes = ['快速模式', '深度搜索'];
  return (
    <div style={{ display: 'flex', gap: 0, padding: 4, borderRadius: 999, border: '1px solid var(--hairline)', background: 'var(--card)', marginBottom: 22 }}>
      {modes.map((mode, i) => {
        const active = i === 0;
        return (
          <button key={mode} style={{
            flex: 1, border: 'none', borderRadius: 999, padding: '11px 0', background: active ? 'var(--brand)' : 'transparent',
            color: active ? 'var(--brand-on)' : 'var(--ink-2)', fontFamily: 'var(--sans)', fontSize: 14, fontWeight: 800, cursor: 'pointer',
          }}>{mode}</button>
        );
      })}
    </div>
  );
}

function DurationCard() {
  return (
    <button style={{
      width: '100%', border: '1px solid var(--hairline)', borderRadius: 14, background: 'var(--card)',
      padding: '13px 14px', display: 'flex', alignItems: 'center', gap: 12, marginBottom: 22,
      fontFamily: 'var(--sans)', color: 'var(--ink)', cursor: 'pointer',
    }}>
      <div style={{ width: 34, height: 34, borderRadius: 10, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
        <Icon name="calendar" size={16} color="var(--brand-deep)" stroke={2.1} />
      </div>
      <div style={{ textAlign: 'left', minWidth: 0 }}>
        <div style={{ fontSize: 13, fontWeight: 600, color: 'var(--ink-3)' }}>出行日期</div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 3, fontSize: 16, fontWeight: 800, color: 'var(--ink)' }}>
          <span>06.24</span>
          <Icon name="arrowRight" size={13} color="var(--ink-3)" stroke={2.2} />
          <span>06.29</span>
          <span style={{ fontSize: 13, fontWeight: 800, color: 'var(--brand-deep)' }}>· 6 天</span>
        </div>
      </div>
      <div style={{ flex: 1 }} />
      <Icon name="chevronRight" size={16} color="var(--ink-3)" stroke={2.1} />
    </button>
  );
}

Object.assign(window, { CreateContent });
