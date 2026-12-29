import CoreServices
import Foundation

public enum ScreenshotLocator {
    public static let domain = "com.apple.screencapture"
    public static let supportedExtensions: Set<String> = ["png", "heic", "jpg", "jpeg"]
    public static let screenCaptureAttribute = "kMDItemIsScreenCapture"

    public static func screenshotFolder(
        defaults: UserDefaults? = UserDefaults(suiteName: domain),
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let fallback = home.appendingPathComponent("Desktop", isDirectory: true)
        guard let raw = defaults?.string(forKey: "location")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty
        else { return fallback }

        if raw.hasPrefix("file://"), let url = URL(string: raw), url.isFileURL {
            return url.standardizedFileURL
        }
        if raw == "~" {
            return home.standardizedFileURL
        }
        if raw.hasPrefix("~/") {
            return home.appendingPathComponent(String(raw.dropFirst(2)), isDirectory: true).standardizedFileURL
        }
        let expanded = (raw as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") {
            return URL(fileURLWithPath: expanded, isDirectory: true).standardizedFileURL
        }
        return home.appendingPathComponent(expanded, isDirectory: true).standardizedFileURL
    }

    public static func customNamePrefix(defaults: UserDefaults? = UserDefaults(suiteName: domain)) -> String? {
        guard let name = defaults?.string(forKey: "name")?.trimmingCharacters(in: .whitespaces), !name.isEmpty else {
            return nil
        }
        return name + " "
    }

    public static func isSupportedImage(_ url: URL) -> Bool {
        !url.lastPathComponent.hasPrefix(".") && supportedExtensions.contains(url.pathExtension.lowercased())
    }

    public static func matchesScreenshotName(_ filename: String, customPrefix: String? = nil) -> Bool {
        var prefixes = ["Screenshot ", "Screen Shot "]
        if let customPrefix { prefixes.append(customPrefix) }
        return prefixes.contains { filename.hasPrefix($0) }
    }

    public static func hasScreenCaptureMetadata(_ url: URL) -> Bool {
        if let flag = extendedAttributeFlag(url) {
            return flag
        }
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL),
              let value = MDItemCopyAttribute(item, screenCaptureAttribute as CFString)
        else { return false }
        return (value as? NSNumber)?.boolValue ?? false
    }

    public static func isScreenshot(_ url: URL, customPrefix: String? = nil) -> Bool {
        guard isSupportedImage(url) else { return false }
        return matchesScreenshotName(url.lastPathComponent, customPrefix: customPrefix) || hasScreenCaptureMetadata(url)
    }

    /// macOS stores the screen-capture flag as an xattr before Spotlight indexes it.
    private static func extendedAttributeFlag(_ url: URL) -> Bool? {
        let name = "com.apple.metadata:\(screenCaptureAttribute)"
        let path = url.path
        let size = getxattr(path, name, nil, 0, 0, 0)
        guard size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        let read = getxattr(path, name, &buffer, size, 0, 0)
        guard read > 0 else { return nil }
        let data = Data(buffer.prefix(read))
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) else { return nil }
        return (plist as? NSNumber)?.boolValue
    }
}
