import SwiftUI
import MusicphileCore

/// Página completa de álbumes (discografía) de un artista, abierta desde el
/// enlace «Ver todo» del carrusel de álbumes de `ArtistDetailView`.
///
/// Carga la página de discografía con `InnerTubeClient.browseArtistAlbums(browseId:params:)`
/// y muestra los álbumes en una cuadrícula. El parseo extrae los ítems de álbum
/// (`browseId` con prefijo `MPREb_`) de la respuesta de `/browse`; si no se
/// reconoce ningún álbum, se muestra un estado vacío en lugar de inventar datos.
struct ArtistAlbumsView: View {
    let client: InnerTubeClient
    let artistName: String
    let browseId: String
    let params: String

    @State private var loadState: LoadState = .loading
    @State private var reloadID = 0

    private enum LoadState {
        case loading
        case loaded([CarouselItem])
        case empty
        case failed(MusicphileError)
    }

    private var loadPhase: LoadPhase {
        switch loadState {
        case .loading: return .loading
        case .loaded: return .loaded
        case .empty, .failed: return .message
        }
    }

    var body: some View {
        Group {
            switch loadState {
            case .loading:
                DelayedLoading(message: "Cargando álbumes…")
                    .transition(.opacity)
            case .empty:
                StatusMessageView(
                    info: "No encontramos más álbumes de este artista."
                )
                .transition(.opacity)
            case .failed(let error):
                StatusMessageView(
                    error: error,
                    actionTitle: "Reintentar"
                ) { reloadID += 1 }
                .transition(.opacity)
            case .loaded(let albums):
                albumContent(albums)
                    .transition(.opacity)
            }
        }
        .frame(minWidth: 480, minHeight: 420)
        .animation(.easeOut(duration: 0.25), value: loadPhase)
        .task(id: reloadID) {
            await loadAlbums()
        }
        .navigationTitle("Álbumes de \(artistName)")
    }

    @ViewBuilder
    private func albumContent(_ albums: [CarouselItem]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AdaptiveCoverGrid(items: albums) { album in
                    if album.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || !album.id.hasPrefix("MPREb_") {
                        CoverCell(
                            title: album.title,
                            subtitle: album.subtitle ?? "",
                            thumbnailURL: album.thumbnailURL
                        )
                        .contentShape(Rectangle())
                    } else {
                        NavigationLink(value: AlbumRoute(browseId: album.id)) {
                            CoverCell(
                                title: album.title,
                                subtitle: album.subtitle ?? "",
                                thumbnailURL: album.thumbnailURL
                            )
                        }
                        .buttonStyle(.plain)
                        .contentShape(Rectangle())
                    }
                }
            }
            .padding(24)
        }
    }

    @MainActor
    private func loadAlbums() async {
        loadState = .loading
        do {
            let json = try await client.browseArtistAlbums(browseId: browseId, params: params)
            guard !Task.isCancelled else { return }
            let albums = Self.albumItems(from: json)
            guard !albums.isEmpty else {
                loadState = .empty
                return
            }
            loadState = .loaded(albums)
        } catch is CancellationError {
            return
        } catch let error as MusicphileError {
            guard !Task.isCancelled else { return }
            loadState = .failed(error)
        } catch {
            guard !Task.isCancelled else { return }
            loadState = .failed(MusicphileError(from: error))
        }
    }

    // MARK: - Parseo de álbumes de la respuesta de discografía

    /// Extrae los álbumes de una respuesta de `/browse` de discografía de artista.
    /// Recorre la respuesta buscando `musicResponsiveListItemRenderer` cuyo
    /// `navigationEndpoint.browseEndpoint.browseId` empiece por `MPREb_`
    /// (identificador de álbum).
    private static func albumItems(from json: [String: Any]) -> [CarouselItem] {
        let renderers = findAll(key: "musicResponsiveListItemRenderer", in: json)
            .compactMap { $0 as? [String: Any] }

        var items: [CarouselItem] = []
        var seen: Set<String> = []
        for renderer in renderers {
            guard let browse = dig(renderer, ["navigationEndpoint", "browseEndpoint"]) as? [String: Any],
                  let bid = browse["browseId"] as? String, !bid.isEmpty,
                  bid.hasPrefix("MPREb_") else { continue }
            guard seen.insert(bid).inserted else { continue }

            let title = extractTitle(from: renderer)
            guard !title.isEmpty, title != "Sin título" else { continue }

            items.append(
                CarouselItem(
                    id: bid,
                    title: title,
                    subtitle: extractSubtitle(from: renderer),
                    thumbnailURL: extractThumbnailURL(from: renderer),
                    type: .album,
                    browseId: bid
                )
            )
        }
        return items
    }

    // MARK: - Extracción de campos (estructuras inferidas de /browse)

    private static func extractTitle(from renderer: [String: Any]) -> String {
        let runs = dig(renderer, [
            "flexColumns", 0, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []
        for run in runs {
            if let text = (run["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !text.isEmpty {
                return text
            }
        }
        return ""
    }

    private static func extractSubtitle(from renderer: [String: Any]) -> String {
        let runs = dig(renderer, [
            "flexColumns", 1, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []
        var parts: [String] = []
        for run in runs {
            if let text = (run["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !text.isEmpty, !isSeparator(text) {
                parts.append(text)
            }
        }
        return parts.joined(separator: " • ")
    }

    private static func extractThumbnailURL(from renderer: [String: Any]) -> URL? {
        let thumbnails = dig(renderer, [
            "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        guard let best = thumbnails.max(by: { lhs, rhs in
            intValue(lhs["width"]) * intValue(lhs["height"]) <
                intValue(rhs["width"]) * intValue(rhs["height"])
        }) ?? thumbnails.last,
              let urlString = best["url"] as? String else { return nil }
        return URL(string: urlString)
    }

    // MARK: - Utilidades de recorrido JSON (locales, sin tocar parsers)

    private static func findAll(key: String, in value: Any) -> [Any] {
        var results: [Any] = []
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let match = dict[key] { results.append(match) }
                for (_, child) in dict { walk(child) }
            } else if let array = node as? [Any] {
                for child in array { walk(child) }
            }
        }
        walk(value)
        return results
    }

    private static func dig(_ value: Any?, _ path: [Any]) -> Any? {
        var current = value
        for key in path {
            if let k = key as? String, let dict = current as? [String: Any] {
                current = dict[k]
            } else if let i = key as? Int, let array = current as? [Any], array.indices.contains(i) {
                current = array[i]
            } else {
                return nil
            }
        }
        return current
    }

    private static func intValue(_ value: Any?) -> Int {
        if let int = value as? Int { return int }
        if let number = value as? NSNumber { return number.intValue }
        if let double = value as? Double { return Int(double) }
        if let string = value as? String, let int = Int(string) { return int }
        return 0
    }

    private static func isSeparator(_ text: String) -> Bool {
        let stripped = text.replacingOccurrences(of: "•", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty
    }
}
