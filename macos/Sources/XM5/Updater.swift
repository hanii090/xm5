import AppKit
import Observation

@MainActor
@Observable
final class Updater {
    private(set) var availableVersion: String?
    private let repository: String?

    init(bundle: Bundle = .main) {
        let configured = bundle.object(forInfoDictionaryKey: "XM5ReleaseRepository") as? String ?? ""
        repository = configured.range(of: #"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$"#, options: .regularExpression) == nil
            ? nil : configured
    }

    func start() {
        guard let repository,
            let url = URL(string: "https://github.com/\(repository)/releases/latest"),
            let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        else { return }
        Task { [weak self] in
            while let self {
                var request = URLRequest(url: url, timeoutInterval: 15)
                request.httpMethod = "HEAD"
                let response = try? await URLSession.shared.data(for: request).1
                let path = response?.url?.path ?? ""
                let expected = "/\(repository)/releases/tag/v"
                let version = String(path.dropFirst(expected.count))
                let valid = response?.url?.host == "github.com" && path.hasPrefix(expected)
                    && version.range(of: #"^[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil
                if valid, version.compare(current, options: .numeric) == .orderedDescending {
                    availableVersion = version
                }
                do {
                    try await Task.sleep(for: .seconds(valid ? 86_400 : 3_600))
                } catch {
                    return
                }
            }
        }
    }

    func openRelease() {
        guard let repository, let availableVersion,
            let url = URL(string: "https://github.com/\(repository)/releases/tag/v\(availableVersion)")
        else { return }
        NSWorkspace.shared.open(url)
    }
}
