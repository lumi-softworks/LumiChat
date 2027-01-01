#if os(macOS)
import AppKit
#endif
import Foundation
import KitLLM
import LumiUI
import SwiftUI

/// 支持模型下载的供应商通用下载视图。
///
/// 该视图只依赖 `ModelDownloadCapability` 与 `ProviderModelDownloadViewModel`，
/// 不感知具体供应商实现，也不直接持有 downloader。
@MainActor
struct ProviderModelDownloadView: View {
    @LumiTheme private var theme

    private let capability: any ModelDownloadCapability
    private let models: [LLMModelInfo]
    private let onSelectModel: (String) -> Void
    private let isModelSelected: (String) -> Bool
    @ObservedObject private var viewModel: ProviderModelDownloadViewModel
    @State private var speedLimitBytes: Int
    /// 等待确认删除的模型 id；`nil` 表示没有弹窗。
    @State private var pendingDeleteModelID: String?
    #if os(macOS)
    @State private var deviceInfo: LocalDeviceInfo
    #endif

    init(
        models: [LLMModelInfo],
        capability: any ModelDownloadCapability,
        viewModel: ProviderModelDownloadViewModel,
        onSelectModel: @escaping (String) -> Void,
        isModelSelected: @escaping (String) -> Bool
    ) {
        self.models = models
        self.capability = capability
        self.viewModel = viewModel
        self.onSelectModel = onSelectModel
        self.isModelSelected = isModelSelected
        _speedLimitBytes = State(initialValue: viewModel.downloadState.speedLimitBytesPerSecond ?? 0)
        #if os(macOS)
        _deviceInfo = State(initialValue: .current(cacheDirectory: capability.modelCacheDirectoryURL))
        #endif
    }

    var body: some View {
        #if os(macOS)
        DeviceInfoSection(info: deviceInfo)
        #endif
        AppSettingSection(title: pluginLocalization.string("模型下载")) {
            VStack(spacing: 0) {
                cacheRow
                Divider()
                    .padding(.vertical, 8)
                downloadSpeedRow
            }
        }
        AppSettingSection(title: pluginLocalization.string("可用模型")) {
            VStack(spacing: 0) {
                ForEach(Array(models.enumerated()), id: \.element.id) { index, model in
                    if index > 0 {
                        Divider()
                            .padding(.vertical, 4)
                    }
                    modelRow(model)
                }
            }
        }
        .onAppear {
            capability.refreshDownloadState()
            #if os(macOS)
            deviceInfo = .current(cacheDirectory: capability.modelCacheDirectoryURL)
            #endif
        }
        .confirmationDialog(
            pluginLocalization.string("删除模型？"),
            isPresented: Binding(
                get: { pendingDeleteModelID != nil },
                set: { if !$0 { pendingDeleteModelID = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(pluginLocalization.string("删除"), role: .destructive) {
                guard let modelID = pendingDeleteModelID else { return }
                pendingDeleteModelID = nil
                viewModel.deleteModel(modelID: modelID, capability: capability)
            }
            Button(pluginLocalization.string("取消"), role: .cancel) {
                pendingDeleteModelID = nil
            }
        } message: {
            if let modelID = pendingDeleteModelID, isModelSelected(modelID) {
                Text(pluginLocalization.string("当前正在使用该模型，删除后下次发送会自动重新下载。"))
            } else {
                Text(pluginLocalization.string("删除后需要重新下载才能再次使用。"))
            }
        }
    }

    private var downloadState: LLMModelDownloadState { viewModel.downloadState }

    private var cacheRow: some View {
        AppSettingRow(
            title: pluginLocalization.string("缓存占用"),
            description: ByteCountFormatter.string(fromByteCount: downloadState.cacheSizeBytes, countStyle: .file),
            icon: "internaldrive"
        ) {
            #if os(macOS)
            AppButton(pluginLocalization.string("打开"), systemImage: "folder", style: .secondary, size: .small) {
                NSWorkspace.shared.open(capability.modelCacheDirectoryURL)
            }
            #endif
        }
    }

    private var downloadSpeedRow: some View {
        AppSettingRow(
            title: pluginLocalization.string("下载限速"),
            description: speedLimitDescription,
            icon: "speedometer"
        ) {
            Picker("", selection: $speedLimitBytes) {
                Text(pluginLocalization.string("不限速")).tag(0)
                Text("512 KB/s").tag(512 * 1024)
                Text("1 MB/s").tag(1024 * 1024)
                Text("2 MB/s").tag(2 * 1024 * 1024)
                Text("5 MB/s").tag(5 * 1024 * 1024)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 120)
            .onChange(of: speedLimitBytes) { value in
                capability.setDownloadSpeedLimit(bytesPerSecond: value > 0 ? value : nil)
            }
        }
    }

    /// 把状态（或模型 id）与内存/磁盘需求拼成一行。
    ///
    /// 已下载模型用实际磁盘占用，未下载模型用元数据里的完整体积（标注「约」）。
    private static func composedDescription(
        status: String,
        minimumMemoryBytes: Int64?,
        sizeBytes: Int64?,
        sizeIsExact: Bool
    ) -> String {
        var parts = [status]
        if let minimumMemoryBytes, minimumMemoryBytes > 0 {
            let gib = (minimumMemoryBytes + 1_073_741_823) / 1_073_741_824
            parts.append(String(format: pluginLocalization.string("最低 %lld GB 内存"), gib))
        }
        if let sizeBytes, sizeBytes > 0 {
            let formatted = ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
            let key = sizeIsExact ? "%@ 磁盘" : "约 %@ 磁盘"
            parts.append(String(format: pluginLocalization.string(key), formatted))
        }
        return parts.joined(separator: " · ")
    }

    private var speedLimitDescription: String {
        switch speedLimitBytes {
        case 0: pluginLocalization.string("不限速")
        case 512 * 1024: "512 KB/s"
        case 1024 * 1024: "1 MB/s"
        case 2 * 1024 * 1024: "2 MB/s"
        case 5 * 1024 * 1024: "5 MB/s"
        default: pluginLocalization.string("自定义")
        }
    }

    @ViewBuilder
    private func modelRow(_ model: LLMModelInfo) -> some View {
        let isDownloading = downloadState.modelID == model.id && downloadState.status == .downloading
        let isPaused = downloadState.modelID == model.id && downloadState.status == .paused
        let isFailed = Self.isFailed(downloadState, modelID: model.id)
        let isQueued = viewModel.queuedModelIDs.contains(model.id)
        let isCached = !isDownloading && !isPaused && downloadState.downloadedModelIDs.contains(model.id)
        let isSelected = isModelSelected(model.id)
        // 根据状态确定图标
        let rowIcon: String = {
            if isSelected { return "checkmark.circle.fill" }
            if isDownloading { return "arrow.down.circle" }
            if isPaused { return "pause.circle" }
            if isFailed { return "exclamationmark.triangle" }
            if isQueued { return "clock" }
            if isCached { return "externaldrive.fill" }
            return "arrow.down.circle"
        }()
        // 根据状态确定描述；状态之后追加最低内存与磁盘占用。
        let statusText: String = {
            if isDownloading { return pluginLocalization.string("正在下载...") }
            if isPaused { return pluginLocalization.string("已暂停") }
            if isFailed { return pluginLocalization.string("下载失败") }
            if isQueued { return pluginLocalization.string("排队中") }
            if isCached { return pluginLocalization.string("已下载") }
            return model.id
        }()
        let cachedSizeBytes = isCached ? downloadState.downloadedModelSizesBytes[model.id] : nil
        AppSettingRow(
            title: model.displayName,
            description: Self.composedDescription(
                status: statusText,
                minimumMemoryBytes: model.minimumMemoryBytes,
                sizeBytes: cachedSizeBytes ?? model.downloadSizeBytes,
                sizeIsExact: cachedSizeBytes != nil
            ),
            icon: rowIcon
        ) {
            HStack(spacing: 6) {
                if isDownloading || isPaused {
                    // 下载进度
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(Int(downloadState.progress.fractionCompleted * 100))%")
                            .font(.appMicro)
                            .foregroundStyle(theme.textSecondary)
                        if isDownloading, let speed = downloadState.progress.speedBytesPerSecond, speed > 0 {
                            Text(ByteCountFormatter.string(fromByteCount: Int64(speed), countStyle: .file) + "/s")
                                .font(.appMicro)
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                }
                // 操作按钮
                actionButtons(
                    modelID: model.id,
                    isDownloading: isDownloading,
                    isPaused: isPaused,
                    isQueued: isQueued,
                    isCached: isCached
                )
            }
        }
        .onTapGesture {
            if isCached {
                onSelectModel(model.id)
            }
        }
        // 下载进度条（在行下方）
        if isDownloading || isPaused {
            ProgressView(value: downloadState.progress.fractionCompleted)
                .tint(theme.primary)
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
        }
        // 错误信息
        if let errorMessage = failureMessage(for: model.id) {
            Text(errorMessage)
                .font(.appMicro)
                .foregroundStyle(theme.error)
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
        }
    }

    /// 该行是否处于失败态：下载器把失败原因挂在出错的模型上。
    private static func isFailed(_ state: LLMModelDownloadState, modelID: String) -> Bool {
        guard state.modelID == modelID, case .failed = state.status else { return false }
        return true
    }

    /// 该行要显示的失败原因：最近一次操作（下载 / 删除）优先，其次是下载器状态。
    private func failureMessage(for modelID: String) -> String? {
        if viewModel.errorModelID == modelID, let message = viewModel.errorMessage {
            return message
        }
        guard downloadState.modelID == modelID, case let .failed(message) = downloadState.status else {
            return nil
        }
        return message
    }

    @ViewBuilder
    private func actionButtons(
        modelID: String,
        isDownloading: Bool,
        isPaused: Bool,
        isQueued: Bool,
        isCached: Bool
    ) -> some View {
        if isCached {
            AppButton(pluginLocalization.string("删除"), systemImage: "trash", style: .destructive, size: .small) {
                pendingDeleteModelID = modelID
            }
        } else if isDownloading {
            AppButton(systemImage: "pause.fill", style: .tonal, size: .small) {
                capability.pauseDownload()
            }
            .help(pluginLocalization.string("暂停下载"))
            AppButton(systemImage: "xmark", style: .ghost, size: .small) {
                viewModel.cancelDownload(capability: capability)
            }
            .help(pluginLocalization.string("取消下载"))
        } else if isPaused {
            AppButton(systemImage: "play.fill", style: .tonal, size: .small) {
                resumeDownload(modelID)
            }
            .help(pluginLocalization.string("继续下载"))
            AppButton(systemImage: "xmark", style: .ghost, size: .small) {
                viewModel.cancelDownload(capability: capability)
            }
            .help(pluginLocalization.string("取消下载"))
        } else if isQueued {
            // 已在队列中：不再给按钮，避免重复入队。
            EmptyView()
        } else {
            AppButton(pluginLocalization.string("下载"), systemImage: "arrow.down.circle", style: .primary, size: .small) {
                startDownload(modelID)
            }
        }
    }

    private func startDownload(_ modelID: String) {
        Task {
            await viewModel.startDownload(modelID: modelID, capability: capability)
        }
    }

    /// 继续下载；结束后与初次下载一样把失败原因显示在对应模型下。
    private func resumeDownload(_ modelID: String) {
        Task {
            await viewModel.resumeDownload(modelID: modelID, capability: capability)
        }
    }
}
