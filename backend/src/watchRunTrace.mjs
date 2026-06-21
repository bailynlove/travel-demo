const DEFAULT_FREQUENCY_MINUTES = 6 * 60;

export function buildSuccessfulWatchRunTrace({ watch, pricePoint, now }) {
  const provider = pricePoint.provider ?? pricePoint.source ?? watch.providerRef?.provider ?? 'unknown';
  const nextRefreshAt = addMinutes(now, watch.frequencyMinutes ?? DEFAULT_FREQUENCY_MINUTES);
  const totalPayableStep = totalPayableTraceStep(pricePoint);
  return {
    id: `${watch.id}@${now}:watch-run-trace`,
    watchItemID: watch.id,
    runID: `${watch.id}@${now}`,
    timestamp: now,
    status: 'completed',
    candidateCount: 1,
    confirmedWatchItemCount: 1,
    syncedProviders: [provider],
    latestUpdatedAt: now,
    nextRefreshAt,
    keyExceptions: [],
    steps: [
      {
        key: 'identifyCandidates',
        status: 'completed',
        message: `识别到 1 个需要盯盘的项目：${watch.title ?? watch.id}`
      },
      {
        key: 'buildComparableSet',
        status: 'completed',
        message: '已生成默认比较范围'
      },
      {
        key: 'queryProvider',
        status: 'completed',
        provider,
        message: `${providerDisplayName(provider)}：已同步当前报价`
      },
      totalPayableStep,
      {
        key: 'writeWatchData',
        status: 'completed',
        message: '已写入 1 个真实价格点'
      },
      {
        key: 'refreshPrediction',
        status: 'completed',
        message: '已用最新价格刷新预测输入'
      },
      {
        key: 'generateDecisionGuidance',
        status: 'completed',
        message: '已更新建议依据'
      }
    ]
  };
}

export function buildWatchRunTrace({ watch, batch, now }) {
  if (batch.pricePoints?.[0]) {
    return buildSuccessfulWatchRunTrace({ watch, pricePoint: batch.pricePoints[0], now });
  }

  const provider = batch.dataAvailability?.[0]?.provider ?? watch.providerRef?.provider ?? 'unknown';
  const fallback = batch.providerFallbackGuidance?.[0];
  const reasonCode = fallback?.reasonCode ?? batch.dataAvailability?.[0]?.state ?? 'providerUnavailable';
  const message = userFacingReason(reasonCode);
  const nextRefreshAt = addMinutes(now, watch.frequencyMinutes ?? DEFAULT_FREQUENCY_MINUTES);

  return {
    id: `${watch.id}@${now}:watch-run-trace`,
    watchItemID: watch.id,
    runID: `${watch.id}@${now}`,
    timestamp: now,
    status: 'completedWithIssue',
    candidateCount: 1,
    confirmedWatchItemCount: 1,
    syncedProviders: [],
    latestUpdatedAt: now,
    nextRefreshAt,
    keyExceptions: [{
      watchItemID: watch.id,
      provider,
      reasonCode,
      message,
      nextAction: nextActionFor(reasonCode)
    }],
    steps: [
      {
        key: 'identifyCandidates',
        status: 'completed',
        message: `识别到 1 个需要盯盘的项目：${watch.title ?? watch.id}`
      },
      {
        key: 'buildComparableSet',
        status: 'completed',
        message: '已生成默认比较范围'
      },
      {
        key: 'queryProvider',
        status: 'needsAttention',
        provider,
        message: `${providerDisplayName(provider)}：${message}`
      },
      {
        key: 'writeWatchData',
        status: 'skipped',
        message: '本轮未写入价格点，避免污染真实价格曲线'
      },
      {
        key: 'refreshPrediction',
        status: 'completed',
        message: '已记录数据不足原因，预测置信度会相应降低'
      },
      {
        key: 'generateDecisionGuidance',
        status: 'completed',
        message: '已更新为观察或数据不足依据'
      }
    ]
  };
}

function userFacingReason(reasonCode) {
  switch (reasonCode) {
    case 'fuzzyPrice':
    case 'noExactPrice':
    case 'missingTotalPayablePrice':
      return '平台返回的是模糊价或非精确价，暂不能写入真实价格曲线';
    case 'belowEntitlementFloor':
      return '报价不满足你设置的比较底线，已单独记录但不参与曲线';
    case 'staleQuote':
      return '报价已过期，需要稍后重新核验';
    case 'quotaLimited':
      return '平台额度受限，本轮已延后';
    case 'providerUnavailable':
      return '平台暂时不可用，稍后会重试';
    default:
      return '本轮没有拿到可写入价格曲线的精确报价';
  }
}

function nextActionFor(reasonCode) {
  switch (reasonCode) {
    case 'fuzzyPrice':
    case 'noExactPrice':
    case 'missingTotalPayablePrice':
      return '继续使用其它可用平台，并等待下一轮精确报价';
    case 'belowEntitlementFloor':
      return '保留该报价作为不可比参考，继续寻找满足底线的方案';
    case 'staleQuote':
      return '下次检测重新核验官方渠道';
    case 'quotaLimited':
      return '按优先级在下一次可用额度中重试';
    default:
      return '稍后重试，并在摘要中保留异常原因';
  }
}

function addMinutes(rawDate, minutes) {
  const date = new Date(rawDate);
  if (Number.isNaN(date.getTime())) return null;
  return new Date(date.getTime() + minutes * 60 * 1000).toISOString();
}

function totalPayableTraceStep(pricePoint) {
  const totalPayablePrice = pricePoint.totalPayablePrice ?? {
    amountCents: pricePoint.priceCents,
    currency: pricePoint.currency ?? 'CNY'
  };
  const priceComponents = pricePoint.priceComponents ?? [];
  const componentTotal = priceComponents.reduce((sum, component) => sum + component.amountCents, 0);
  const hasComponents = priceComponents.length > 0;
  const message = hasComponents
    ? `已加和 ${priceComponents.length} 个价格组成项，确认总应付价 ${formatMoney(totalPayablePrice)}`
    : `已按平台总应付口径确认总应付价 ${formatMoney(totalPayablePrice)}`;

  return {
    key: 'sumTotalPayablePrice',
    status: 'completed',
    message,
    totalPayablePrice,
    priceBasis: pricePoint.priceBasis ?? 'totalPayable',
    priceComponents,
    componentTotalCents: hasComponents ? componentTotal : null
  };
}

function formatMoney(price) {
  const currency = price.currency ?? 'CNY';
  const amount = Number.isInteger(price.amountCents) ? (price.amountCents / 100).toFixed(2) : 'unknown';
  return `${currency} ${amount}`;
}

function providerDisplayName(provider) {
  switch (provider) {
    case 'flyai':
      return 'FlyAI / 飞猪';
    case 'fliggy':
      return '飞猪';
    case 'meituan':
      return '美团';
    case 'qunar':
      return '去哪儿';
    default:
      return provider;
  }
}
