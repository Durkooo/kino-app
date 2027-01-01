import SwiftUI

struct SubtitleOverlay: View {
    let text: String
    let video: CGSize
    let place: SubtitlePlace
    let size: SubtitleSize

    var body: some View {
        GeometryReader { geo in
            let l = SubtitleLayout(screen: geo.size, video: video, place: place, size: size)
            let w = max(l.font * 0.045, 1)
            Text(text)
                .font(.system(size: l.font, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                // Obrys, aby bol text čitateľný aj na snehu.
                .shadow(color: .black, radius: w * 0.4, x: w, y: w)
                .shadow(color: .black, radius: w * 0.4, x: -w, y: -w)
                .shadow(color: .black.opacity(0.8), radius: w * 1.5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: geo.size.width * 0.9)
                .padding(l.isBelowPicture ? .top : .bottom, l.edge)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: l.isBelowPicture ? .top : .bottom)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
