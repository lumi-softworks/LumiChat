import Combine
import Foundation
import KitAgentTool
import ProviderToolManager
import Testing
@testable import PluginMessageRenderer

@Suite("ToolJobActivityHub 共享订阅与索引路由", .serialized)
@MainActor
struct ToolJobActivityHubTests {

    @Test("同一 manager 的多张卡片只注册一个底层 Job observer")
    func manyCardsShareSingleManagerObserver() {
        let manager = FakeHubToolManager()
        let conversationID = UUID()
        let turnID = UUID()
        let seed7 = makeJob(id: "job-7", toolCallID: "tc-7", conversationID: conversationID, turnID: turnID)
        manager.seedInitialJob(seed7)
        let models = (0..<30).map { index in
            ToolJobActivityModel(
                manager: manager,
                toolCallID: "tc-\(index)",
                conversationID: conversationID,
                turnID: turnID
            )
        }
        #expect(manager.jobObserverRegistrations == 1)
        #expect(manager.activeJobObserverCount == 1)

        let otherManager = FakeHubToolManager()
        let otherModel = ToolJobActivityModel(
            manager: otherManager,
            toolCallID: "other",
            conversationID: UUID(),
            turnID: nil
        )
        #expect(otherManager.jobObserverRegistrations == 1)

        #expect(models[7].job == seed7)
        manager.emit(.output(jobID: "job-7", stream: .stdout, chunk: "out", snapshot: makeJob(
            id: "job-7", toolCallID: "tc-7", conversationID: conversationID, turnID: turnID, latestOutput: "out"
        )))

        #expect(models[7].job?.latestOutput == "out")
        #expect(models.enumerated().allSatisfy { $0.offset == 7 || $0.element.job == nil })
        #expect(otherModel.job == nil)
        _ = models.count
    }

    @Test("jobID 与 key 命中的卡片与原过滤条件一致，不同回合同 toolCallID 不串扰")
    func liveEventsRespectJobIDAndScopedKey() {
        let manager = FakeHubToolManager()
        let conversationID = UUID()
        let turn1 = UUID()
        let turn2 = UUID()

        let initialA = makeJob(id: "job-A", toolCallID: "tc-A", conversationID: conversationID, turnID: turn1)
        let initialB = makeJob(id: "job-B", toolCallID: "tc-B", conversationID: conversationID, turnID: turn1)
        let initialA2 = makeJob(id: "job-A2", toolCallID: "tc-A", conversationID: conversationID, turnID: turn2)
        manager.seedInitialJob(initialA)
        manager.seedInitialJob(initialB)
        manager.seedInitialJob(initialA2)

        let mA = ToolJobActivityModel(manager: manager, toolCallID: "tc-A", conversationID: conversationID, turnID: turn1)
        let mB = ToolJobActivityModel(manager: manager, toolCallID: "tc-B", conversationID: conversationID, turnID: turn1)
        let mA2 = ToolJobActivityModel(manager: manager, toolCallID: "tc-A", conversationID: conversationID, turnID: turn2)
        #expect(mA.job == initialA)
        #expect(mB.job == initialB)
        #expect(mA2.job == initialA2)

        let completedA = makeJob(id: "job-A", toolCallID: "tc-A", conversationID: conversationID, turnID: turn1, status: .completed, latestOutput: "done-A")
        manager.emit(.completed(jobID: "job-A", result: ToolCallResult(content: "done-A"), snapshot: completedA))
        #expect(mA.job == completedA)
        #expect(mB.job == initialB)
        #expect(mA2.job == initialA2)

        // key 相同但 jobID 不同也能命中（如重建后的快照），不同 turnID 不命中。
        let restartedA = makeJob(id: "job-A-restarted", toolCallID: "tc-A", conversationID: conversationID, turnID: turn1, status: .running, latestOutput: "restarted")
        manager.emit(.started(restartedA))
        #expect(mA.job == restartedA)
        #expect(mA2.job == initialA2)
        #expect(mB.job == initialB)
    }

    @Test("初始无 jobID 时按 key 匹配并把后续 jobID 索引迁移到新 id")
    func nilInitialJobRebindsJobIDIndex() {
        let manager = FakeHubToolManager()
        let conversationID = UUID()
        let turnID = UUID()

        let model = ToolJobActivityModel(manager: manager, toolCallID: "tc-C", conversationID: conversationID, turnID: turnID)
        #expect(model.job == nil)

        let first = makeJob(id: "job-C1", toolCallID: "tc-C", conversationID: conversationID, turnID: turnID, latestOutput: "via-key")
        manager.emit(.started(first))
        #expect(model.job == first)

        // toolCall.id 故意改成不匹配 key 的值：只有 tokensByJobID 已更新为 job-C1 才能路由到本卡。
        let viaJobIDOnly = makeJob(id: "job-C1", toolCallID: "tc-C-changed", conversationID: conversationID, turnID: turnID, latestOutput: "via-jobid")
        manager.emit(.output(jobID: "job-C1", stream: .stdout, chunk: "via-jobid", snapshot: viaJobIDOnly))
        #expect(model.job?.latestOutput == "via-jobid")
    }

    @Test("restored 批量快照优先按 jobID 匹配、key 兜底，不命中卡片保持不变")
    func restoredBatchPrefersJobIDThenKey() {
        let manager = FakeHubToolManager()
        let conversationID = UUID()
        let turnID = UUID()

        let initial1 = makeJob(id: "J1", toolCallID: "tc1", conversationID: conversationID, turnID: turnID, latestOutput: "old1")
        let initial4 = makeJob(id: "J4", toolCallID: "tc4", conversationID: conversationID, turnID: turnID, latestOutput: "old4")
        manager.seedInitialJob(initial1)
        manager.seedInitialJob(initial4)

        let m1 = ToolJobActivityModel(manager: manager, toolCallID: "tc1", conversationID: conversationID, turnID: turnID)
        let m2 = ToolJobActivityModel(manager: manager, toolCallID: "tc2", conversationID: conversationID, turnID: turnID)
        let m4 = ToolJobActivityModel(manager: manager, toolCallID: "tc4", conversationID: conversationID, turnID: turnID)

        // 对 m1 同时存在 key 命中项（J-other）与 jobID 命中项（J1，但 toolCall.id 不同）：jobID 必须优先。
        let matchByKeyOnly = makeJob(id: "J-other", toolCallID: "tc1", conversationID: conversationID, turnID: turnID, latestOutput: "by-key")
        let matchByIDForM1 = makeJob(id: "J1", toolCallID: "tc-other", conversationID: conversationID, turnID: turnID, latestOutput: "by-id")
        let matchByKeyForM2 = makeJob(id: "J2", toolCallID: "tc2", conversationID: conversationID, turnID: turnID, latestOutput: "m2-key")

        manager.emit(.restored([matchByKeyOnly, matchByKeyForM2, matchByIDForM1]))

        #expect(m1.job == matchByIDForM1)
        #expect(m2.job == matchByKeyForM2)
        #expect(m4.job == initial4)
    }

    @Test("相同快照重复提交不重复发布，内容变化才发布")
    func equalSnapshotDoesNotRepublish() {
        let manager = FakeHubToolManager()
        let conversationID = UUID()
        let turnID = UUID()
        let seed = makeJob(id: "job-E", toolCallID: "tc-E", conversationID: conversationID, turnID: turnID, latestOutput: "v1")
        manager.seedInitialJob(seed)

        let model = ToolJobActivityModel(manager: manager, toolCallID: "tc-E", conversationID: conversationID, turnID: turnID)
        var publishCount = 0
        let cancellable = model.$job.dropFirst().sink { _ in publishCount += 1 }
        defer { cancellable.cancel() }

        let sameValue = makeJob(id: "job-E", toolCallID: "tc-E", conversationID: conversationID, turnID: turnID, latestOutput: "v1")
        manager.emit(.started(sameValue))
        manager.emit(.started(sameValue))
        #expect(publishCount == 0)

        let changed = makeJob(id: "job-E", toolCallID: "tc-E", conversationID: conversationID, turnID: turnID, latestOutput: "v2")
        manager.emit(.started(changed))
        #expect(publishCount == 1)
        #expect(model.job == changed)
    }

    @Test("Hub 弱引用卡片，死订阅回收不误杀存活卡片，全清后取消句柄并可重订阅")
    func weakLifecycleAndHandleTeardown() {
        let manager = FakeHubToolManager()
        let conversationID = UUID()
        let turnID = UUID()

        let boxes = spawnEphemeralModels(manager: manager, conversationID: conversationID, turnID: turnID)
        #expect(boxes.allSatisfy { $0.model != nil } == false, "helper 返回后卡片强引用已释放，Hub 不得强持有卡片")

        var surviving: ToolJobActivityModel? = ToolJobActivityModel(
            manager: manager,
            toolCallID: "surviving",
            conversationID: conversationID,
            turnID: turnID
        )
        manager.emit(.restored([]))
        #expect(manager.activeJobObserverCount == 1, "仍有存活卡片时不得取消共享句柄")

        let aliveUpdate = makeJob(id: "job-alive", toolCallID: "surviving", conversationID: conversationID, turnID: turnID, latestOutput: "alive")
        manager.emit(.started(aliveUpdate))
        #expect(surviving?.job?.latestOutput == "alive")

        surviving = nil
        manager.emit(.restored([]))
        #expect(manager.activeJobObserverCount == 0, "全部卡片销毁后应取消底层 observer 句柄")
        #expect(manager.jobHandleCancellations == 1)

        // 重新有卡片订阅时重新建立句柄。
        let fresh = ToolJobActivityModel(manager: manager, toolCallID: "fresh", conversationID: conversationID, turnID: turnID)
        #expect(manager.activeJobObserverCount == 1)
        let freshSnapshot = makeJob(id: "job-fresh", toolCallID: "fresh", conversationID: conversationID, turnID: turnID, latestOutput: "fresh")
        manager.emit(.started(freshSnapshot))
        #expect(fresh.job == freshSnapshot)
    }

    private func makeJob(
        id: String,
        toolCallID: String,
        conversationID: UUID,
        turnID: UUID?,
        status: ToolJobStatus = .running,
        latestOutput: String = ""
    ) -> ToolJob {
        ToolJob(
            id: id,
            conversationID: conversationID,
            turnID: turnID,
            toolCall: ToolCall(id: toolCallID, name: "run_command", arguments: "{}"),
            status: status,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_100),
            latestOutput: latestOutput,
            outputByteCount: latestOutput.utf8.count
        )
    }

    @MainActor
    private func spawnEphemeralModels(
        manager: FakeHubToolManager,
        conversationID: UUID,
        turnID: UUID
    ) -> [WeakModelBox] {
        (0..<5).map { index in
            let model = ToolJobActivityModel(
                manager: manager,
                toolCallID: "ephemeral-\(index)",
                conversationID: conversationID,
                turnID: turnID
            )
            return WeakModelBox(model)
        }
    }
}

@MainActor
private final class WeakModelBox {
    weak var model: ToolJobActivityModel?
    init(_ model: ToolJobActivityModel) { self.model = model }
}

@MainActor
private final class FakeJobObserverHandle: ToolJobObserverHandle {
    private let onCancel: () -> Void
    init(onCancel: @escaping () -> Void) { self.onCancel = onCancel }
    func cancel() { onCancel() }
}

@MainActor
private final class FakeHubToolManager: ToolManagerProviding {
    private(set) var jobObserverRegistrations = 0
    private(set) var jobHandleCancellations = 0
    private var jobCallbacks: [UUID: (ToolJobEvent) -> Void] = [:]
    private var initialJobs: [String: ToolJob] = [:]

    var activeJobObserverCount: Int { jobCallbacks.count }

    private static func key(_ toolCallID: String, _ conversationID: UUID, _ turnID: UUID?) -> String {
        "\(conversationID.uuidString)|\(turnID?.uuidString ?? "nil")|\(toolCallID)"
    }

    func seedInitialJob(_ job: ToolJob) {
        initialJobs[Self.key(job.toolCall.id, job.conversationID, job.turnID)] = job
    }

    func emit(_ event: ToolJobEvent) {
        for callback in jobCallbacks.values {
            callback(event)
        }
    }

    func job(forToolCallID toolCallID: String, conversationID: UUID, turnID: UUID?) -> ToolJob? {
        initialJobs[Self.key(toolCallID, conversationID, turnID)]
    }

    func addToolJobObserver(
        _ callback: @escaping (ToolJobEvent) -> Void
    ) -> any ToolJobObserverHandle {
        jobObserverRegistrations += 1
        let id = UUID()
        jobCallbacks[id] = callback
        var cancelled = false
        return FakeJobObserverHandle { [weak self] in
            guard !cancelled else { return }
            cancelled = true
            self?.jobHandleCancellations += 1
            self?.jobCallbacks.removeValue(forKey: id)
        }
    }

    func addToolManagerObserver(
        _ callback: @escaping (ToolManagerEvent) -> Void
    ) -> any ToolManagerObserverHandle {
        FakeManagerObserverHandle()
    }

    func allTools() -> [any SuperAgentTool] { [] }
    func add(_ tool: any SuperAgentTool, pluginID: String) {}
    func remove(id: String) {}
    func toolsGroupedByPlugin() -> [(pluginID: String, tools: [any SuperAgentTool])] { [] }
    func tool(named name: String) -> (any SuperAgentTool)? { nil }
    func displayDescription(for toolCall: ToolCall) -> String? { nil }
    func riskLevel(for toolCall: ToolCall) -> CommandRiskLevel? { nil }

    func execute(
        _ toolCall: ToolCall,
        conversationID: UUID,
        turnID: UUID?
    ) async -> ToolCallResult {
        ToolCallResult(content: "")
    }

    func executeAuthorized(
        _ toolCall: ToolCall,
        conversationID: UUID,
        turnID: UUID?
    ) async -> ToolCallResult {
        ToolCallResult(content: "")
    }

    func rejectAuthorized(
        _ toolCall: ToolCall,
        conversationID: UUID,
        turnID: UUID?
    ) async -> ToolCallResult {
        ToolCallResult(content: "")
    }

    func toolCalls(for turnID: UUID) async -> [ToolCallRecord] { [] }
    func toolCallResult(for toolCallID: String) async -> ToolCallResult? { nil }
    func deleteToolCalls(for conversationID: UUID) async {}
}

@MainActor
private final class FakeManagerObserverHandle: ToolManagerObserverHandle {
    func cancel() {}
}
