import SwiftUI

/// Üvegkártya: áttetsző háttér, fénylő perem.
struct GlassCard<Content: View>: View {
    var tint: Color = .blue
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(20)
            .background(.ultraThinMaterial, in: .rect(cornerRadius: 22))
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(.white.opacity(0.6), lineWidth: 1)
            }
            .shadow(color: tint.opacity(0.25), radius: 18, y: 10)
    }
}
