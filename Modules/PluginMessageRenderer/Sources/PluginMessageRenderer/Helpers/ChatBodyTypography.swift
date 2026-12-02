import SwiftUI

/// 聊天正文的统一字号（用户消息与助手 Markdown 正文共用）。
///
/// 输入框编辑器是 15pt；用户消息此前用 `.appBody`（macOS 的
/// `.subheadline` 只有 11pt），发出后文字突然缩小两档。
enum ChatBodyTypography {
    static let fontSize: CGFloat = 14
    static var font: Font { .system(size: fontSize) }
}
