import XCTest
import OTPExtractor

/// Extra corpus pulled from wording real services actually send.
final class RealisticCorpusTests: XCTestCase {
    private struct Sample {
        let name: String
        let body: String
        let expect: String?
        let sms: Bool

        init(_ name: String, expect: String?, sms: Bool = false, _ body: String) {
            self.name = name
            self.body = body
            self.expect = expect
            self.sms = sms
        }
    }

    func testCorpus() {
        let samples: [Sample] = [
            Sample("hevy-sms", expect: "534339", sms: true, "Your Hevy code is 534339"),
            Sample("google-email", expect: "246810", """
                Google
                246810 is your Google verification code.
                """),
            Sample("facebook", expect: "318204", "Facebook: 318204 is your confirmation code. Don't share it."),
            Sample("chase-sms", expect: "472910", sms: true, "Your Chase one-time code is 472910. We'll never call to ask for this."),
            Sample("coinbase", expect: "883100", "Your Coinbase verification code is 883100. It expires in 10 minutes."),
            Sample("aws", expect: "051933", "Amazon Web Services: Your authentication code is 051933."),
            Sample("notion", expect: "624018", "Your Notion login code is 624018. This code expires in 15 minutes."),
            Sample("linear", expect: "220184", "Use this code to sign in to Linear: 220184"),
            Sample("figma", expect: "991200", "Your Figma verification code: 991200"),
            Sample("dropbox", expect: "440281", "Your Dropbox security code is 440281."),
            Sample("icloud", expect: "104938", "Your Apple ID Verification Code is: 104938 Don't share it with anyone."),
            Sample("sms-code-only", expect: "882211", sms: true, "882211"),
            Sample("newsletter", expect: nil, "This week in running: 5 workouts you can finish in 2026. Open the app."),
            Sample("shipping", expect: nil, "Good news — order 441209 was delivered today. Rate your courier."),
            Sample("calendar", expect: nil, "Event: Dinner on 11/30/2026. Add to calendar?"),
            Sample("mfa-phrase", expect: "667788", "Complete two-factor authentication with code 667788."),
            Sample("passcode-word", expect: "135799", "Your one time passcode 135799 expires soon."),
            Sample("login-code-word", expect: "246801", "Here is your login code 246801 for Luis's account."),
            Sample("promo-save", expect: nil, "Members: use promo code SAVE15 when you order today."),
            Sample("phone-plus", expect: nil, "Reply STOP to +14155550199 to unsubscribe from alerts."),
        ]

        for sample in samples {
            let got = CodeExtractor.extract(
                from: sample.body,
                context: .init(isShortMessage: sample.sms)
            )?.value
            XCTAssertEqual(got, sample.expect, sample.name)
        }
    }
}
