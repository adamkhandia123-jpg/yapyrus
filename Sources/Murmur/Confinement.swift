import Foundation

@_silgen_name("sandbox_init")
private func sandbox_init(_ profile: UnsafePointer<CChar>, _ flags: UInt64,
                          _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32

/// Locks this process out of personal files, the internet and other programs. macOS enforces it,
/// and it can't be undone while Murmur is running, whatever permissions are switched on.
enum Confinement {
    private(set) static var active = false

    /// Call first, before anything else runs.
    static func begin(alsoReading file: String? = nil) {
        var message: UnsafeMutablePointer<CChar>?
        active = sandbox_init(profile(home: NSHomeDirectory(), file: file), 0, &message) == 0
        if !active { NSLog("Murmur: could not confine: \(message.map { String(cString: $0) } ?? "unknown")") }
    }

    static func profile(home: String, file: String?) -> String {
        // Quotes and backslashes in a file name must not be able to change the rules.
        func quoted(_ path: String) -> String {
            "\"" + path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let chosen = file.map { "(allow file-read-data (literal \(quoted(URL(fileURLWithPath: $0).resolvingSymlinksInPath().path))))" } ?? ""
        let library = home + "/Library"
        let own = ["/Application Support/Murmur", "/Caches/local.murmur.app", "/Caches/Murmur",
                   "/HTTPStorages/local.murmur.app", "/Saved Application State/local.murmur.app.savedState"]
        let readable = ["/Application Support/FluidAudio/Models/parakeet-tdt-0.6b-v2-coreml", "/Fonts",
                        "/Keyboard Layouts", "/Input Methods", "/Colors"]
        func paths(_ list: [String]) -> String { list.map { "(subpath \"\(library)\($0)\")" }.joined(separator: " ") }
        return """
        (version 1)
        (allow default)
        (deny network*)
        (deny process-exec* process-fork)
        (deny appleevent-send)
        (deny file-read-data file-write* (subpath "/Users") (subpath "/Volumes"))
        (allow file-read-data (subpath "\(home)/Applications") (subpath \(quoted(Bundle.main.bundlePath)))
            (literal "\(library)/Application Support/Spokenly/dictation_stats_local.json") \(paths(readable)))
        (allow file-read-data (regex #"^\(NSRegularExpression.escapedPattern(for: library))/Preferences/(ByHost/)?\\.GlobalPreferences"))
        (allow file-read-data file-write* \(paths(own))
            (regex #"^\(NSRegularExpression.escapedPattern(for: library))/Preferences/local\\.murmur\\.app\\.plist"))
        \(chosen)
        """
    }

    /// `Murmur --check-access` tries to reach personal data and prints what happened. It never prints contents.
    static func report() {
        print("confined: \(active)")
        let home = NSHomeDirectory()
        for folder in ["Pictures", "Pictures/Photos Library.photoslibrary", "Documents", "Desktop", "Downloads",
                       "Library/Messages", "Library/Mail", "Library/Preferences", "Library/Application Support/Spokenly/History", ".ssh"] {
            let handle = opendir(home + "/" + folder)
            print("  \(folder): \(handle == nil ? "blocked (\(String(cString: strerror(errno))))" : "OPEN")")
            if let handle { closedir(handle) }
        }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(443).bigEndian
        address.sin_addr.s_addr = inet_addr("1.1.1.1")
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        print("  internet: \(result == 0 ? "OPEN" : "blocked (\(String(cString: strerror(errno))))")")
        close(fd)
    }
}
