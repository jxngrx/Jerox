import CryptoKit
import Foundation
import IOKit.pwr_mgt

// MARK: - Keep Awake (IOKit Power Assertion)

@Observable
final class KeepAwakeService {
    static let shared = KeepAwakeService()
    private(set) var isActive = false
    private(set) var endsAt: Date?
    @ObservationIgnored private var assertionID: IOPMAssertionID = 0
    @ObservationIgnored private var timer: Timer?

    func toggle() {
        isActive ? stop() : start(minutes: nil)
    }

    func start(minutes: Int?) {
        stop()
        var id: IOPMAssertionID = 0
        let reason = "Jerox Keep Awake" as CFString
        let res = IOPMAssertionCreateWithName(
            kIOPMAssertionTypeNoDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &id
        )
        guard res == kIOReturnSuccess else { return }
        assertionID = id
        isActive = true
        if let minutes, minutes > 0 {
            let end = Date().addingTimeInterval(TimeInterval(minutes * 60))
            endsAt = end
            let t = Timer(timeInterval: TimeInterval(minutes * 60), repeats: false) { [weak self] _ in
                self?.stop()
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else {
            endsAt = nil
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        endsAt = nil
        if isActive {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            isActive = false
        }
    }
}

// MARK: - Bulk Rename Preview

struct RenameRule {
    var find = ""
    var replace = ""
    var useRegex = false
    var prefix = ""
    var suffix = ""
    var addNumber = false
    var startNumber = 1
    var caseMode: RenameCase = .keep
}

enum RenameCase: String, CaseIterable, Identifiable {
    case keep = "Keep", lower = "lower", upper = "UPPER", slug = "slug"
    var id: String { rawValue }
}

func previewRename(names: [String], rule: RenameRule) -> [(old: String, new: String)] {
    names.enumerated().map { idx, name in
        let url = URL(fileURLWithPath: name)
        let ext = url.pathExtension
        var stem = url.deletingPathExtension().lastPathComponent
        if !rule.find.isEmpty {
            if rule.useRegex {
                stem = stem.replacingOccurrences(of: rule.find, with: rule.replace, options: .regularExpression)
            } else {
                stem = stem.replacingOccurrences(of: rule.find, with: rule.replace)
            }
        }
        switch rule.caseMode {
        case .keep: break
        case .lower: stem = stem.lowercased()
        case .upper: stem = stem.uppercased()
        case .slug: stem = slugify(stem)
        }
        let num = rule.addNumber ? String(format: "_%03d", rule.startNumber + idx) : ""
        let finalStem = rule.prefix + stem + rule.suffix + num
        let finalName = ext.isEmpty ? finalStem : "\(finalStem).\(ext)"
        return (name, finalName)
    }
}

// MARK: - Directory Tree & Disk Breakdown

func buildDirectoryTree(url: URL, maxDepth: Int = 3, ignoreCommon: Bool = true) -> String {
    let ignored: Set<String> = [".git", "node_modules", "build", "DerivedData", ".DS_Store", ".swiftpm", "__pycache__"]
    var lines = [url.lastPathComponent + "/"]
    func walk(_ dir: URL, prefix: String, depth: Int) {
        guard depth <= maxDepth else { return }
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: ignoreCommon ? [.skipsHiddenFiles] : []
        ) else { return }
        let sorted = children
            .filter { !ignoreCommon || !ignored.contains($0.lastPathComponent) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        for (i, item) in sorted.enumerated() {
            let isLast = i == sorted.count - 1
            let branch = isLast ? "└── " : "├── "
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            lines.append(prefix + branch + item.lastPathComponent + (isDir ? "/" : ""))
            if isDir {
                walk(item, prefix: prefix + (isLast ? "    " : "│   "), depth: depth + 1)
            }
        }
    }
    walk(url, prefix: "", depth: 1)
    return lines.joined(separator: "\n")
}

struct DiskEntry: Identifiable {
    let id: String
    let url: URL
    let name: String
    let size: Int64
    let isDirectory: Bool
}

func analyzeFolderSizes(url: URL) -> [DiskEntry] {
    let fm = FileManager.default
    guard let children = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey]) else { return [] }
    func folderSize(_ root: URL) -> Int64 {
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in en {
            if let vals = try? f.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), vals.isRegularFile == true {
                total += Int64(vals.fileSize ?? 0)
            }
        }
        return total
    }
    return children.map { item in
        let vals = try? item.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
        let isDir = vals?.isDirectory ?? false
        let size = isDir ? folderSize(item) : Int64(vals?.fileSize ?? 0)
        return DiskEntry(id: item.path, url: item, name: item.lastPathComponent, size: size, isDirectory: isDir)
    }.sorted { $0.size > $1.size }
}

// MARK: - Duplicate Finder

struct DuplicateGroup: Identifiable {
    let id: String
    let hash: String
    let size: Int64
    let urls: [URL]
}

func findDuplicateFiles(in folder: URL) -> [DuplicateGroup] {
    let fm = FileManager.default
    guard let en = fm.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { return [] }
    var bySize: [Int64: [URL]] = [:]
    for case let url as URL in en {
        guard let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              vals.isRegularFile == true, let size = vals.fileSize, size > 0 else { continue }
        bySize[Int64(size), default: []].append(url)
    }
    var groups: [DuplicateGroup] = []
    for (size, candidates) in bySize where candidates.count >= 2 {
        var byHash: [String: [URL]] = [:]
        for url in candidates {
            if let hash = fileSHA256(url) {
                byHash[hash, default: []].append(url)
            }
        }
        for (hash, urls) in byHash where urls.count >= 2 {
            groups.append(DuplicateGroup(id: hash, hash: hash, size: size, urls: urls.sorted { $0.path < $1.path }))
        }
    }
    return groups.sorted { ($0.size * Int64($0.urls.count - 1)) > ($1.size * Int64($1.urls.count - 1)) }
}

// MARK: - ZIP Archive via /usr/bin/ditto

func createZipArchive(sources: [URL], destination: URL) -> Result<Void, ToolError> {
    guard let first = sources.first else { return .failure("No files selected.") }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    let pipe = Pipe()
    proc.standardError = pipe
    if sources.count == 1 {
        proc.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", first.path, destination.path]
    } else {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("jerox-zip-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: tempDir) }
            for src in sources {
                try FileManager.default.copyItem(at: src, to: tempDir.appendingPathComponent(src.lastPathComponent))
            }
            proc.arguments = ["-c", "-k", "--sequesterRsrc", tempDir.path, destination.path]
            try proc.run()
            proc.waitUntilExit()
            if proc.terminationStatus == 0 { return .success(()) }
            return .failure(ToolError(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)))
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }
    do {
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus == 0 { return .success(()) }
        return .failure(ToolError(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)))
    } catch {
        return .failure(ToolError(error.localizedDescription))
    }
}

func extractZipArchive(source: URL, destination: URL) -> Result<Void, ToolError> {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    proc.arguments = ["-x", "-k", source.path, destination.path]
    let pipe = Pipe()
    proc.standardError = pipe
    do {
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus == 0 { return .success(()) }
        return .failure(ToolError(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)))
    } catch {
        return .failure(ToolError(error.localizedDescription))
    }
}

// MARK: - Listening Local Dev Ports

struct PortEntry: Identifiable {
    let id: String
    let command: String
    let pid: String
    let address: String
    let port: String
}

func listListeningPorts() -> [PortEntry] {
    #if JEROX_HARNESS
    return [PortEntry(id: "1", command: "example-server", pid: "101", address: "127.0.0.1", port: "3000"),
            PortEntry(id: "2", command: "example-database", pid: "102", address: "127.0.0.1", port: "5432")]
    #else
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
    proc.arguments = ["-iTCP", "-sTCP:LISTEN", "-n", "-P"]
    let pipe = Pipe()
    proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    guard (try? proc.run()) != nil else { return [] }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    let text = String(decoding: data, as: UTF8.self)
    var seen = Set<String>()
    var entries: [PortEntry] = []
    for line in text.components(separatedBy: .newlines).dropFirst() {
        let cols = line.split { $0.isWhitespace }.map(String.init)
        guard cols.count >= 9 else { continue }
        let name = cols[8]
        let port = name.split(separator: ":").last.map(String.init) ?? name
        let key = "\(cols[1]):\(port)"
        guard seen.insert(key).inserted else { continue }
        entries.append(PortEntry(id: key, command: cols[0], pid: cols[1], address: name, port: port))
    }
    return entries.sorted { (Int($0.port) ?? 0) < (Int($1.port) ?? 0) }
    #endif
}
