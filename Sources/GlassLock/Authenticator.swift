import Foundation
import LocalAuthentication
import OpenDirectory

/// Verifies the current macOS user via Touch ID or their login password.
enum Authenticator {
    static var canUseTouchID: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    /// Throws the LocalAuthentication error so the caller can show why it failed.
    /// Call `context.invalidate()` to cancel a pending scan.
    static func authenticateWithTouchID(_ context: LAContext) async throws {
        context.localizedFallbackTitle = "" // Password is entered on the glass, not in the system sheet.
        _ = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "unlock the screen")
    }

    /// Checks the password against the current user's local account. Blocking; call off the main thread.
    static func verifyPassword(_ password: String) -> Bool {
        do {
            let node = try ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeAuthentication))
            let record = try node.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil)
            try record.verifyPassword(password)
            return true
        } catch {
            return false
        }
    }
}
