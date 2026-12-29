import SwiftUI
import AppKit

/// Renders the user's customizable avatar (either uploaded photo or warm monogram badge).
struct UserAvatarView: View {
    let image: NSImage?
    let initials: String
    let colorHex: String
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            if let nsImage = image {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color(hex: "#E6DFD8"), lineWidth: 0.8)
                    )
            } else {
                Circle()
                    .fill(Color(hex: colorHex))
                    .frame(width: size, height: size)
                Text(initials)
                    .font(ClaudeFonts.sans(max(9.5, size * 0.39), weight: .semibold))
                    .foregroundStyle(Color(hex: "#FAF9F5"))
                    .lineLimit(1)
            }
        }
        .frame(width: size, height: size)
    }
}
