import AppKit
import SwiftUI

/// Amainar's icon beside a large title and what goes under it: the onboarding window and Settings › About.
struct AppHeader<Detail: View>: View {
    let title: String
    @ViewBuilder var detail: Detail

    var body: some View {
        HStack(spacing: 20) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                detail
            }
            Spacer(minLength: 0)
        }
    }
}
