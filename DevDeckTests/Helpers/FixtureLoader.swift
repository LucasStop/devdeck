import Foundation

enum FixtureLoaderError: Error {
    case missingFixture(String)
}

enum FixtureLoader {
    private final class BundleToken {}

    static func load(_ name: String) throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: name, withExtension: "json")
            ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
        guard let url else {
            throw FixtureLoaderError.missingFixture(name)
        }
        return try Data(contentsOf: url)
    }
}
