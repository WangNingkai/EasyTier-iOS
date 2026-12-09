import SwiftUI

struct MultilineFieldRow<Accessory: View>: View {
    let title: LocalizedStringKey
    let placeholder: LocalizedStringKey
    @Binding var text: String
    var monospaced: Bool = true
    var lineLimit: ClosedRange<Int> = 1...4
    @ViewBuilder let accessory: () -> Accessory

    init(
        _ title: LocalizedStringKey,
        placeholder: LocalizedStringKey,
        text: Binding<String>,
        monospaced: Bool = true,
        lineLimit: ClosedRange<Int> = 1...4,
        @ViewBuilder accessory: @escaping () -> Accessory
    ) {
        self.title = title
        self.placeholder = placeholder
        self._text = text
        self.monospaced = monospaced
        self.lineLimit = lineLimit
        self.accessory = accessory
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                accessory()
            }

            TextField(
                placeholder,
                text: $text,
                prompt: Text(placeholder),
                axis: .vertical
            )
            .labelsHidden()
            .font(monospaced ? .body.monospaced() : .body)
            .lineLimit(lineLimit)
            .adaptiveNoTextInputAutocapitalization()
            .autocorrectionDisabled()
        }
    }
}

extension MultilineFieldRow where Accessory == EmptyView {
    init(
        _ title: LocalizedStringKey,
        placeholder: LocalizedStringKey,
        text: Binding<String>,
        monospaced: Bool = true,
        lineLimit: ClosedRange<Int> = 1...4
    ) {
        self.init(
            title,
            placeholder: placeholder,
            text: text,
            monospaced: monospaced,
            lineLimit: lineLimit,
            accessory: { EmptyView() }
        )
    }
}
