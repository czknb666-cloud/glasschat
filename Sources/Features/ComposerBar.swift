import SwiftUI

struct ComposerBar: View {
    @Binding var text: String
    var isStreaming: Bool
    var placeholder: String
    var onSend: () -> Void
    var onStop: () -> Void
    var onOpenLibrary: () -> Void = {}

    @FocusState private var focused: Bool

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            HStack(alignment: .bottom, spacing: 8) {
                Button(action: onOpenLibrary) {
                    Image(systemName: "text.badge.plus")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                TextField(placeholder, text: $text, axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15.5))
                    .focused($focused)
                    .submitLabel(.return)
                    .padding(.leading, 2)

                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .glassSurface(22)

            Button(action: {
                if isStreaming {
                    onStop()
                } else {
                    onSend()
                    focused = true
                }
            }) {
                ZStack {
                    Circle()
                        .fill(isStreaming
                              ? AnyShapeStyle(Palette.rose.opacity(0.9))
                              : AnyShapeStyle(canSend
                                              ? LinearGradient(colors: [Palette.accent, Palette.accent],
                                                               startPoint: .topLeading, endPoint: .bottomTrailing)
                                              : LinearGradient(colors: [Color.gray.opacity(0.35), Color.gray.opacity(0.35)],
                                                               startPoint: .top, endPoint: .bottom)))
                        .frame(width: 46, height: 46)
                    Image(systemName: isStreaming ? "stop.fill" : "arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
            .disabled(!isStreaming && !canSend)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isStreaming)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: canSend)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .animation(.easeInOut(duration: 0.18), value: text.isEmpty)
    }
}
