import SwiftUI

/// 提示词库：离线内置，点一条直接填进输入框。
struct PromptLibraryView: View {
    @Environment(\.dismiss) private var dismiss

    var onPick: (PromptItem) -> Void

    @State private var query = ""
    @State private var category = "全部"

    private var categories: [String] { ["全部"] + PromptLibrary.categories }

    private var results: [PromptItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return PromptLibrary.all.filter { item in
            let catOK = category == "全部" || item.category == category
            guard catOK else { return false }
            guard !q.isEmpty else { return true }
            return item.title.localizedCaseInsensitiveContains(q)
                || item.subtitle.localizedCaseInsensitiveContains(q)
                || item.text.localizedCaseInsensitiveContains(q)
        }
    }

    private var grouped: [(String, [PromptItem])] {
        var order: [String] = []
        var map: [String: [PromptItem]] = [:]
        for item in results {
            if map[item.category] == nil {
                map[item.category] = []
                order.append(item.category)
            }
            map[item.category]?.append(item)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                VStack(spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(categories, id: \.self) { cat in
                                let selected = category == cat
                                Button {
                                    category = cat
                                    Haptics.tap()
                                } label: {
                                    Text(cat)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(selected ? Color.white : Color.primary)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule().fill(selected ? Palette.accent : Color(uiColor: .tertiarySystemFill))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }

                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            ForEach(grouped, id: \.0) { section in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(section.0)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.leading, 4)

                                    VStack(spacing: 1) {
                                        ForEach(section.1) { item in
                                            Button {
                                                onPick(item)
                                                dismiss()
                                                Haptics.tap()
                                            } label: {
                                                HStack(spacing: 12) {
                                                    Image(systemName: item.symbol)
                                                        .font(.system(size: 15, weight: .regular))
                                                        .foregroundStyle(Palette.accent)
                                                        .frame(width: 26)

                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(item.title)
                                                            .font(.system(size: 15, weight: .medium))
                                                            .foregroundStyle(.primary)
                                                        Text(item.subtitle)
                                                            .font(.system(size: 12))
                                                            .foregroundStyle(.secondary)
                                                    }
                                                    Spacer(minLength: 0)
                                                    Image(systemName: "arrow.up.left")
                                                        .font(.system(size: 11, weight: .semibold))
                                                        .foregroundStyle(.tertiary)
                                                }
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 11)
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }

                            if grouped.isEmpty {
                                Text("没有匹配的提示词")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.top, 40)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 30)
                    }
                }
            }
            .navigationTitle("提示词")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "搜索提示词")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
