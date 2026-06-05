// create.jsx — 新建行程：出发地/目的地 + 风格标签 · 3 个方向
const { StatusBar, HomeIndicator, Photo, Icon, Chip, Badge } = window;

function CreateShell({ children, title, bg = 'var(--paper)', footer }) {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: bg, display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      <div style={{ padding: '0 22px 8px', display: 'flex', alignItems: 'center', justifyContent: 'space-between', flexShrink: 0 }}>
        <div style={{ width: 40, height: 40, borderRadius: 13, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <Icon name="chevronLeft" size={22} color="var(--ink-2)" />
        </div>
        <span style={{ fontSize: 16, fontWeight: 600 }}>{title}</span>
        <span style={{ fontSize: 14, color: 'var(--ink-3)', fontWeight: 500, width: 40, textAlign: 'right' }}>取消</span>
      </div>
      <div style={{ flex: 1, overflow: 'hidden', position: 'relative' }}>{children}</div>
      {footer}
      <HomeIndicator />
    </div>
  );
}

function PrimaryBtn({ children, color = 'var(--brand)' }) {
  return (
    <div style={{ padding: '12px 22px 8px' }}>
      <button style={{ width: '100%', border: 'none', background: color, color: '#fff', fontFamily: 'var(--sans)',
        fontSize: 16, fontWeight: 600, padding: '16px', borderRadius: 16, display: 'flex', alignItems: 'center',
        justifyContent: 'center', gap: 8, boxShadow: '0 8px 20px color-mix(in oklch, ' + color + ' 35%, transparent)' }}>
        {children}<Icon name="arrowRight" size={19} color="#fff" stroke={2.2} />
      </button>
    </div>
  );
}

const SectionLabel = ({ children, hint }) => (
  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', margin: '0 0 12px' }}>
    <span style={{ fontSize: 12, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.12em' }}>{children}</span>
    {hint && <span style={{ fontSize: 12, color: 'var(--ink-3)' }}>{hint}</span>}
  </div>
);

// ───────────────────────── A · 分步表单 ─────────────────────────
function Stepper({ value = 2, unit = '人' }) {
  const btn = { width: 30, height: 30, borderRadius: 9, border: '1px solid var(--hairline-2)', background: 'var(--paper)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 };
  return (
    <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 14, padding: '7px 9px', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
      <button style={btn}><Icon name="minus" size={16} color="var(--ink-2)" stroke={2.2} /></button>
      <span style={{ fontSize: 15.5, fontWeight: 600 }}>{value}<span style={{ fontSize: 12.5, color: 'var(--ink-3)', fontWeight: 500, marginLeft: 3 }}>{unit}</span></span>
      <button style={btn}><Icon name="plus" size={16} color="var(--brand-deep)" stroke={2.2} /></button>
    </div>
  );
}

function CreateA() {
  const themes = ['自然风光', '美食探店', '历史古迹', '摄影出片', '户外徒步', '人文艺术', '夜生活', '温泉康养'];
  const activeThemes = ['自然风光', '美食探店', '摄影出片'];
  const transport = [['飞机', 'plane'], ['轨道', 'train'], ['水路', 'sailboat'], ['公路', 'car'], ['推荐', 'sparkles']];
  const stay = [['酒店', 'bed'], ['民宿', 'home'], ['推荐', 'sparkles']];
  return (
    <CreateShell title="新建行程" footer={<PrimaryBtn>生成攻略</PrimaryBtn>}>
      <div style={{ padding: '6px 22px 0' }}>
        {/* route */}
        <div style={{ background: 'var(--card)', borderRadius: 18, padding: '6px 16px', border: '1px solid var(--hairline)', marginBottom: 20 }}>
          {[
            { ic: 'navigation', c: 'var(--brand)', lab: '出发地', v: '上海（当前定位）', sub: true },
            { ic: 'mapPin', c: 'var(--terra)', lab: '目的地', v: '大阪 · 京都 · 奈良' },
          ].map((r, i) => (
            <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 13, padding: '12px 0', borderBottom: i === 0 ? '1px solid var(--hairline)' : 'none' }}>
              <Icon name={r.ic} size={20} color={r.c} stroke={2} />
              <div style={{ flex: 1 }}>
                <div style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{r.lab}</div>
                <div style={{ fontSize: 15.5, fontWeight: 600, marginTop: 1 }}>{r.v}</div>
              </div>
              {r.sub ? <Icon name="target" size={18} color="var(--ink-3)" /> : <Icon name="plus" size={20} color="var(--brand-deep)" stroke={2.2} />}
            </div>
          ))}
        </div>

        {/* 节奏 */}
        <SectionLabel hint="继承上次">节奏</SectionLabel>
        <div style={{ marginBottom: 20 }}>
          <div style={{ position: 'relative', height: 8, background: 'var(--paper-2)', borderRadius: 4, margin: '14px 6px 10px' }}>
            <div style={{ position: 'absolute', left: 0, width: '52%', height: '100%', borderRadius: 4, background: 'var(--brand)' }} />
            <div style={{ position: 'absolute', left: '52%', top: '50%', transform: 'translate(-50%,-50%)', width: 24, height: 24, borderRadius: 12, background: '#fff', border: '2px solid var(--brand)', boxShadow: '0 2px 8px rgba(0,0,0,.18)' }} />
          </div>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12.5, color: 'var(--ink-3)', padding: '0 2px' }}>
            <span>休闲</span><span style={{ color: 'var(--brand-deep)', fontWeight: 600 }}>适中</span><span>特种兵</span>
          </div>
        </div>

        {/* 主题 */}
        <SectionLabel hint="多选">主题</SectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 20 }}>
          {themes.map((t) => <Chip key={t} size="sm" active={activeThemes.includes(t)}>{t}</Chip>)}
        </div>

        {/* 交通偏好 */}
        <SectionLabel hint="单选">交通偏好</SectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 20 }}>
          {transport.map(([t, ic]) => <Chip key={t} size="sm" icon={ic} active={t === '飞机'}>{t}</Chip>)}
        </div>

        {/* 住宿偏好 */}
        <SectionLabel hint="单选">住宿偏好</SectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 20 }}>
          {stay.map(([t, ic]) => <Chip key={t} size="sm" icon={ic} active={t === '民宿'}>{t}</Chip>)}
        </div>

        {/* 总人数 + 预算 */}
        <div style={{ display: 'flex', gap: 12, marginBottom: 18 }}>
          <div style={{ flex: 1 }}>
            <SectionLabel>总人数</SectionLabel>
            <Stepper value={2} unit="人" />
          </div>
          <div style={{ flex: 1 }}>
            <SectionLabel>预算</SectionLabel>
            <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 14, padding: '13px 14px', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
              <span style={{ fontSize: 14.5, fontWeight: 600 }}>舒适</span><Icon name="chevronDown" size={17} color="var(--ink-3)" />
            </div>
          </div>
        </div>

        {/* 可选补充描述 */}
        <SectionLabel hint="可选">补充描述</SectionLabel>
        <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 14, padding: '13px 14px', marginBottom: 14 }}>
          <div style={{ fontSize: 14.5, color: 'var(--ink-3)', lineHeight: 1.55 }}>
            想法、特殊需求、不想去的地方…随便写
          </div>
          <div style={{ height: 52 }} />
          <div style={{ display: 'flex', justifyContent: 'flex-end', borderTop: '1px solid var(--hairline)', marginTop: 8, paddingTop: 8 }}>
            <span className="lr-tnum" style={{ fontSize: 12, color: 'var(--ink-3)' }}>0 / 200</span>
          </div>
        </div>

        {/* 没思路？去对话 */}
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 10, padding: '4px 0 2px' }}>
          <div style={{ flex: 1, height: 1, background: 'var(--hairline)' }} />
          <button style={{ display: 'flex', alignItems: 'center', gap: 7, border: '1.5px solid var(--hairline-2)', background: 'var(--card)', color: 'var(--brand-deep)', fontFamily: 'var(--sans)', fontSize: 13.5, fontWeight: 600, padding: '9px 16px', borderRadius: 999, cursor: 'pointer', whiteSpace: 'nowrap' }}>
            <Icon name="compass" size={16} color="var(--brand-deep)" stroke={2} />
            没思路？去对话～
          </button>
          <div style={{ flex: 1, height: 1, background: 'var(--hairline)' }} />
        </div>
      </div>
    </CreateShell>
  );
}

// ───────────────────────── B · 对话式向导 ─────────────────────────
function CreateB() {
  return (
    <CreateShell title="规划助手" bg="var(--paper-2)" footer={
      <div style={{ padding: '10px 18px 6px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, background: 'var(--card)', borderRadius: 26, padding: '8px 8px 8px 18px', border: '1px solid var(--hairline)' }}>
          <span style={{ flex: 1, fontSize: 14.5, color: 'var(--ink-3)' }}>补充偏好，如「不吃辣、想避开人多」…</span>
          <div style={{ width: 40, height: 40, borderRadius: 20, background: 'var(--brand)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="arrowRight" size={20} color="#fff" stroke={2.2} /></div>
        </div>
      </div>
    }>
      <div style={{ padding: '8px 20px 0', display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div style={{ display: 'flex', gap: 10, alignItems: 'flex-start' }}>
          <div style={{ width: 34, height: 34, borderRadius: 11, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name="compass" size={19} color="var(--brand-deep)" /></div>
          <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: '4px 18px 18px 18px', padding: '13px 16px', fontSize: 14.5, lineHeight: 1.55, maxWidth: 280 }}>
            想去哪儿？告诉我目的地，我来安排路线、攻略和盯盘。
          </div>
        </div>

        {/* user bubble: route */}
        <div style={{ alignSelf: 'flex-end', maxWidth: 320, background: 'var(--brand)', color: '#fff', borderRadius: '18px 4px 18px 18px', padding: '12px 16px' }}>
          <div style={{ fontSize: 12, opacity: 0.85 }}>从 上海 出发</div>
          <div className="lr-serif" style={{ fontSize: 18, fontWeight: 600, marginTop: 2, whiteSpace: 'nowrap' }}>大阪 · 京都 · 奈良</div>
        </div>

        {/* assistant: tag picker card */}
        <div style={{ display: 'flex', gap: 10, alignItems: 'flex-start' }}>
          <div style={{ width: 34, height: 34, borderRadius: 11, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name="compass" size={19} color="var(--brand-deep)" /></div>
          <div style={{ background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: '4px 18px 18px 18px', padding: 16, flex: 1 }}>
            <div style={{ fontSize: 14.5, marginBottom: 14 }}>关西不错！想要什么风格？</div>
            <div style={{ fontSize: 11.5, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.1em', marginBottom: 9 }}>节奏</div>
            <div style={{ display: 'flex', gap: 8, marginBottom: 16 }}>
              <Chip size="sm">休闲</Chip><Chip size="sm" active>适中</Chip><Chip size="sm">特种兵</Chip>
            </div>
            <div style={{ fontSize: 11.5, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.1em', marginBottom: 9 }}>主题 · 多选</div>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
              {['美食探店', '历史古迹', '摄影出片', '自然风光', '人文艺术'].map((t, i) => <Chip key={t} size="sm" active={i < 3}>{t}</Chip>)}
            </div>
          </div>
        </div>
      </div>
    </CreateShell>
  );
}

// ───────────────────────── C · 地图 route builder ─────────────────────────
function CreateC() {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <div style={{ position: 'relative', height: 360, flexShrink: 0, background: 'radial-gradient(circle at 40% 35%, oklch(0.84 0.045 232), oklch(0.74 0.06 232))' }}>
        <StatusBar dark />
        <div style={{ position: 'absolute', inset: 0, backgroundImage: 'repeating-linear-gradient(90deg, oklch(1 0 0/0.10) 0 1px, transparent 1px 30px), repeating-linear-gradient(0deg, oklch(1 0 0/0.10) 0 1px, transparent 1px 30px)' }} />
        <svg style={{ position: 'absolute', inset: 0 }} width="100%" height="100%" viewBox="0 0 440 360" preserveAspectRatio="none" fill="none">
          <path d="M90 110 C 160 100, 200 180, 250 175 S 330 240, 350 260" stroke="#fff" strokeWidth="3" strokeDasharray="2 10" strokeLinecap="round" />
        </svg>
        {[[90, 110, '大阪', 1], [250, 175, '京都', 2], [350, 260, '奈良', 3]].map(([x, y, n, num], i) => (
          <div key={i} style={{ position: 'absolute', left: x, top: y, transform: 'translate(-50%,-100%)', display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
            <div style={{ background: 'var(--card)', padding: '4px 10px', borderRadius: 9, fontSize: 12, fontWeight: 600, boxShadow: '0 3px 10px rgba(0,0,0,.22)', display: 'flex', alignItems: 'center', gap: 5 }}>
              <span style={{ width: 16, height: 16, borderRadius: 8, background: 'var(--terra)', color: '#fff', fontSize: 10, display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: 700 }}>{num}</span>{n}
            </div>
            <div style={{ width: 12, height: 12, borderRadius: 7, background: 'var(--terra)', border: '3px solid #fff', marginTop: 3, boxShadow: '0 2px 6px rgba(0,0,0,.3)' }} />
          </div>
        ))}
        <div style={{ position: 'absolute', top: 60, left: 22, right: 22, display: 'flex', alignItems: 'center', gap: 10 }}>
          <div style={{ flex: 1, background: 'oklch(1 0 0/0.92)', backdropFilter: 'blur(8px)', borderRadius: 14, padding: '11px 15px', display: 'flex', alignItems: 'center', gap: 9, boxShadow: '0 4px 14px rgba(0,0,0,.15)' }}>
            <Icon name="search" size={19} color="var(--ink-3)" /><span style={{ fontSize: 14.5, color: 'var(--ink-3)' }}>添加目的地或途径点</span>
          </div>
        </div>
      </div>

      {/* sheet */}
      <div style={{ flex: 1, marginTop: -22, background: 'var(--paper)', borderRadius: '26px 26px 0 0', padding: '14px 22px 0', position: 'relative', display: 'flex', flexDirection: 'column' }}>
        <div style={{ width: 38, height: 5, borderRadius: 3, background: 'var(--hairline-2)', margin: '0 auto 16px' }} />
        <h2 className="lr-serif" style={{ fontSize: 20, fontWeight: 600, margin: '0 0 4px' }}>关西 3 城 · 已就近排序</h2>
        <div style={{ fontSize: 13, color: 'var(--ink-3)', marginBottom: 18 }}>拖动地图标记可调整顺序与途径点</div>

        <SectionLabel hint="多选">风格</SectionLabel>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 9, marginBottom: 'auto' }}>
          {['适中节奏', '美食探店', '历史古迹', '摄影出片', '情侣', '舒适'].map((t, i) => (
            <Chip key={t} active icon={i === 0 ? 'gauge' : undefined}>{t}</Chip>
          ))}
          <Chip icon="plus">更多</Chip>
        </div>

        <PrimaryBtn>生成 6 天攻略</PrimaryBtn>
        <HomeIndicator />
      </div>
    </div>
  );
}

Object.assign(window, { CreateA, CreateB, CreateC });
