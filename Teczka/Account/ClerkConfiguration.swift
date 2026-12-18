import Foundation

enum ClerkConfiguration {
    static let publishableKey: String? = {
        if let key = Bundle.main.object(forInfoDictionaryKey: "RoleStitchClerkKey") as? String,
           key.hasPrefix("pk_live_") { return key }
        guard let url = Bundle.main.url(forResource: "ClerkDevelopment", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let values = try? PropertyListDecoder().decode([String: String].self, from: data),
              let key = values["PublishableKey"], key.hasPrefix("pk_test_") else { return nil }
        return key
    }()
}
