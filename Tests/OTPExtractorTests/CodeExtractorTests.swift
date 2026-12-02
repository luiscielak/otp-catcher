import XCTest
@testable import OTPExtractor
import OTPCatcherCore

final class CodeExtractorTests: XCTestCase {
    func extract(_ text: String, sender: String? = nil, subject: String? = nil, sms: Bool = false) -> String? {
        CodeExtractor.extract(
            from: text,
            context: .init(sender: sender, subject: subject, isShortMessage: sms)
        )?.value
    }

    // MARK: - Realistic service emails

    func testHevy() {
        XCTAssertEqual(
            extract("Your Hevy verification code is 534339"),
            "534339"
        )
    }

    func testGoogleGDash() {
        XCTAssertEqual(
            extract("G-847291 is your Google verification code."),
            "847291"
        )
    }

    func testGitHub() {
        XCTAssertEqual(
            extract("Your GitHub verification code is 918273.\n\nIf you didn't request this, ignore this email."),
            "918273"
        )
    }

    func testInstagram() {
        XCTAssertEqual(
            extract("Use 442811 to verify your Instagram account. Don't share this code with anyone."),
            "442811"
        )
    }

    func testAmazon() {
        XCTAssertEqual(
            extract("Your Amazon verification OTP is 381904. Don't share this with anyone."),
            "381904"
        )
    }

    func testApple() {
        XCTAssertEqual(
            extract("Your Apple Account Code is 144573. Don't share it with anyone."),
            "144573"
        )
    }

    func testMicrosoft() {
        XCTAssertEqual(
            extract("Your Microsoft account security code is 619204"),
            "619204"
        )
    }

    func testSlackHyphenated() {
        XCTAssertEqual(
            extract("Your Slack confirmation code is 582-910"),
            "582910"
        )
    }

    func testWhatsAppGrouped() {
        XCTAssertEqual(
            extract("WhatsApp code 643-821"),
            "643821"
        )
    }

    func testPayPal() {
        XCTAssertEqual(
            extract("PayPal: 394821 is your security code. Don't share this code with anyone."),
            "394821"
        )
    }

    func testLinkedIn() {
        XCTAssertEqual(
            extract("Your LinkedIn verification code is 156829"),
            "156829"
        )
    }

    func testStripe() {
        XCTAssertEqual(
            extract("Your Stripe verification code is: 204918"),
            "204918"
        )
    }

    func testUberFourDigit() {
        XCTAssertEqual(
            extract("Your Uber code is 2103. Expires in 10 minutes."),
            "2103"
        )
    }

    func testDiscordAlphanumeric() {
        XCTAssertEqual(
            extract("Your Discord login code is 7K2M9P"),
            "7K2M9P"
        )
    }

    func testBankOTP() {
        XCTAssertEqual(
            extract("OTP 847291 for login to your account. Valid for 5 minutes. Never share OTP."),
            "847291"
        )
    }

    func testNetflix() {
        XCTAssertEqual(
            extract("Netflix: Enter code 882104 to sign in. If you didn't request this, change your password."),
            "882104"
        )
    }

    func testDoorDash() {
        XCTAssertEqual(
            extract("Use 440192 to log in to DoorDash. This code expires in 10 minutes."),
            "440192"
        )
    }

    func testXTwitter() {
        XCTAssertEqual(
            extract("Your X confirmation code is 330184."),
            "330184"
        )
    }

    func testSteamGuard() {
        XCTAssertEqual(
            extract("Your Steam Guard mobile authenticator code is P8K2N4 for this sign-in."),
            "P8K2N4"
        )
    }

    func testSubjectContainsCode() {
        XCTAssertEqual(
            extract(
                "If you did not request this, you can ignore the email.",
                subject: "Your verification code is 771209"
            ),
            "771209"
        )
    }

    func testHTMLEmail() {
        let html = """
        <html><body>
        <p>Your verification code is <b>534339</b>.</p>
        <p>This code expires in 10 minutes.</p>
        </body></html>
        """
        XCTAssertEqual(extract(html), "534339")
    }

    func testHTMLEntitiesAndNbsp() {
        let html = "Your code is&nbsp;<strong>112244</strong>"
        XCTAssertEqual(extract(html), "112244"
        )
    }

    func testSpacedDigits() {
        XCTAssertEqual(
            extract("Your verification code is 5 3 4 3 3 9"),
            "534339"
        )
    }

    func testQuotedCode() {
        XCTAssertEqual(
            extract("Enter the code \"882211\" to continue verifying your account."),
            "882211"
        )
    }

    func testCodeColon() {
        XCTAssertEqual(extract("Security code: 998877"), "998877")
    }

    func testOneTimePasscode() {
        XCTAssertEqual(
            extract("Your one-time passcode is 451902. It expires in 5 minutes."),
            "451902"
        )
    }

    func testBareSMS() {
        XCTAssertEqual(
            extract("534339", sms: true),
            "534339"
        )
    }

    func testBareSMSWithHyphen() {
        XCTAssertEqual(
            extract("534-339", sms: true),
            "534339"
        )
    }

    func testShortSMSWithSenderNoise() {
        XCTAssertEqual(
            extract("Hevy: 534339 is your code", sender: "Hevy", sms: true),
            "534339"
        )
    }

    // MARK: - False positives

    func testIgnoresPrice() {
        XCTAssertNil(extract("Your total is $53.43. Thanks for your order."))
        XCTAssertNil(extract("We charged USD 19.99 to your card."))
    }

    func testIgnoresOrderNumberWithoutOTPIntent() {
        XCTAssertNil(extract("Your order #534339 has shipped. Track it in the app."))
    }

    func testIgnoresPhoneNumber() {
        XCTAssertNil(extract("Call us at 415-555-1234 if you need help with your account."))
        XCTAssertNil(extract("From: +1 (415) 555-0199\nSee you tomorrow."))
    }

    func testIgnoresDate() {
        XCTAssertNil(extract("Your meeting is on 12/01/2026 at the office."))
        XCTAssertNil(extract("Invoice dated 2026-12-01 is attached."))
    }

    func testIgnoresYearAlone() {
        XCTAssertNil(extract("Welcome to the 2026 product roadmap newsletter."))
    }

    func testIgnoresZipAndAreaCode() {
        XCTAssertNil(extract("Your zip code 94107 is now eligible for same-day delivery."))
        XCTAssertNil(extract("The area code 415 is included in your plan."))
    }

    func testIgnoresPromoCode() {
        XCTAssertNil(extract("Use code SAVE20 at checkout to get 20% off your next order."))
        XCTAssertNil(extract("Your coupon code DEAL50 expires tonight."))
    }

    func testIgnoresTracking() {
        XCTAssertNil(extract("Tracking number 9400111899223344. Your package is on the way."))
    }

    func testIgnoresCardEndingIn() {
        XCTAssertNil(extract("Your card ending in 1234 was charged $12.00."))
    }

    func testIgnoresPoints() {
        XCTAssertNil(extract("You have 123456 points available to redeem."))
    }

    func testIgnoresReceipt() {
        XCTAssertNil(extract("Receipt for order 882194. Total $41.00. Thanks for shopping."))
    }

    func testDoesNotPickTime() {
        XCTAssertNil(extract("Reminder: standup at 12:30 in the all-hands room."))
    }

    func testIgnoresPercentage() {
        XCTAssertNil(extract("You saved 20% on today's order. See you next time."))
    }

    func testPrefersLabeledCodeOverOrderNumber() {
        let text = """
        Your verification code is 534339.

        Order #9988771 for $12.99 will ship on 12/01/2026.
        """
        XCTAssertEqual(extract(text), "534339")
    }

    func testPrefersSixDigitNearKeywordWhenMultipleNumbers() {
        let text = "Valid for 10 minutes. Your login code is 441122. Help: 18005550199"
        XCTAssertEqual(extract(text), "441122")
    }

    func testEightDigitLabeled() {
        XCTAssertEqual(
            extract("Your verification code is 12345678. Enter it to continue."),
            "12345678"
        )
    }

    func testRejectsThreeDigit() {
        XCTAssertNil(extract("Your verification code is 123. Try again."))
    }

    func testRejectsNineDigit() {
        XCTAssertNil(extract("Your verification code is 123456789 which looks like an id."))
    }

    func testEmptyAndNoise() {
        XCTAssertNil(extract(""))
        XCTAssertNil(extract("   \n\n"))
        XCTAssertNil(extract("Hello, hope you're well!"))
    }

    func testGmailSnippetStyle() {
        XCTAssertEqual(
            extract("Your Hevy verification code is 534339. This code will expire in 5 minutes. If you didn't try to log in, you can ignore this message."),
            "534339"
        )
    }

    func testVerifyYourEmailButtonCopy() {
        // A marketing "please verify your email" with a link, no OTP.
        XCTAssertNil(extract("Please verify your email address by clicking the button below. This link expires in 24 hours."))
    }

    func testRidgeGift10IsNotOTP() {
        XCTAssertNil(extract("Use code GIFT10 at checkout to get 10% off your next Ridge wallet."))
    }

    func testRejectsGOOGLEWord() {
        XCTAssertNil(extract("GOOGLE\nA new sign-in on Windows. Check activity."))
        XCTAssertNil(extract("email address. Your Google Account.", sms: true))
    }

    func testRejectsREVIEWSWord() {
        XCTAssertNil(extract("REVIEWS\nSee what people said about your shop this week."))
    }

    func testHevyFollowingCodeIntoTheApp() {
        XCTAssertEqual(
            extract("Hevy\nEnter the following code into the app\n\n534339"),
            "534339"
        )
    }

    func testRejectsIPv6Fragments() {
        XCTAssertNil(extract(
            "Please confirm the login from 2001:0db8:85a3:0000:0000:8a2e:0370:7334 before continuing."
        ))
        XCTAssertNil(extract(
            "Your verification request for host fe80::1ff:fe23:4567:890a is noted."
        ))
    }

    func testRejectsISODateAndPriceAndPhone() {
        XCTAssertNil(extract("Your account login on 2026-12-01 is confirmed in this message."))
        XCTAssertNil(extract("We charged $19.99 to your card ending in 4242 today."))
        XCTAssertNil(extract("Call us at (415) 555-0199 if you need help with the account."))
        XCTAssertNil(extract("The verification window closes on December 2, 2026 at noon."))
    }

    func testOTPStillExtractedWhenIPv6Present() {
        XCTAssertEqual(
            extract("Your verification code is 534339. Server 2001:db8::1 is unrelated."),
            "534339"
        )
    }
}

final class CodeStoreTests: XCTestCase {
    func testInsertAndMenuLimit() {
        var store = CodeStore()
        let now = Date()
        for i in 0..<7 {
            let added = store.insert(
                CapturedCode(value: "\(100000 + i)", sender: "Test", source: .gmail, capturedAt: now.addingTimeInterval(Double(i))),
                now: now.addingTimeInterval(Double(i))
            )
            XCTAssertTrue(added)
        }
        XCTAssertEqual(store.menuCodes.count, 5)
        XCTAssertEqual(store.menuCodes.first?.value, "100006")
    }

    func testDuplicateWindow() {
        var store = CodeStore()
        let now = Date()
        XCTAssertTrue(store.insert(CapturedCode(value: "534339", sender: "Hevy", source: .gmail, capturedAt: now), now: now))
        XCTAssertFalse(store.insert(CapturedCode(value: "534339", sender: "Hevy", source: .messages, capturedAt: now.addingTimeInterval(20)), now: now.addingTimeInterval(20)))
        XCTAssertEqual(store.codes.count, 1)
    }

    func testStaleAge() {
        let old = CapturedCode(value: "111111", sender: "A", source: .gmail, capturedAt: Date().addingTimeInterval(-16 * 60))
        let fresh = CapturedCode(value: "222222", sender: "B", source: .gmail, capturedAt: Date())
        XCTAssertTrue(old.isStale())
        XCTAssertFalse(fresh.isStale())
        XCTAssertEqual(GmailQuery.recentCodes(lookbackHours: 1), GmailQuery.recentCodes())
        XCTAssertTrue(GmailQuery.recentCodes().contains("newer_than:1h"))
        XCTAssertFalse(GmailQuery.recentCodes().contains("newer_than:10m"))
        XCTAssertTrue(GmailQuery.recentCodes().contains("coupon") || GmailQuery.recentCodes().contains("use code"))
    }

    func testAgeLabel() {
        let now = Date()
        let code = CapturedCode(value: "1", sender: "A", source: .gmail, capturedAt: now.addingTimeInterval(-45))
        XCTAssertEqual(code.ageLabel(from: now), "45s")
        let minutes = CapturedCode(value: "1", sender: "A", source: .gmail, capturedAt: now.addingTimeInterval(-180))
        XCTAssertEqual(minutes.ageLabel(from: now), "3m")
    }

    func testPrunesCodesAfterTwelveHoursAndKeepsLatestUnexpired() {
        var store = CodeStore()
        let now = Date()
        let stale = CapturedCode(
            value: "111111",
            sender: "Old",
            source: .gmail,
            capturedAt: now.addingTimeInterval(-12 * 60 * 60 - 1)
        )
        let fresh = CapturedCode(
            value: "222222",
            sender: "New",
            source: .gmail,
            capturedAt: now.addingTimeInterval(-60)
        )
        XCTAssertTrue(store.insert(stale, now: stale.capturedAt))
        XCTAssertTrue(store.insert(fresh, now: now))
        store.pruneCodes(now: now)
        XCTAssertEqual(store.codes.map(\.value), ["222222"])
        XCTAssertEqual(store.latestUnexpired(from: now)?.value, "222222")
    }
}
