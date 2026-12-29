import CryptoKit
import Foundation

let args = CommandLine.arguments
guard args.count == 6, let rawKey = Data(base64Encoded: args[1]) else {
    fatalError("Expected a trusted public key and two file/signature pairs")
}
let key = try Curve25519.Signing.PublicKey(rawRepresentation: rawKey)
for index in [2, 4] {
    let file = URL(fileURLWithPath: args[index])
    let data = try Data(contentsOf: file)
    guard let signature = Data(base64Encoded: args[index + 1]),
          key.isValidSignature(signature, for: data) else {
        print("Signature verification failed for \(file.lastPathComponent)")
        exit(1)
    }
}
