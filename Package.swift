// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LumiChat",
    defaultLocalization: "en",
    platforms: [.macOS("14.0"), .iOS(.v17)],
    products: [
        .library(name: "PluginConversationInput", targets: ["PluginConversationInput"]),
        .library(name: "PluginConversationState", targets: ["PluginConversationState"]),
        .library(name: "PluginMessageListStandard", targets: ["PluginMessageListStandard"]),
        .library(name: "PluginMessageRenderer", targets: ["PluginMessageRenderer"]),
        .library(name: "PluginMessageSender", targets: ["PluginMessageSender"]),
        .library(name: "PluginModelSelector", targets: ["PluginModelSelector"]),
        .library(name: "PluginLLMProviderSettings", targets: ["PluginLLMProviderSettings"]),
        .library(name: "PluginLLMProviderOpenAI", targets: ["PluginLLMProviderOpenAI"]),
        .library(name: "PluginConversationTitle", targets: ["PluginConversationTitle"]),
        .library(name: "PluginConversationStats", targets: ["PluginConversationStats"]),
        .library(name: "PluginConversationTokenUsage", targets: ["PluginConversationTokenUsage"]),
        .library(name: "PluginConversationSpeed", targets: ["PluginConversationSpeed"]),
        .library(name: "PluginConversationElapsedTime", targets: ["PluginConversationElapsedTime"]),
        .library(name: "PluginConversationCacheHitRate", targets: ["PluginConversationCacheHitRate"]),
        .library(name: "PluginConversationMode", targets: ["PluginConversationMode"]),
        .library(name: "PluginConversationVerbosity", targets: ["PluginConversationVerbosity"]),
        .library(name: "PluginConversationBehavior", targets: ["PluginConversationBehavior"]),
        .library(name: "PluginChatFileAttachment", targets: ["PluginChatFileAttachment"]),
        .library(name: "PluginChatScreenshot", targets: ["PluginChatScreenshot"]),
        .library(name: "PluginConversationExport", targets: ["PluginConversationExport"]),
        .library(name: "PluginConversationFork", targets: ["PluginConversationFork"]),
        .library(name: "PluginToolActivity", targets: ["PluginToolActivity"]),
        .library(name: "PluginLLMContext", targets: ["PluginLLMContext"]),
        .library(name: "PluginSkill", targets: ["PluginSkill"]),
    ],
    dependencies: [
        .package(url: "https://github.com/lumi-softworks/LumiProviders.git", from: "1.31.0"),
        .package(url: "https://github.com/lumi-softworks/LumiKernel.git", from: "1.1.2"),
        .package(url: "https://github.com/lumi-softworks/LumiUI.git", from: "1.18.1"),
        .package(url: "https://github.com/lumi-softworks/LumiLocalization.git", from: "1.0.3"),
        .package(url: "https://github.com/lumi-softworks/LumiLogging.git", from: "1.0.3"),
        .package(url: "https://github.com/lumi-softworks/LumiSettings.git", from: "1.1.1"),
        .package(url: "https://github.com/lumi-softworks/LumiKitLLM.git", from: "1.5.0"),
        .package(url: "https://github.com/lumi-softworks/LumiKitUserModels.git", from: "1.0.0"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderToolManager.git", from: "1.0.5"),
        .package(url: "https://github.com/lumi-softworks/LumiKitMarkdown.git", from: "1.0.1"),
        .package(url: "https://github.com/lumi-softworks/LumiKitMessageList.git", from: "1.1.0"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderAgentLoop.git", from: "1.0.2"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderConversationInputBlock.git", from: "1.0.0"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderConversationState.git", from: "1.0.0"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderLifecycleHooks.git", from: "1.1.0"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderLLMManager.git", from: "1.0.0"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderMessage.git", from: "1.1.1"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderMessageRendering.git", from: "1.0.0"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderMessageSender.git", from: "1.0.1"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderMessageStreaming.git", from: "1.1.0"),
        .package(url: "https://github.com/lumi-softworks/LumiKitAgentTool.git", from: "1.0.5"),
        .package(url: "https://github.com/lumi-softworks/LumiProviderLLMContext.git", from: "1.1.0"),
    ],
    targets: [
        .target(
            name: "PluginConversationInput",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversationInputBlock", package: "LumiProviderConversationInputBlock"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderConversationState", package: "LumiProviderConversationState"),
                .product(name: "ProviderConversationInput", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderMessageSender", package: "LumiProviderMessageSender"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                "PluginMessageSender",
            ],
            path: "Modules/PluginConversationInput/Sources/PluginConversationInput",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationState",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderConversationState", package: "LumiProviderConversationState"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
                .product(name: "ProviderMessageSender", package: "LumiProviderMessageSender"),
            ],
            path: "Modules/PluginConversationState/Sources/PluginConversationState"
        ),
        .target(
            name: "PluginMessageListStandard",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "KitMarkdown", package: "LumiKitMarkdown"),
                .product(name: "KitMessageList", package: "LumiKitMessageList"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderConversationState", package: "LumiProviderConversationState"),
                .product(name: "ProviderDeveloperMode", package: "LumiProviders"),
                .product(name: "ProviderLifecycleHooks", package: "LumiProviderLifecycleHooks"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderMessageRendering", package: "LumiProviderMessageRendering"),
                .product(name: "ProviderMessageStreaming", package: "LumiProviderMessageStreaming"),
                .product(name: "ProviderPromptSuggestion", package: "LumiProviders"),
                .product(name: "ProviderProject", package: "LumiProviders"),
                .product(name: "ProviderToolbar", package: "LumiProviders"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
            ],
            path: "Modules/PluginMessageListStandard/Sources/PluginMessageListStandard",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginMessageRenderer",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderDeveloperMode", package: "LumiProviders"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderMessageRendering", package: "LumiProviderMessageRendering"),
                .product(name: "ProviderMessageSender", package: "LumiProviderMessageSender"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "KitMarkdown", package: "LumiKitMarkdown"),
            ],
            path: "Modules/PluginMessageRenderer/Sources/PluginMessageRenderer",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginMessageSender",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "ProviderMessageSender", package: "LumiProviderMessageSender"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
            ],
            path: "Modules/PluginMessageSender/Sources/PluginMessageSender"
        ),
        .target(
            name: "PluginModelSelector",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderStorage", package: "LumiProviders"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "KitUserModels", package: "LumiKitUserModels"),
                .product(name: "ProviderToast", package: "LumiProviders"),
            ],
            path: "Modules/PluginModelSelector/Sources/PluginModelSelector",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginLLMProviderSettings",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "ProviderSettingView", package: "LumiSettings"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "ProviderStorage", package: "LumiProviders"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "KitUserModels", package: "LumiKitUserModels"),
            ],
            path: "Modules/PluginLLMProviderSettings/Sources/PluginLLMProviderSettings",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginLLMProviderOpenAI",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
            ],
            path: "Modules/PluginLLMProviderOpenAI/Sources/PluginLLMProviderOpenAI"
        ),
        .target(
            name: "PluginConversationTitle",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "KitAgentTool", package: "LumiKitAgentTool"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "ProviderLLMContext", package: "LumiProviderLLMContext"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
            ],
            path: "Modules/PluginConversationTitle/Sources/PluginConversationTitle"
        ),
        .target(
            name: "PluginConversationStats",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
            ],
            path: "Modules/PluginConversationStats/Sources/PluginConversationStats",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationTokenUsage",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
            ],
            path: "Modules/PluginConversationTokenUsage/Sources/PluginConversationTokenUsage",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationSpeed",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
            ],
            path: "Modules/PluginConversationSpeed/Sources/PluginConversationSpeed",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationElapsedTime",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
            ],
            path: "Modules/PluginConversationElapsedTime/Sources/PluginConversationElapsedTime",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationCacheHitRate",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
            ],
            path: "Modules/PluginConversationCacheHitRate/Sources/PluginConversationCacheHitRate",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationMode",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
            ],
            path: "Modules/PluginConversationMode/Sources/PluginConversationMode",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationVerbosity",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderToast", package: "LumiProviders"),
            ],
            path: "Modules/PluginConversationVerbosity/Sources/PluginConversationVerbosity",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationBehavior",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderLifecycleHooks", package: "LumiProviderLifecycleHooks"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "ProviderToast", package: "LumiProviders"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
            ],
            path: "Modules/PluginConversationBehavior/Sources/PluginConversationBehavior",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginChatFileAttachment",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderConversationInput", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderMessageSender", package: "LumiProviderMessageSender"),
            ],
            path: "Modules/PluginChatFileAttachment/Sources/PluginChatFileAttachment",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginChatScreenshot",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderCommand", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderMessageSender", package: "LumiProviderMessageSender"),
            ],
            path: "Modules/PluginChatScreenshot/Sources/PluginChatScreenshot",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationExport",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderToast", package: "LumiProviders"),
            ],
            path: "Modules/PluginConversationExport/Sources/PluginConversationExport",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginConversationFork",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderMessageSender", package: "LumiProviderMessageSender"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderLifecycleHooks", package: "LumiProviderLifecycleHooks"),
            ],
            path: "Modules/PluginConversationFork/Sources/PluginConversationFork",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginToolActivity",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
            ],
            path: "Modules/PluginToolActivity/Sources/PluginToolActivity",
            resources: [.process("../../Resources/Localizable.xcstrings")]
        ),
        .target(
            name: "PluginLLMContext",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "KitAgentTool", package: "LumiKitAgentTool"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderLifecycleHooks", package: "LumiProviderLifecycleHooks"),
                .product(name: "ProviderLLMContext", package: "LumiProviderLLMContext"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderStorage", package: "LumiProviders"),
                .product(name: "LumiUI", package: "LumiUI"),
            ],
            path: "Modules/PluginLLMContext/Sources/PluginLLMContext",
            resources: [.process("Resources")]
        ),
        .target(
            name: "PluginSkill",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "KitAgentTool", package: "LumiKitAgentTool"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderLifecycleHooks", package: "LumiProviderLifecycleHooks"),
                .product(name: "ProviderProject", package: "LumiProviders"),
                .product(name: "ProviderSettingView", package: "LumiSettings"),
                .product(name: "ProviderSkill", package: "LumiProviders"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
            ],
            path: "Modules/PluginSkill/Sources/PluginSkill",
            resources: [
                .process("../../Resources/Localizable.xcstrings"),
                .copy("../../Resources/BuiltinSkills"),
            ]
        ),
        .testTarget(
            name: "PluginConversationBehaviorTests",
            dependencies: [
                "PluginConversationBehavior",
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
            ],
            path: "Modules/PluginConversationBehavior/Tests/PluginConversationBehaviorTests"
        ),
        .testTarget(
            name: "PluginConversationInputTests",
            dependencies: [
                "PluginConversationInput",
                "PluginMessageSender",
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderConversationInput", package: "LumiProviders"),
                .product(name: "ProviderConversationInputBlock", package: "LumiProviderConversationInputBlock"),
                .product(name: "ProviderLifecycleHooks", package: "LumiProviderLifecycleHooks"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderMessageSender", package: "LumiProviderMessageSender"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
            ],
            path: "Modules/PluginConversationInput/Tests/PluginConversationInputTests"
        ),
        .testTarget(
            name: "PluginSkillTests",
            dependencies: [
                "PluginSkill",
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "ProviderLifecycleHooks", package: "LumiProviderLifecycleHooks"),
                .product(name: "ProviderSkill", package: "LumiProviders"),
            ],
            path: "Modules/PluginSkill/Tests/PluginSkillTests"
        ),
        .testTarget(
            name: "PluginConversationSpeedTests",
            dependencies: [
                "PluginConversationSpeed",
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
            ],
            path: "Modules/PluginConversationSpeed/Tests/PluginConversationSpeedTests"
        ),
        .testTarget(
            name: "PluginConversationStateTests",
            dependencies: [
                "PluginConversationState",
                .product(name: "ProviderConversation", package: "LumiProviders"),
            ],
            path: "Modules/PluginConversationState/Tests/PluginConversationStateTests"
        ),
        .testTarget(
            name: "PluginMessageListStandardTests",
            dependencies: [
                "PluginMessageListStandard",
                .product(name: "KitMessageList", package: "LumiKitMessageList"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
                .product(name: "ProviderChatSection", package: "LumiProviders"),
                .product(name: "ProviderPromptSuggestion", package: "LumiProviders"),
                .product(name: "ProviderProject", package: "LumiProviders"),
                .product(name: "ProviderToolbar", package: "LumiProviders"),
                .product(name: "ProviderDeveloperMode", package: "LumiProviders"),
            ],
            path: "Modules/PluginMessageListStandard/Tests/PluginMessageListStandardTests"
        ),
        .testTarget(
            name: "PluginMessageRendererTests",
            dependencies: ["PluginMessageRenderer"],
            path: "Modules/PluginMessageRenderer/Tests/PluginMessageRendererTests"
        ),
        .testTarget(
            name: "PluginMessageSenderTests",
            dependencies: [
                "PluginMessageSender",
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "ProviderMessageSender", package: "LumiProviderMessageSender"),
                .product(name: "ProviderAgentLoop", package: "LumiProviderAgentLoop"),
                .product(name: "ProviderLifecycleHooks", package: "LumiProviderLifecycleHooks"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
                .product(name: "ProviderToolManager", package: "LumiProviderToolManager"),
            ],
            path: "Modules/PluginMessageSender/Tests/PluginMessageSenderTests"
        ),
        .testTarget(
            name: "PluginModelSelectorTests",
            dependencies: [
                "PluginModelSelector",
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
            ],
            path: "Modules/PluginModelSelector/Tests/PluginModelSelectorTests"
        ),
        .testTarget(
            name: "PluginLLMProviderSettingsTests",
            dependencies: [
                "PluginLLMProviderSettings",
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "ProviderStorage", package: "LumiProviders"),
                .product(name: "KitLLM", package: "LumiKitLLM"),
                .product(name: "KitUserModels", package: "LumiKitUserModels"),
            ],
            path: "Modules/PluginLLMProviderSettings/Tests/PluginLLMProviderSettingsTests"
        ),
        .testTarget(
            name: "PluginLLMProviderOpenAITests",
            dependencies: [
                "PluginLLMProviderOpenAI",
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
            ],
            path: "Modules/PluginLLMProviderOpenAI/Tests/PluginLLMProviderOpenAITests"
        ),
        .testTarget(
            name: "PluginLLMContextTests",
            dependencies: [
                "PluginLLMContext",
                .product(name: "ProviderLLMContext", package: "LumiProviderLLMContext"),
                .product(name: "ProviderConversation", package: "LumiProviders"),
                .product(name: "ProviderLLMManager", package: "LumiProviderLLMManager"),
                .product(name: "ProviderMessage", package: "LumiProviderMessage"),
            ],
            path: "Modules/PluginLLMContext/Tests/PluginLLMContextTests"
        ),
    ]
)
