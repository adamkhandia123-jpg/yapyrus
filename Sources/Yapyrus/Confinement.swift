import Foundation

@_silgen_name("sandbox_init")
private func sandbox_init(_ profile: UnsafePointer<CChar>, _ flags: UInt64,
                          _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32

/// Locks this process out of personal files, the internet and other programs. macOS enforces it,
/// and it can't be undone while Yapyrus is running, whatever permissions are switched on.
enum Confinement {
    private(set) static var active = false

    /// Call first, before anything else runs.
    static func begin(alsoReading file: String? = nil) {
        var message: UnsafeMutablePointer<CChar>?
        active = sandbox_init(profile(home: NSHomeDirectory(), file: file), 0, &message) == 0
        if !active { NSLog("Yapyrus: could not confine: \(message.map { String(cString: $0) } ?? "unknown")") }
    }

    static func profile(home: String, file: String?) -> String {
        // Quotes and backslashes in a file name must not be able to change the rules.
        func quoted(_ path: String) -> String {
            "\"" + path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let chosen = file.map { "(allow file-read-data (literal \(quoted(URL(fileURLWithPath: $0).resolvingSymlinksInPath().path))))" } ?? ""
        let library = home + "/Library"
        let own = ["/Application Support/Yapyrus", "/Caches/local.yapyrus.app", "/Caches/Yapyrus",
                   "/HTTPStorages/local.yapyrus.app", "/Saved Application State/local.yapyrus.app.savedState"]
        let readable = ["/Application Support/FluidAudio/Models", "/Fonts",
                        "/Keyboard Layouts", "/Input Methods", "/Colors"]
        func paths(_ list: [String]) -> String { list.map { "(subpath \"\(library)\($0)\")" }.joined(separator: " ") }
        return """
        (version 1)
        (allow default)
        (deny network*)
        (allow network-outbound \(LocalAI.allCases.map { "(remote ip \"localhost:\($0.port)\")" }.joined(separator: " ")))
        (deny process-exec* process-fork)
        (deny appleevent-send)
        (deny file-read-data file-write* (subpath "/Users") (subpath "/Volumes"))
        (allow file-read-data (subpath "\(home)/Applications") (subpath \(quoted(Bundle.main.bundlePath)))
            (literal "\(library)/Application Support/Spokenly/dictation_stats_local.json") \(paths(readable)))
        (allow file-read-data (regex #"^\(NSRegularExpression.escapedPattern(for: library))/Preferences/(ByHost/)?\\.GlobalPreferences"))
        (allow file-read-data file-write* \(paths(own))
            (regex #"^\(NSRegularExpression.escapedPattern(for: library))/Preferences/local\\.yapyrus\\.app\\.plist"))
        \(chosen)
        """
    }

    struct Check: Identifiable {
        let name: String
        let blocked: Bool
        var id: String { name }
    }

    /// Really tries to reach each of these, and reports whether macOS refused. Nothing is read if it works.
    static func checks() -> [Check] {
        let home = NSHomeDirectory()
        let folders = [("Photos and Recently Deleted", "Pictures/Photos Library.photoslibrary"), ("Pictures", "Pictures"), ("Documents", "Documents"),
                       ("Desktop", "Desktop"), ("Downloads", "Downloads"), ("Messages", "Library/Messages"), ("Mail", "Library/Mail"),
                       ("Passwords and keys", ".ssh"), ("Other apps’ settings", "Library/Preferences")]
        return folders.map { name, path in
            let handle = opendir(home + "/" + path)
            if let handle { closedir(handle) }
            return Check(name: name, blocked: handle == nil)
        } + [Check(name: "The internet", blocked: !canReachInternet())]
    }

    private static func canReachInternet() -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(443).bigEndian
        address.sin_addr.s_addr = inet_addr("1.1.1.1")
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        // Being refused by macOS is what matters. Simply being offline doesn't count as blocked.
        return result == 0 || errno != EPERM
    }
}
