import XCTest
@testable import TravellingPrototypeCore

/// #23 — pick the model tier by device capability and locate the model on disk.
final class ProductModelDeploymentTests: XCTestCase {
    func testModelTierSelectionByMemory() {
        XCTAssertEqual(ModelTier.select(memoryGB: 8), .qwen4B)
        XCTAssertEqual(ModelTier.select(memoryGB: 6), .qwen2B)
        XCTAssertEqual(ModelTier.select(memoryGB: 4), .qwen0_8B)
        XCTAssertEqual(ModelTier.select(memoryGB: 3), .qwen0_8B, "below floor falls back to smallest")
    }

    func testModelLocatorResolvesConfigPathAndDetectsPresence() throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("models-\(UUID().uuidString)")
        let modelDir = base.appendingPathComponent("Qwen3-5-4B")
        try FileManager.default.createDirectory(at: modelDir, withIntermediateDirectories: true)
        try "{}".write(to: modelDir.appendingPathComponent("config.json"), atomically: true, encoding: .utf8)
        try Data().write(to: modelDir.appendingPathComponent("llm.mnn"))
        defer { try? FileManager.default.removeItem(at: base) }

        let locator = ModelLocator(baseDirectory: base)

        XCTAssertEqual(locator.configPath(for: .qwen4B).lastPathComponent, "config.json")
        XCTAssertTrue(locator.isPresent(.qwen4B))
        XCTAssertFalse(locator.isPresent(.qwen2B), "absent tier reported missing")
    }

    func testBundledConfigPathSupportsNestedModelFolder() throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("bundle-nested-\(UUID().uuidString)")
        let modelDir = base.appendingPathComponent("Qwen3-5-4B")
        try FileManager.default.createDirectory(at: modelDir, withIntermediateDirectories: true)
        try "{}".write(to: modelDir.appendingPathComponent("config.json"), atomically: true, encoding: .utf8)
        try Data().write(to: modelDir.appendingPathComponent("llm.mnn"))
        defer { try? FileManager.default.removeItem(at: base) }

        let path = ModelLocator.bundledConfigPath(for: .qwen4B, resourceRoot: base)

        XCTAssertEqual(path?.path, modelDir.appendingPathComponent("config.json").path)
    }

    func testBundledConfigPathSupportsFlattenedSyncedResources() throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("bundle-flat-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try "{}".write(to: base.appendingPathComponent("config.json"), atomically: true, encoding: .utf8)
        try Data().write(to: base.appendingPathComponent("llm.mnn"))
        defer { try? FileManager.default.removeItem(at: base) }

        let path = ModelLocator.bundledConfigPath(for: .qwen4B, resourceRoot: base)

        XCTAssertEqual(path?.path, base.appendingPathComponent("config.json").path)
    }

    func testBundledConfigPathRejectsAmbiguousFlatCopyWhenMultipleTierFoldersExist() throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("bundle-ambiguous-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: base.appendingPathComponent("Qwen3-5-2B"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: base.appendingPathComponent("Qwen3-5-4B"), withIntermediateDirectories: true)
        try "{}".write(to: base.appendingPathComponent("config.json"), atomically: true, encoding: .utf8)
        try Data().write(to: base.appendingPathComponent("llm.mnn"))
        defer { try? FileManager.default.removeItem(at: base) }

        let path = ModelLocator.bundledConfigPath(for: .qwen2B, resourceRoot: base)

        XCTAssertNil(path, "ambiguous flat bundle should not silently resolve to a tier")
    }
}
