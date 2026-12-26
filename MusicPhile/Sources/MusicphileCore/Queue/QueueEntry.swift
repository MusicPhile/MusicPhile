import Foundation

/// Sección a la que pertenece una entrada dentro de la cola de reproducción.
public enum QueueSection: String, Sendable, Equatable, Hashable, CaseIterable, Codable {
    case context
    case user
    case autoplay
}

public typealias Section = QueueSection

public struct QueueEntry: Identifiable, Sendable, Equatable, Hashable {
    public typealias Section = QueueSection

    public let id: UUID
    public let track: Track
    public var section: QueueSection
    public var originalIndex: Int

    public init(
        id: UUID = UUID(),
        track: Track,
        section: QueueSection,
        originalIndex: Int = 0
    ) {
        self.id = id
        self.track = track
        self.section = section
        self.originalIndex = originalIndex
    }
}
