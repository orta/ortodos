import Attodo
import SwiftUI

/// The When popover: where a to-do goes next.
struct WhenPicker: View {
    let personal: Bool
    let pick: (When) -> Void

    /// Only the personal space has an Inbox.
    static func options(personal: Bool) -> [When] {
        personal ? [.today, .evening, .tomorrow, .anytime, .someday, .inbox] : [.today, .evening, .tomorrow, .anytime, .someday]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("When")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 6)
            ForEach(Self.options(personal: personal), id: \.self) { when in
                if when == .anytime || when == .inbox { Divider().padding(.vertical, 3) }
                WhenOption(when: when) { pick(when) }
            }
        }
        .padding(10)
        .frame(width: 210)
    }
}

private struct WhenOption: View {
    let when: When
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: when.icon)
                    .foregroundStyle(hovering ? .white : when.color)
                    .frame(width: 18)
                Text(when.title)
                Spacer()
                if let key = when.shortcut {
                    Text("⌘\(String(key.character).uppercased())")
                        .font(.system(size: 11))
                        .foregroundStyle(hovering ? .white.opacity(0.8) : .secondary)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(hovering ? .white : .primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 5).fill(hovering ? Theme.checked : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
