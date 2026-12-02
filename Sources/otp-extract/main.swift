#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif
import Foundation
import OTPExtractor

@main
enum OTPExtract {
    static func main() {
        let args = CommandLine.arguments.dropFirst()
        let input: String
        if args.isEmpty || args.first == "-" {
            input = readStdin()
        } else {
            input = args.joined(separator: " ")
        }

        if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            fputs("usage: otp-extract [message text]\n       echo 'your code is 123456' | otp-extract\n", stderr)
            exit(2)
        }

        switch MessageClassifier.classify(from: input) {
        case .verification(let code):
            print(code.value)
            exit(0)
        case .coupon(let coupon):
            var line = coupon.code
            if let offer = coupon.offer { line += "  (\(offer))" }
            print(line)
            fputs("(coupon — not a login code; not auto-copied in the app)\n", stderr)
            exit(0)
        case nil:
            fputs("No verification code or coupon found\n", stderr)
            exit(1)
        }
    }

    private static func readStdin() -> String {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
