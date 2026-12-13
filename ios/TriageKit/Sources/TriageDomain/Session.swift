import Foundation

/// The access token given by the server. Its value never appears in a description, a log or an
/// error message: printing it shows "AccessToken(•••)".
public struct AccessToken: Hashable, Sendable, Codable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable
{
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { "AccessToken(•••)" }

    public var debugDescription: String { description }

    public var customMirror: Mirror {
        Mirror(self, children: [], displayStyle: .struct)
    }
}

/// What the technician types to log in. The password is only kept for the time of the request.
public struct Credentials: Hashable, Sendable, CustomStringConvertible, CustomReflectable {
    public let email: String
    public let password: String
    public let code: String?
    public let deviceName: String

    public init(email: String, password: String, code: String?, deviceName: String) {
        self.email = email
        self.password = password
        self.code = code
        self.deviceName = deviceName
    }

    public var description: String { "Credentials(email: \(email), password: •••, device: \(deviceName))" }

    /// `dump` and the debugger show the address and the device, never the password or the code.
    public var customMirror: Mirror {
        Mirror(self, children: ["email": email, "deviceName": deviceName], displayStyle: .struct)
    }
}

/// A logged-in technician: the token, when it expires, and who it belongs to.
public struct Session: Hashable, Sendable, Codable {
    public let token: AccessToken
    public let expiresAt: Date
    public let technician: Technician

    public init(token: AccessToken, expiresAt: Date, technician: Technician) {
        self.token = token
        self.expiresAt = expiresAt
        self.technician = technician
    }

    public func isExpired(at now: Date) -> Bool {
        expiresAt <= now
    }
}
