import CoreData
import Foundation

@objc(WatchlistItemEntity)
final class WatchlistItemEntity: NSManagedObject {
    @NSManaged var symbol: String
    @NSManaged var sortIndex: Int16
    @NSManaged var addedAt: Date

    func toRecord() -> WatchlistEntry {
        WatchlistEntry(symbol: symbol, sortIndex: sortIndex, addedAt: addedAt)
    }
}

@objc(PositionEntity)
final class PositionEntity: NSManagedObject {
    @NSManaged var symbol: String
    @NSManaged var shares: NSDecimalNumber
    @NSManaged var avgCost: NSDecimalNumber
    @NSManaged var orders: Set<OrderEntity>?

    func toRecord() -> PositionRecord {
        PositionRecord(
            symbol: symbol,
            shares: shares.decimalValue,
            avgCost: avgCost.decimalValue
        )
    }
}

@objc(OrderEntity)
final class OrderEntity: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var symbol: String
    @NSManaged var side: String
    @NSManaged var shares: NSDecimalNumber
    @NSManaged var price: NSDecimalNumber
    @NSManaged var filledAt: Date
    @NSManaged var position: PositionEntity?

    func toRecord() -> OrderRecord {
        OrderRecord(
            id: id,
            symbol: symbol,
            side: TradeSide(rawValue: side) ?? .buy,
            shares: shares.decimalValue,
            price: price.decimalValue,
            filledAt: filledAt
        )
    }
}

@objc(AccountEntity)
final class AccountEntity: NSManagedObject {
    @NSManaged var cash: NSDecimalNumber
    @NSManaged var startingCash: NSDecimalNumber
    @NSManaged var createdAt: Date

    func toRecord() -> AccountSummary {
        AccountSummary(
            cash: cash.decimalValue,
            startingCash: startingCash.decimalValue,
            createdAt: createdAt
        )
    }
}

@objc(LimitOrderEntity)
final class LimitOrderEntity: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var symbol: String
    @NSManaged var side: String
    @NSManaged var shares: NSDecimalNumber
    @NSManaged var limitPrice: NSDecimalNumber
    @NSManaged var status: String
    @NSManaged var createdAt: Date
    @NSManaged var filledAt: Date?

    func toRecord() -> LimitOrderRecord {
        LimitOrderRecord(
            id: id,
            symbol: symbol,
            side: TradeSide(rawValue: side) ?? .buy,
            shares: shares.decimalValue,
            limitPrice: limitPrice.decimalValue,
            status: LimitOrderStatus(rawValue: status) ?? .pending,
            createdAt: createdAt,
            filledAt: filledAt
        )
    }
}

@objc(PriceAlertEntity)
final class PriceAlertEntity: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var symbol: String
    @NSManaged var targetPrice: NSDecimalNumber
    @NSManaged var direction: String
    @NSManaged var isActive: Bool
    @NSManaged var createdAt: Date
    @NSManaged var triggeredAt: Date?

    func toRecord() -> PriceAlertRecord {
        PriceAlertRecord(
            id: id,
            symbol: symbol,
            targetPrice: targetPrice.decimalValue,
            direction: AlertDirection(rawValue: direction) ?? .above,
            isActive: isActive,
            createdAt: createdAt,
            triggeredAt: triggeredAt
        )
    }
}

/// One ticker's price on the day the current account started (or was last reset). Written in
/// the same save as the account change, so the two never disagree.
@objc(StartPriceEntity)
final class StartPriceEntity: NSManagedObject {
    @NSManaged var symbol: String
    @NSManaged var price: NSDecimalNumber
}
