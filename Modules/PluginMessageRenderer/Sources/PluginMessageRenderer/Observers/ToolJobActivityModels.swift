import Foundation
import LumiUI
import ProviderToolManager
import SwiftUI

/// Observes the latest snapshot for one tool job.
///
/// 订阅由共享的 `ToolJobActivityHub` 按 manager 统一注册：无论消息列表里有多少张
/// 工具卡片，同一个 `ToolManagerProviding` 上只有一个 `addToolJobObserver` 回调。
/// 每个事件只按 `jobID` / `(toolCallID, conversationID, turnID)` 索引分发给候选卡片，
/// 不再让每个事件唤醒全部卡片各跑一遍过滤。
@MainActor
final class ToolJobActivityModel: ObservableObject {
    @Published private(set) var job: ToolJob?

    private let toolCallID: String
    private let conversationID: UUID
    private let turnID: UUID?
    private var jobID: String?
    private let hub: ToolJobActivityHub?
    private var token: UUID?

    init(
        manager: (any ToolManagerProviding)?,
        toolCallID: String,
        conversationID: UUID,
        turnID: UUID?
    ) {
        self.toolCallID = toolCallID
        self.conversationID = conversationID
        self.turnID = turnID
        let initialJob = manager?.job(
            forToolCallID: toolCallID,
            conversationID: conversationID,
            turnID: turnID
        )
        self.job = initialJob
        self.jobID = initialJob?.id
        let hub = ToolJobActivityHubRegistry.hub(for: manager)
        self.hub = hub
        self.token = hub?.register(
            model: self,
            key: ToolJobActivityHub.Key(
                toolCallID: toolCallID,
                conversationID: conversationID,
                turnID: turnID
            ),
            jobID: initialJob?.id
        )
    }

    /// 非批量恢复事件：保留原有过滤条件，由 Hub 预筛候选后调用。
    fileprivate func consumeLive(_ event: ToolJobEvent) {
        let snapshot: ToolJob
        switch event {
        case .created(let value), .started(let value), .waitingForUser(let value):
            snapshot = value
        case .output(let id, _, _, let value), .progress(let id, _, let value),
             .completed(let id, _, let value), .failed(let id, _, let value),
             .cancelled(let id, _, let value), .timedOut(let id, _, let value):
            guard id == jobID else { return }
            snapshot = value
        case .restored:
            return
        }
        commit(snapshot)
    }

    /// 批量恢复事件：Hub 已按原优先级挑出本卡候选快照（按 jobID 优先，key 兜底）。
    fileprivate func consumeRestored(candidate: ToolJob?) {
        guard let candidate else { return }
        commit(candidate)
    }

    private func commit(_ snapshot: ToolJob) {
        guard snapshot.id == jobID || (
            snapshot.toolCall.id == toolCallID
                && snapshot.conversationID == conversationID
                && snapshot.turnID == turnID
        ) else { return }
        if snapshot.id != jobID {
            let oldJobID = jobID
            jobID = snapshot.id
            if let token {
                hub?.updateJobID(for: token, from: oldJobID, to: snapshot.id)
            }
        }
        if job != snapshot {
            job = snapshot
        }
    }
}

/// 每个 `ToolManagerProviding` 共享一个 Job 事件订阅中心。
///
/// 只弱引用卡片 `model`，不强持有：卡片销毁后订阅槽在下次路由或全量清理时回收，
/// 全部卡片销毁后取消底层 `addToolJobObserver` 句柄。
@MainActor
private final class ToolJobActivityHub {
    struct Key: Hashable {
        let toolCallID: String
        let conversationID: UUID
        let turnID: UUID?
    }

    private final class Subscription {
        weak var model: ToolJobActivityModel?
        let key: Key
        var jobID: String?

        init(model: ToolJobActivityModel, key: Key, jobID: String?) {
            self.model = model
            self.key = key
            self.jobID = jobID
        }
    }

    fileprivate weak var manager: (any ToolManagerProviding)?
    private var handle: (any ToolJobObserverHandle)?
    private var subscriptions: [UUID: Subscription] = [:]
    private var tokensByKey: [Key: Set<UUID>] = [:]
    private var tokensByJobID: [String: Set<UUID>] = [:]
    private var eventsSinceCleanup = 0

    init(manager: (any ToolManagerProviding)?) {
        self.manager = manager
    }

    func register(model: ToolJobActivityModel, key: Key, jobID: String?) -> UUID {
        let token = UUID()
        subscriptions[token] = Subscription(model: model, key: key, jobID: jobID)
        tokensByKey[key, default: []].insert(token)
        if let jobID {
            tokensByJobID[jobID, default: []].insert(token)
        }
        ensureHandle()
        return token
    }

    func updateJobID(for token: UUID, from oldJobID: String?, to newJobID: String?) {
        guard let subscription = subscriptions[token], subscription.jobID == oldJobID else { return }
        subscription.jobID = newJobID
        if let oldJobID {
            var tokens = tokensByJobID[oldJobID] ?? []
            tokens.remove(token)
            tokensByJobID[oldJobID] = tokens.isEmpty ? nil : tokens
        }
        if let newJobID {
            tokensByJobID[newJobID, default: []].insert(token)
        }
    }

    func cancel() {
        handle?.cancel()
        handle = nil
        subscriptions.removeAll()
        tokensByKey.removeAll()
        tokensByJobID.removeAll()
    }

    private func ensureHandle() {
        guard handle == nil, let manager else { return }
        handle = manager.addToolJobObserver { [weak self] event in
            self?.consume(event)
        }
    }

    private func consume(_ event: ToolJobEvent) {
        guard handle != nil else { return }
        eventsSinceCleanup &+= 1
        if eventsSinceCleanup >= 128 {
            eventsSinceCleanup = 0
            removeDeadSubscriptions()
        }

        switch event {
        case .restored(let values):
            // 恢复事件本身不常见；顺手做一次全量死订阅回收。
            removeDeadSubscriptions()
            guard !values.isEmpty else { return }
            var byID: [String: [ToolJob]] = [:]
            var byKey: [Key: [ToolJob]] = [:]
            for value in values {
                byID[value.id, default: []].append(value)
                byKey[Key(
                    toolCallID: value.toolCall.id,
                    conversationID: value.conversationID,
                    turnID: value.turnID
                ), default: []].append(value)
            }
            for subscription in subscriptions.values {
                guard let model = subscription.model else { continue }
                let candidate = subscription.jobID.flatMap { byID[$0]?.first }
                    ?? byKey[subscription.key]?.first
                model.consumeRestored(candidate: candidate)
            }

        case .created(let snapshot), .started(let snapshot), .waitingForUser(let snapshot):
            // 原最终 guard：snapshot.id == jobID 或 key 匹配，两者并集即全部可能命中的卡片。
            var candidates = Set(liveTokens(inJobID: snapshot.id))
            for token in liveTokens(inKey: Key(
                toolCallID: snapshot.toolCall.id,
                conversationID: snapshot.conversationID,
                turnID: snapshot.turnID
            )) {
                candidates.insert(token)
            }
            for token in candidates {
                subscriptions[token]?.model?.consumeLive(event)
            }

        case .output(let id, _, _, _), .progress(let id, _, _),
             .completed(let id, _, _), .failed(let id, _, _),
             .cancelled(let id, _, _), .timedOut(let id, _, _):
            // 原逻辑第一道 guard 就是 `id == jobID`，只需查该 jobID 桶（通常 0~1 张卡）。
            for token in liveTokens(inJobID: id) {
                subscriptions[token]?.model?.consumeLive(event)
            }
        }
    }

    /// 返回桶内仍存活的 token，顺手回收桶内死订阅。
    private func liveTokens(inJobID jobID: String) -> [UUID] {
        guard let bucket = tokensByJobID[jobID] else { return [] }
        var alive: [UUID] = []
        alive.reserveCapacity(bucket.count)
        for token in bucket {
            if subscriptions[token]?.model != nil {
                alive.append(token)
            } else {
                removeSubscription(token)
            }
        }
        return alive
    }

    private func liveTokens(inKey key: Key) -> [UUID] {
        guard let bucket = tokensByKey[key] else { return [] }
        var alive: [UUID] = []
        alive.reserveCapacity(bucket.count)
        for token in bucket {
            if subscriptions[token]?.model != nil {
                alive.append(token)
            } else {
                removeSubscription(token)
            }
        }
        return alive
    }

    private func removeDeadSubscriptions() {
        let deadTokens = subscriptions.compactMap { key, subscription in
            subscription.model == nil ? key : nil
        }
        for token in deadTokens {
            removeSubscription(token)
        }
        if subscriptions.isEmpty {
            handle?.cancel()
            handle = nil
        }
    }

    private func removeSubscription(_ token: UUID) {
        guard let subscription = subscriptions.removeValue(forKey: token) else { return }
        var keyTokens = tokensByKey[subscription.key] ?? []
        keyTokens.remove(token)
        tokensByKey[subscription.key] = keyTokens.isEmpty ? nil : keyTokens

        if let jobID = subscription.jobID {
            var jobTokens = tokensByJobID[jobID] ?? []
            jobTokens.remove(token)
            tokensByJobID[jobID] = jobTokens.isEmpty ? nil : jobTokens
        }
    }
}

@MainActor
private enum ToolJobActivityHubRegistry {
    private static var hubs: [ObjectIdentifier: ToolJobActivityHub] = [:]

    static func hub(for manager: (any ToolManagerProviding)?) -> ToolJobActivityHub? {
        guard let manager else { return nil }
        let key = ObjectIdentifier(manager)
        if let existing = hubs[key], existing.manager === manager {
            return existing
        }
        hubs[key]?.cancel()
        let hub = ToolJobActivityHub(manager: manager)
        hubs[key] = hub
        return hub
    }
}
