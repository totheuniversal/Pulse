import SwiftUI

/// A glass surface with a title row.
struct Panel<Accessory: View, Content: View>: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 22)
                Text(title).font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                accessory
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.panelRadius))
    }
}

/// One large number with its unit and a line of context.
///
/// Values change without animation on purpose. Animating them redraws the glass at the display's full
/// refresh rate, which costs enough CPU and GPU time to distort the readings.
struct Readout: View {
    let label: String
    /// `nil` shows a dash, for a reading this Mac does not publish.
    let value: String?
    let unit: String
    var detail = ""
    var explanation: String?
    var size: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value ?? "–")
                    .font(.system(size: size, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(value == nil ? .tertiary : .primary)
                if value != nil {
                    Text(unit)
                        .font(.system(size: size * 0.42, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            HStack(spacing: 4) {
                Text(detail)
                if let explanation { InfoButton(text: explanation) }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Explains a missing reading on click.
private struct InfoButton: View {
    let text: String
    @State private var isShown = false

    var body: some View {
        Button("Why?", systemImage: "info.circle") { isShown.toggle() }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .popover(isPresented: $isShown, arrowEdge: .bottom) {
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .lineLimit(nil) // The readout around the button allows only one line.
                    .frame(width: 280, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
            }
    }
}
