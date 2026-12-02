import Foundation

/// Ring buffer of recently captured codes and coupons. Stores no message bodies.
public struct CodeStore: Sendable, Equatable {
    public private(set) var codes: [CapturedCode]
    public private(set) var coupons: [CapturedCoupon]

    public init(codes: [CapturedCode] = [], coupons: [CapturedCoupon] = []) {
        self.codes = Array(codes.prefix(AppConstants.memoryLimit))
        self.coupons = Array(coupons.prefix(AppConstants.couponLimit))
    }

    /// Inserts `code` at the front unless the same value arrived recently.
    @discardableResult
    public mutating func insert(_ code: CapturedCode, now: Date = Date()) -> Bool {
        pruneCodes(now: now)
        if codes.contains(where: {
            $0.value == code.value && now.timeIntervalSince($0.capturedAt) < AppConstants.duplicateWindow
        }) {
            return false
        }
        codes.insert(code, at: 0)
        if codes.count > AppConstants.memoryLimit {
            codes = Array(codes.prefix(AppConstants.memoryLimit))
        }
        return true
    }

    @discardableResult
    public mutating func insertCoupon(_ coupon: CapturedCoupon, now: Date = Date()) -> Bool {
        pruneCoupons(now: now)
        if let index = coupons.firstIndex(where: {
            $0.code == coupon.code && $0.sender.caseInsensitiveCompare(coupon.sender) == .orderedSame
        }) {
            coupons.remove(at: index)
        }
        coupons.insert(coupon, at: 0)
        if coupons.count > AppConstants.couponLimit {
            coupons = Array(coupons.prefix(AppConstants.couponLimit))
        }
        return true
    }

    public mutating func pruneCoupons(now: Date = Date()) {
        coupons.removeAll { $0.isExpired(from: now) }
    }

    public mutating func pruneCodes(now: Date = Date()) {
        codes.removeAll { now.timeIntervalSince($0.capturedAt) >= AppConstants.codeRetention }
    }

    /// Newest code still within the 12-hour window (what the global shortcut fills).
    public func latestUnexpired(from now: Date = Date()) -> CapturedCode? {
        codes.first { now.timeIntervalSince($0.capturedAt) < AppConstants.codeRetention }
    }

    public var menuCodes: [CapturedCode] {
        Array(codes.prefix(AppConstants.menuLimit))
    }

    public var menuCoupons: [CapturedCoupon] {
        Array(coupons.prefix(AppConstants.couponLimit))
    }
}
