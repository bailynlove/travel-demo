const PRICE_NOTIFY_EVENTS = new Set(['belowTarget', 'significantDrop']);
const AVAILABILITY_NOTIFY_EVENTS = new Set([
  'reservationOpening',
  'becameAvailable',
  'popularDateReleased',
  'demandEscalated'
]);

export async function decideNotification({ event, policy = {}, cloudJudge = null, watchPlan = null }) {
  if (isDeterministicNotify(event, policy)) {
    return {
      decision: 'notify',
      reason: 'deterministicPolicy',
      payload: notificationPayload(event)
    };
  }

  if (cloudJudge) {
    return cloudJudge({ event, policy, watchPlan });
  }

  return {
    decision: 'suppress',
    reason: 'noNotificationRuleMatched'
  };
}

function isDeterministicNotify(event, policy) {
  if (event.recordType === 'PriceEvent') {
    if (event.eventType === 'drop' && policy.significantDropPercent && event.previousCents) {
      const percent = Math.abs(event.deltaCents ?? 0) / event.previousCents * 100;
      return percent >= policy.significantDropPercent;
    }
    return PRICE_NOTIFY_EVENTS.has(event.eventType);
  }
  if (event.recordType === 'AvailabilityEvent') {
    return AVAILABILITY_NOTIFY_EVENTS.has(event.eventType);
  }
  return false;
}

function notificationPayload(event) {
  return {
    watchItemID: event.watchItemID,
    eventType: event.eventType,
    title: event.title ?? event.watchItemID,
    body: bodyForEvent(event),
    deepLink: event.deepLink,
    bookingChannel: event.bookingChannel
  };
}

function bodyForEvent(event) {
  switch (event.eventType) {
    case 'belowTarget':
      return `已到目标价 ${yuan(event.priceCents)}，可考虑确认官方渠道`;
    case 'significantDrop':
    case 'drop':
      return `价格下降 ${yuan(Math.abs(event.deltaCents ?? 0))}，当前 ${yuan(event.priceCents)}`;
    case 'reservationOpening':
      return `${event.title ?? '预约项目'}即将开放预约，可查看官方渠道`;
    case 'becameAvailable':
      return `${event.title ?? '预约项目'}当前可预约，可查看官方渠道`;
    case 'popularDateReleased':
      return `${event.title ?? '预约项目'}热门日期有可预约名额`;
    case 'demandEscalated':
      return `${event.title ?? '预约项目'}预约热度升高，建议关注官方渠道`;
    default:
      return `${event.title ?? '盯盘项目'}有新的状态变化`;
  }
}

function yuan(cents) {
  if (!Number.isFinite(cents)) return '价格更新';
  return `¥${Math.round(cents / 100)}`;
}
