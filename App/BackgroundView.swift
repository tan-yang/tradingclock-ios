import SwiftUI

/// Theme backdrop: layered radial gradient plus four slowly drifting light
/// blobs. The native Liquid Glass surfaces on top sample this content.
struct BackgroundView: View {
    let theme: AppTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        GeometryReader { proxy in
            let longest = max(proxy.size.width, proxy.size.height)
            ZStack {
                theme.base
                ForEach(Array(theme.ellipses.enumerated()), id: \.offset) { _, ellipse in
                    RadialGradient(
                        colors: [ellipse.color, ellipse.color.opacity(0)],
                        center: ellipse.center,
                        startRadius: 0,
                        endRadius: longest * ellipse.radiusFactor
                    )
                }
                ForEach(Array(theme.blobs.enumerated()), id: \.offset) { index, blob in
                    let shift: CGFloat = drift ? 1 : -1
                    let dx = CGFloat(index % 2 == 0 ? 1 : -1) * 14 * shift
                    let dy = CGFloat(index < 2 ? 1 : -1) * 12 * shift
                    Circle()
                        .fill(blob.color)
                        .frame(width: blob.size, height: blob.size)
                        .blur(radius: 72)
                        .position(
                            x: proxy.size.width * blob.x + dx,
                            y: proxy.size.height * blob.y + dy
                        )
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                withAnimation(.easeInOut(duration: 0.3)) { drift = false }
            }
        }
    }
}
