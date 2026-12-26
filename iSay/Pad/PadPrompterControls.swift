#if os(iOS)
import SwiftUI

/// The prompter's controls for a finger. While the text runs there is only the quiet line at the
/// bottom, as on the Mac; on pause the pace, the text size and the options join it.
struct PadPrompterControls: View {
    @Environment(PrompterController.self) private var prompter
    let showsAll: Bool
    static let height: CGFloat = 60

    var body: some View {
        VStack(spacing: 14) {
            if showsAll {
                HStack(spacing: 12) {
                    PadStepper(title: "\(Int(prompter.wpm)) wpm", less: "Slower", more: "Faster",
                               decrease: prompter.slower, increase: prompter.faster)
                    PadStepper(title: "\(Int(prompter.fontSize)) pt", less: "Smaller Text", more: "Larger Text",
                               decrease: prompter.smaller, increase: prompter.bigger)
                    Menu { PrompterMenuItems(prompter: prompter, showsTextSize: false) } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .bold))
                            .frame(width: 48, height: 48)
                            .background(.foreground.opacity(0.1), in: Circle())
                            .contentShape(Circle())
                    }
                    .accessibilityLabel("Options")
                }
                .transition(.opacity)
            }
            PrompterStatus(showsExit: showsAll)
        }
        .buttonStyle(.plain)
    }
}

/// − 190 wpm +
private struct PadStepper: View {
    let title: String
    let less: String, more: String
    let decrease: () -> Void, increase: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("minus", less, decrease)
            Text(title).font(.mono(14, .medium)).monospacedDigit().lineLimit(1).fixedSize()
                .frame(minWidth: 68)
            button("plus", more, increase)
        }
        .background(.foreground.opacity(0.1), in: Capsule())
    }

    private func button(_ image: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: image).font(.system(size: 14, weight: .bold))
                .frame(width: 46, height: 48).contentShape(Rectangle())
        }
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}
#endif
