import Combine
import Foundation

public final class SettingsStore: ObservableObject {
    public enum Key {
        public static let autoCopyScreenshots = "autoCopyScreenshots"
        public static let deleteSourceFileWithHistory = "deleteSourceFileWithHistory"
    }

    private let defaults: UserDefaults

    @Published public var autoCopyScreenshots: Bool {
        didSet { defaults.set(autoCopyScreenshots, forKey: Key.autoCopyScreenshots) }
    }

    @Published public var deleteSourceFileWithHistory: Bool {
        didSet { defaults.set(deleteSourceFileWithHistory, forKey: Key.deleteSourceFileWithHistory) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.autoCopyScreenshots: true,
            Key.deleteSourceFileWithHistory: true
        ])
        autoCopyScreenshots = defaults.bool(forKey: Key.autoCopyScreenshots)
        deleteSourceFileWithHistory = defaults.bool(forKey: Key.deleteSourceFileWithHistory)
    }
}
