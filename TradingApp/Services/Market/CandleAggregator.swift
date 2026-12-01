import Foundation

/// Rolls incoming price ticks into OHLC candles aligned to fixed time buckets.
final class CandleAggregator {
    let bucketDuration: TimeInterval
    let maxCandles: Int
    private(set) var candles: [Candle]

    init(bucketDuration: TimeInterval, maxCandles: Int = 240, initialCandles: [Candle] = []) {
        precondition(bucketDuration > 0, "bucketDuration must be positive")
        precondition(maxCandles > 0, "maxCandles must be positive")
        self.bucketDuration = bucketDuration
        self.maxCandles = maxCandles
        self.candles = Array(initialCandles.suffix(maxCandles))
    }

    /// Floors `timestamp` to the start of its OHLC time bucket.
    func bucketStart(for timestamp: Date) -> Date {
        let epoch = timestamp.timeIntervalSince1970
        let bucketIndex = floor(epoch / bucketDuration)
        return Date(timeIntervalSince1970: bucketIndex * bucketDuration)
    }

    /// Appends a new price tick and returns the updated candle array.
    @discardableResult
    func appendTick(price: Decimal, timestamp: Date, volume: Int = 100) -> [Candle] {
        let bucketDate = bucketStart(for: timestamp)

        if let lastIndex = candles.indices.last {
            let lastBucket = candles[lastIndex].timestamp
            if abs(lastBucket.timeIntervalSince(bucketDate)) < 0.0001 {
                var updated = candles[lastIndex]
                updated.high = max(updated.high, price)
                updated.low = min(updated.low, price)
                updated.close = price
                updated.volume += max(0, volume)
                candles[lastIndex] = updated
                return candles
            } else if bucketDate < lastBucket {
                // Ignore out-of-order stale ticks older than the latest candle bucket.
                return candles
            }
        }

        let newCandle = Candle(
            timestamp: bucketDate,
            open: price,
            high: price,
            low: price,
            close: price,
            volume: max(0, volume)
        )
        candles.append(newCandle)
        if candles.count > maxCandles {
            candles.removeFirst(candles.count - maxCandles)
        }
        return candles
    }
}
