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

        if let code = CodeExtractor.extract(from: input) {
            print(code.value)
            exit(0)
        } else {
            fputs("No verification code found\n", stderr)
            exit(1)
        }
    }

    private static func readStdin() -> String {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
