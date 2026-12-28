//
//  LiveryImage.swift
//  Contrail
//
//  The plane in its airline's paint, side view. Falls back to Contrail's own
//  plane while the picture loads or when there's none.
//

import SwiftUI

struct LiveryImage: View {
    let airline: String?
    let aircraft: String?
    var height: CGFloat = 110

    @State private var image: UIImage?

    private var request: LiveryRequest? { Liveries.request(airline: airline, aircraft: aircraft) }

    var body: some View {
        Group {
            if let image = image ?? request.flatMap(Liveries.cached) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 6)
                    .transition(.opacity)
            } else {
                PlaneIcon(theme: .classic, size: min(80, height * 0.75), heading: 90)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .accessibilityHidden(true)
        .task(id: request) {
            guard let request else { image = nil; return }
            let loaded = await Liveries.image(for: request)
            withAnimation(.easeOut(duration: 0.25)) { image = loaded }
        }
    }
}
