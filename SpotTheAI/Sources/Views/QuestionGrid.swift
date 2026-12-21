import SwiftUI

/// The four paintings, two rows of two. Shrinks to the height it is given.
struct QuestionGrid: View {
    let images: [RoundImage]
    let mark: (Int) -> TileView.Mark
    let tap: (Int) -> Void

    var body: some View {
        let items = Array(images.enumerated())
        VStack(spacing: 12) {
            ForEach(0..<2, id: \.self) { row in
                HStack(alignment: .top, spacing: 14) {
                    ForEach(items[min(row * 2, items.count)..<min(row * 2 + 2, items.count)], id: \.element.id) { index, image in
                        TileView(image: image, number: index + 1, state: mark(index))
                            .onTapGesture { tap(index) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel(Text("그림 \(index + 1)"))
                            .accessibilityIdentifier(DebugOptions.uiTest && image.isAI ? "tile-ai" : "tile-\(index)")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
