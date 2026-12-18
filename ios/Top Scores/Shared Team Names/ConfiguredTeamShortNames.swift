import Foundation

nonisolated enum ConfiguredTeamShortNames {
    private struct Catalog: Decodable {
        let short_names: [String: String]
    }

    private static let names: [String: String] = {
        guard let url = Bundle.main.url(forResource: "team_short_names", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: catalog.short_names.map { ($0.key.lowercased(), $0.value) })
    }()

    static func name(for fullName: String) -> String? {
        names[fullName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()]
    }
}
