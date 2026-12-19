import Foundation

struct MediaRemoteAdapterResources: Sendable {
    static let perlExecutableURL = URL(fileURLWithPath: "/usr/bin/perl")

    let scriptURL: URL
    let frameworkURL: URL

    static func locate(in bundle: Bundle = .main) -> Result<MediaRemoteAdapterResources, MediaRemoteAdapterError> {
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: perlExecutableURL.path) else {
            return .failure(.perlUnavailable)
        }
        guard let scriptURL = bundle.url(forResource: "mediaremote-adapter", withExtension: "pl"),
              fm.fileExists(atPath: scriptURL.path) else {
            return .failure(.scriptMissing)
        }
        guard let frameworksURL = bundle.privateFrameworksURL else {
            return .failure(.frameworkMissing)
        }
        let frameworkURL = frameworksURL.appendingPathComponent("MediaRemoteAdapter.framework", isDirectory: true)
        guard fm.fileExists(atPath: frameworkURL.path) else {
            return .failure(.frameworkMissing)
        }
        return .success(MediaRemoteAdapterResources(scriptURL: scriptURL, frameworkURL: frameworkURL))
    }
}

enum MediaRemoteAdapterError: LocalizedError, Sendable {
    case perlUnavailable
    case scriptMissing
    case frameworkMissing

    var errorDescription: String? {
        switch self {
        case .perlUnavailable:
            return "/usr/bin/perl is unavailable on this Mac."
        case .scriptMissing:
            return "mediaremote-adapter.pl is missing from Jerox.app Resources."
        case .frameworkMissing:
            return "MediaRemoteAdapter.framework is missing from Jerox.app Frameworks."
        }
    }
}
