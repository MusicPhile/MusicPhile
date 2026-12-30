import SwiftUI

/// Cabecera estilo póster compartida por álbum, artista y playlist.
struct DetailHeader<Actions: View, Metadata: View>: View {
    let artworkURL: URL?
    let title: String
    let metadata: Metadata
    let actions: Actions

    init(
        artworkURL: URL?,
        title: String,
        @ViewBuilder metadata: () -> Metadata,
        @ViewBuilder actions: () -> Actions
    ) {
        self.artworkURL = artworkURL
        self.title = title
        self.metadata = metadata()
        self.actions = actions()
    }

    var body: some View {
        ZStack(alignment: .leading) {
            if let artworkURL {
                CachedImage(url: artworkURL, size: 600, cornerRadius: 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .blur(radius: 40)
                    .opacity(0.35)
                    .clipped()
            } else {
                Color.primary.opacity(0.06)
            }

            HStack(alignment: .bottom, spacing: 24) {
                CachedImage(url: artworkURL, size: 200, cornerRadius: 12)
                    .frame(width: 200, height: 200)

                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.largeTitle.weight(.bold))
                        .lineLimit(2)

                    metadata
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    actions
                        .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .leading)
        .clipped()
    }
}
