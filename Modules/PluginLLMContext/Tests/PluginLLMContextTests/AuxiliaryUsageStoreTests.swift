import Foundation
import ProviderLLMContext
import Testing
@testable import PluginLLMContext

struct AuxiliaryUsageStoreTests {
    @Test("微压缩账本字段可持久化并读回")
    func microcompactionFieldsRoundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try AuxiliaryUsageStore(directory: directory)
        let conversationID = UUID()
        let sourceID = UUID()
        let entry = Microcompaction.ledgerEntry(
            conversationID: conversationID,
            providerID: "openai",
            modelName: "gpt-5",
            sourceLastMessageID: sourceID,
            clearedTokenCount: 512,
            avoidedCompaction: true
        )

        try await store.save(entry)
        let loaded = try await store.entries(for: conversationID)

        #expect(loaded.count == 1)
        #expect(loaded.first?.purpose == .microcompaction)
        #expect(loaded.first?.clearedTokenCount == 512)
        #expect(loaded.first?.avoidedCompaction == true)
        #expect(loaded.first?.sourceLastMessageID == sourceID)
    }
}
