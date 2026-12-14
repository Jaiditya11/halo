import SwiftUI

/// Full-window sheet used for Settings and History: fits small window sizes and scrolls.
struct OverlayPanel<Content: View>: View {
    let title: String
    let close: () -> Void
    @Environment(\.haloTheme) private var theme
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.system(size: 13, weight: .semibold))
                Spacer()
                IconButton(systemName: "xmark", help: "Close (Esc)", action: close)
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .frame(height: 40)
            .background(WindowDragArea())

            Divider().opacity(0.35)

            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
        }
        .background(Theme.sheetFill(theme))
    }
}
