import SwiftUI

/// A titled settings section rendered as a compact, low-contrast glass card.
/// Rows are laid out by the caller; use `SettingsDivider()` between rows.
struct SettingsCard<Content: View>: View {
    let title: String?
    let footer: String?
    let content: () -> Content

    init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.48))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .padding(.leading, 2)
            }
            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.065))
            )
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.075), lineWidth: 0.7)
            )
            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.34))
                    .padding(.horizontal, 2)
            }
        }
    }
}

struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.065))
            .frame(height: 0.7)
            .padding(.leading, 0)
    }
}

/// Reusable row primitives for the Settings list.
struct SettingRow<Content: View>: View {
    let label: String
    let content: () -> Content

    init(_ label: String, @ViewBuilder content: @escaping () -> Content) {
        self.label = label
        self.content = content
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.86))
            Spacer(minLength: 12)
            content()
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.58))
        }
        .padding(.vertical, 9)
    }
}

struct SettingToggleRow: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.86))
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(.white.opacity(0.82))
        }
        .padding(.vertical, 9)
    }
}

struct SettingTextFieldRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default
    var isSecure: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.42))
            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                        .keyboardType(keyboardType)
                }
            }
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(0.06), lineWidth: 0.6)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }
}
