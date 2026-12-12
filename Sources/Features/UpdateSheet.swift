import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 发现新版本时弹出：版本号、更新内容、下载地址、一键打开/复制。
struct UpdateSheet: View {
    let info: UpdateChecker.Info
    var currentVersion: String
    var currentBuild: Int
    var onLater: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var copied = false

    private var downloadURL: URL? { URL(string: info.url) }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        hero
                        versionRow
                        if let notes = info.notes, !notes.isEmpty { notesBlock(notes) }
                        urlBlock
                        actions
                        hint
                        Spacer(minLength: 10)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("发现新版本")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("稍后") {
                        onLater()
                        dismiss()
                    }
                }
            }
        }
    }

    // MARK: 子视图

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(Palette.accent.opacity(0.16))
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 2) {
                    Text("光语 \(info.version)")
                        .font(.system(size: 18, weight: .semibold))
                    Text("build \(info.build)" + (info.size.map { " · " + Format.bytes($0) } ?? ""))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.top, 4)
    }

    private var versionRow: some View {
        HStack(spacing: 8) {
            Capsule().fill(Palette.separator.opacity(0.5)).frame(height: 1)
            Text("当前 \(currentVersion) (build \(currentBuild))")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .fixedSize()
            Capsule().fill(Palette.separator.opacity(0.5)).frame(height: 1)
        }
    }

    private func notesBlock(_ notes: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("更新内容")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            ForEach(Array(notes.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 7) {
                    Circle().fill(Palette.accent).frame(width: 5, height: 5).padding(.top, 6)
                    Text(line)
                        .font(.system(size: 13.5))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var urlBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("下载地址")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Text(info.url)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.middle)
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            Button {
                if let downloadURL { openURL(downloadURL) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "safari.fill")
                    Text("在浏览器中下载")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Palette.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                #if canImport(UIKit)
                UIPasteboard.general.string = info.url
                #endif
                copied = true
                Haptics.tap()
                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    copied = false
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    Text(copied ? "已复制" : "复制下载链接")
                        .font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(copied ? Palette.mint : Palette.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("安装方式")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("未签名包需要自签：把 IPA 拖进 Sideloadly，选证书后 Start。覆盖安装会保留本地对话。")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 2)
    }
}
