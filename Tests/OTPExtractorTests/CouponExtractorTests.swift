import XCTest
import OTPExtractor
import OTPCatcherCore

final class CouponExtractorTests: XCTestCase {
    func testRidgeGift10IsCouponNotOTP() {
        let body = """
        Ridge
        Here's 10% off your next wallet.
        Use code GIFT10 at checkout.
        """
        XCTAssertNil(CodeExtractor.extract(from: body), "GIFT10 must not land in Codes")
        let classified = MessageClassifier.classify(from: body)
        guard case .coupon(let coupon) = classified else {
            return XCTFail("expected coupon, got \(String(describing: classified))")
        }
        XCTAssertEqual(coupon.code, "GIFT10")
        XCTAssertEqual(coupon.offer, "10% off")
    }

    func testPromoCodeSave20IsCoupon() {
        let body = "Members: use promo code SAVE20 when you order today for 20% off."
        XCTAssertNil(CodeExtractor.extract(from: body))
        let classified = MessageClassifier.classify(from: body)
        guard case .coupon(let coupon) = classified else {
            return XCTFail("expected coupon, got \(String(describing: classified))")
        }
        XCTAssertEqual(coupon.code, "SAVE20")
        XCTAssertEqual(coupon.offer, "20% off")
    }

    func testCouponWithDollarOffAndExpiry() {
        let body = "Apply code DEAL50 for $50 off. Expires January 15, 2027."
        guard case .coupon(let coupon) = MessageClassifier.classify(from: body) else {
            return XCTFail("expected coupon")
        }
        XCTAssertEqual(coupon.code, "DEAL50")
        XCTAssertEqual(coupon.offer, "$50 off")
        XCTAssertEqual(coupon.expiryText?.lowercased().contains("january 15"), true)
        XCTAssertNotNil(coupon.expiresAt)
    }

    func testCouponExpiresInDays() {
        let body = "Use code GIFT10 — 10% off. Expires in 7 days."
        guard case .coupon(let coupon) = MessageClassifier.classify(from: body) else {
            return XCTFail("expected coupon")
        }
        XCTAssertEqual(coupon.code, "GIFT10")
        XCTAssertNotNil(coupon.expiresAt)
        let days = coupon.expiresAt!.timeIntervalSinceNow / 86_400
        XCTAssertGreaterThan(days, 6)
        XCTAssertLessThan(days, 8)
    }

    func testLoginCodeIsNotACoupon() {
        let body = "Your Hevy verification code is 534339. This code will expire in 5 minutes."
        let classified = MessageClassifier.classify(from: body)
        guard case .verification(let code) = classified else {
            return XCTFail("expected OTP, got \(String(describing: classified))")
        }
        XCTAssertEqual(code.value, "534339")
        XCTAssertNil(CouponExtractor.extract(from: body))
    }

    func testHevyFollowingCodeIsOTP() {
        let body = """
        Hevy
        Enter the following code into the app

        534339
        """
        XCTAssertEqual(CodeExtractor.extract(from: body)?.value, "534339")
        guard case .verification(let code) = MessageClassifier.classify(from: body) else {
            return XCTFail("expected OTP")
        }
        XCTAssertEqual(code.value, "534339")
    }

    func testGoogleGDashStillOTP() {
        XCTAssertEqual(
            CodeExtractor.extract(from: "G-123456 is your Google verification code.")?.value,
            "123456"
        )
    }

    func testRejectsPlainWordGOOGLEInBothLists() {
        let body = """
        Google Account
        A new sign-in on Windows.
        GOOGLE
        Review your activity. Newsletter for 2026.
        """
        XCTAssertNil(CodeExtractor.extract(from: body))
        XCTAssertNil(CouponExtractor.extract(from: body))
        XCTAssertNil(MessageClassifier.classify(from: body))
    }

    func testRejectsREVIEWSHeadingInBothLists() {
        let body = """
        You have new reviews this week.
        REVIEWS
        Read what customers wrote.
        """
        XCTAssertNil(CodeExtractor.extract(from: body))
        XCTAssertNil(CouponExtractor.extract(from: body))
        XCTAssertNil(MessageClassifier.classify(from: body))
    }

    func testRejectsYear2026InBothLists() {
        let body = "Welcome to the 2026 product roadmap newsletter. See what's new this year."
        XCTAssertNil(CodeExtractor.extract(from: body))
        XCTAssertNil(CouponExtractor.extract(from: body))
        XCTAssertNil(MessageClassifier.classify(from: body))

        let dated = "Your meeting is on 12/01/2026 at the office."
        XCTAssertNil(MessageClassifier.classify(from: dated))
    }

    func testCouponDoesNotPickYearNextToPromoCopy() {
        let body = "Use code GIFT10 for 10% off your 2026 collection."
        guard case .coupon(let coupon) = MessageClassifier.classify(from: body) else {
            return XCTFail("expected coupon")
        }
        XCTAssertEqual(coupon.code, "GIFT10")
        XCTAssertNotEqual(coupon.code, "2026")
    }

    func testBareLettersAreNeverCodes() {
        XCTAssertNil(CodeExtractor.extract(from: "GOOGLE", context: .init(isShortMessage: true)))
        XCTAssertNil(CodeExtractor.extract(from: "REVIEWS", context: .init(isShortMessage: true)))
        XCTAssertNil(CouponExtractor.extract(from: "Use code GOOGLE today."))
        XCTAssertNil(CouponExtractor.extract(from: "Use code REVIEWS today."))
    }
}

final class SenderParserTests: XCTestCase {
    func testFromDisplayNameNotBody() {
        XCTAssertEqual(SenderParser.fromEmailHeader("Ridge <hello@ridge.com>"), "Ridge")
        XCTAssertEqual(SenderParser.fromEmailHeader("\"Hevy\" <noreply@hevyapp.com>"), "Hevy")
        XCTAssertEqual(SenderParser.fromEmailHeader("Google <no-reply@google.com>"), "Google")
        XCTAssertEqual(SenderParser.fromEmailHeader("noreply@accounts.google.com"), "Accounts")
    }

    func testBrandPrefixOnlyOnShortSMS() {
        XCTAssertEqual(SenderParser.brandPrefix(fromShortSMS: "Hevy: 534339 is your code"), "Hevy")
        XCTAssertNil(SenderParser.brandPrefix(fromShortSMS: "email address. Your Google Account was signed in."))
    }
}

final class CouponStoreTests: XCTestCase {
    func testCouponLimitAndRefresh() {
        var store = CodeStore()
        let now = Date()
        for i in 0..<25 {
            _ = store.insertCoupon(
                CapturedCoupon(
                    code: "SAVE\(i)",
                    sender: "Shop",
                    offer: "10% off",
                    source: .gmail,
                    capturedAt: now
                ),
                now: now
            )
        }
        XCTAssertEqual(store.menuCoupons.count, 20)
        XCTAssertEqual(store.menuCoupons.first?.code, "SAVE24")
    }

    func testKeepsUntilStatedExpiryBeyond30Days() {
        var store = CodeStore()
        let now = Date()
        let far = now.addingTimeInterval(60 * 24 * 3600)
        _ = store.insertCoupon(
            CapturedCoupon(
                code: "GIFT10",
                sender: "Ridge",
                offer: "10% off",
                expiresAt: far,
                expiryText: "expires in 60 days",
                source: .gmail,
                capturedAt: now.addingTimeInterval(-31 * 24 * 3600)
            ),
            now: now
        )
        store.pruneCoupons(now: now)
        XCTAssertEqual(store.coupons.count, 1)

        let noExpiry = CapturedCoupon(
            code: "OLD20",
            sender: "Shop",
            source: .gmail,
            capturedAt: now.addingTimeInterval(-31 * 24 * 3600)
        )
        XCTAssertTrue(noExpiry.isExpired(from: now))
    }

    func testDropsWhenExpiryPassed() {
        let now = Date()
        let coupon = CapturedCoupon(
            code: "GIFT10",
            sender: "Ridge",
            expiresAt: now.addingTimeInterval(-60),
            source: .gmail,
            capturedAt: now.addingTimeInterval(-3600)
        )
        XCTAssertTrue(coupon.isExpired(from: now))
        XCTAssertEqual(coupon.subtitle(from: now).contains("10% off") || coupon.offer == nil, true)
    }
}
