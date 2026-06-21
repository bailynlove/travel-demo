export function buildForecastAndGuidance({
  watchItem,
  priceTrend,
  bestAvailableQuote,
  historicalReferences = [],
  coldStartPrior = [],
  now
}) {
  const primarySeries = usablePrimarySeries(priceTrend);
  const priceEvidenceSufficiency = evaluatePriceEvidenceSufficiency({
    primarySeries,
    bestAvailableQuote
  });
  const prediction = buildPrediction({
    watchItem,
    primarySeries,
    bestAvailableQuote,
    historicalReferences,
    coldStartPrior,
    sufficient: priceEvidenceSufficiency.sufficient,
    now
  });
  const decisionGuidance = buildDecisionGuidance({
    watchItem,
    prediction,
    priceEvidenceSufficiency,
    bestAvailableQuote,
    primarySeries,
    historicalReferences,
    coldStartPrior,
    now
  });

  return { prediction, decisionGuidance, priceEvidenceSufficiency };
}

function evaluatePriceEvidenceSufficiency({ primarySeries, bestAvailableQuote }) {
  if (!bestAvailableQuote) {
    return {
      sufficient: false,
      reasonCode: 'missingCurrentExactQuote',
      reason: '缺少当前可核验精确报价'
    };
  }
  const scheduledPoints = primarySeries.filter((point) => point.collectionMethod === 'scheduled');
  const recentVerification = primarySeries.some((point) => ['scheduled', 'manualRefresh'].includes(point.collectionMethod));
  if (scheduledPoints.length < 3) {
    return {
      sufficient: false,
      reasonCode: 'insufficientScheduledTrend',
      reason: '缺少足够间隔开的定时采集价格点'
    };
  }
  if (!recentVerification) {
    return {
      sufficient: false,
      reasonCode: 'missingRecentVerification',
      reason: '缺少近期成功复核'
    };
  }
  return { sufficient: true, reasonCode: 'sufficient', reason: '趋势证据充足' };
}

function buildPrediction({
  watchItem,
  primarySeries,
  bestAvailableQuote,
  historicalReferences,
  coldStartPrior,
  sufficient,
  now
}) {
  const current = bestAvailableQuote?.totalPayablePrice?.amountCents ?? null;
  const prices = primarySeries.map((point) => point.priceCents);
  const baseline = current ?? prices.at(-1) ?? watchItem.targetPriceCents ?? historicalReferences[0]?.priceCents ?? 1;
  const low = prices.length > 0 ? Math.min(...prices, baseline) : Math.round(baseline * 0.96);
  const high = prices.length > 0 ? Math.max(...prices, baseline) : Math.round(baseline * 1.08);
  return {
    watchItemID: watchItem.id,
    generatedAt: now,
    lowCents: low,
    highCents: Math.max(high, low),
    buyWindowStart: datePart(now),
    buyWindowEnd: datePlusDays(now, sufficient ? 2 : 3),
    confidence: sufficient ? 'medium' : 'low',
    primarySeries,
    covariates: {
      historicalReferenceCount: historicalReferences.length,
      coldStartPriorCount: coldStartPrior.length
    },
    uncertainty: sufficient
      ? ['平台报价仍可能变化，请以官方渠道实时价格为准']
      : ['价格点不足，当前预测只能作为弱参考'],
    disclaimer: '价格预测仅供参考，请以官方渠道实际价格为准。'
  };
}

function buildDecisionGuidance({
  watchItem,
  prediction,
  priceEvidenceSufficiency,
  bestAvailableQuote,
  primarySeries,
  historicalReferences,
  coldStartPrior,
  now
}) {
  const tier = guidanceTier({ watchItem, prediction, priceEvidenceSufficiency, bestAvailableQuote });
  return {
    id: `${watchItem.id}@${now}:decision-guidance`,
    watchItemID: watchItem.id,
    generatedAt: now,
    tier,
    confidence: prediction.confidence,
    summary: summaryForTier(tier, priceEvidenceSufficiency),
    evidenceStack: [
      ...(bestAvailableQuote ? [{ type: 'BestAvailableQuote', value: bestAvailableQuote }] : []),
      ...primarySeries.slice(-5).map((point) => ({ type: 'PricePoint', value: point })),
      ...historicalReferences.map((reference) => ({ type: 'HistoricalReference', value: reference, note: '参考信息，不作为真实价格点' })),
      ...coldStartPrior.map((prior) => ({ type: 'ColdStartPrior', value: prior, note: '弱先验，只影响低置信预测' })),
      { type: 'PriceEvidenceSufficiency', value: priceEvidenceSufficiency }
    ],
    uncertainties: prediction.uncertainty,
    disclaimer: prediction.disclaimer
  };
}

function guidanceTier({ watchItem, prediction, priceEvidenceSufficiency, bestAvailableQuote }) {
  if (!bestAvailableQuote) return '数据不足';
  if (!priceEvidenceSufficiency.sufficient) return '设置提醒';
  const current = bestAvailableQuote.totalPayablePrice.amountCents;
  if (watchItem.targetPriceCents && current <= watchItem.targetPriceCents) return '可考虑预订';
  if (prediction.lowCents < current * 0.98) return '建议观察';
  return '设置提醒';
}

function usablePrimarySeries(priceTrend) {
  return (priceTrend?.points ?? [])
    .filter((point) => point?.sourceRecordType === 'PricePoint' || point?.priceCents)
    .map((point) => ({
      id: point.id,
      watchItemID: point.watchItemID,
      timestamp: point.timestamp,
      priceCents: point.priceCents ?? point.totalPayablePrice?.amountCents,
      collectionMethod: point.collectionMethod,
      provider: point.provider,
      concreteOfferID: point.concreteOfferID,
      collectionWindow: point.collectionWindow
    }))
    .filter((point) => Number.isInteger(point.priceCents))
    .sort((a, b) => String(a.timestamp).localeCompare(String(b.timestamp)));
}

function summaryForTier(tier, sufficiency) {
  switch (tier) {
    case '可考虑预订':
      return '当前价已满足你的条件，可考虑去官方渠道确认';
    case '建议观察':
      return '短期仍可能出现更优价格，建议继续观察';
    case '设置提醒':
      return `建议继续监控并设置提醒：${sufficiency.reason}`;
    default:
      return `数据不足：${sufficiency.reason}`;
  }
}

function datePart(value) {
  return String(value ?? '').slice(0, 10);
}

function datePlusDays(value, days) {
  const base = new Date(value);
  if (Number.isNaN(base.getTime())) return datePart(value);
  return new Date(base.getTime() + days * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
}
