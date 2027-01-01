import Foundation
import KitLLM
import ProviderLifecycleHooks
import ProviderSkill
import Testing
@testable import PluginSkill

@MainActor
private final class SpySkillProvider: SkillProviding {
    var allSkillsCallCount = 0
    private let skills: [SkillMetadata]

    init(skills: [SkillMetadata]) {
        self.skills = skills
    }

    var contributors: [any SkillContributing] { [] }
    func addProvider(_ provider: any SkillContributing) {}
    func removeProvider(providerID: String) {}
    func isProviderRegistered(providerID: String) -> Bool { false }
    func allSkills() -> [SkillMetadata] {
        allSkillsCallCount += 1
        return skills
    }
    func skillsGroupedByContributor() -> [(providerID: String, skills: [SkillMetadata])] { [] }
    func addObserver(_ callback: @escaping (SkillProvidingEvent) -> Void) -> any SkillProvidingObserverHandle {
        NoopSkillObserverHandle()
    }
}

private final class NoopSkillObserverHandle: SkillProvidingObserverHandle {
    func cancel() {}
}

@MainActor
@Suite("SkillInjectionHook 执行模式收口")
struct SkillInjectionHookTests {
    private func makeHook(spy: SpySkillProvider) -> SkillInjectionHook {
        SkillInjectionHook(conversations: nil, skillProvider: spy)
    }

    @Test("外部 Agent 托管模式跳过 Skill 注入且不读取技能列表")
    func externalAgentSkipsSkillInjection() async {
        let spy = SpySkillProvider(skills: [
            SkillMetadata(name: "demo-skill", title: "Demo", description: "demo desc", content: "body")
        ])
        let hook = makeHook(spy: spy)
        let ctx = WillSendToLLMContext(
            messages: [LLMMessage(role: .user, content: "hi")],
            conversationID: UUID(),
            executionMode: .externalAgent
        )

        let result = await hook.apply(to: ctx)

        #expect(result.messages == ctx.messages)
        #expect(spy.allSkillsCallCount == 0)
    }

    @Test("原生模式仍正常注入 Skill 列表")
    func nativeModeStillInjectsSkills() async {
        let spy = SpySkillProvider(skills: [
            SkillMetadata(name: "demo-skill", title: "Demo", description: "demo desc", content: "body")
        ])
        let hook = makeHook(spy: spy)
        let ctx = WillSendToLLMContext(
            messages: [LLMMessage(role: .user, content: "hi")],
            conversationID: UUID(),
            executionMode: .native
        )

        let result = await hook.apply(to: ctx)

        #expect(spy.allSkillsCallCount == 1)
        #expect(result.messages.count == ctx.messages.count + 1)
        #expect(result.messages.first?.role == .system)
    }
}
