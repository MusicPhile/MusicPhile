import SwiftUI

/// Fase visual que permite animar los cambios de carga sin exigir que los
/// modelos asociados al estado sean `Equatable`.
enum LoadPhase: Equatable {
    case loading
    case loaded
    case message
}

/// Marcador de cabecera que sustituye a la rueda durante los primeros 300 ms.
/// La rueda solo se revela si la carga sigue en curso; al desaparecer la vista,
/// SwiftUI cancela la tarea de espera.
struct DelayedLoading: View {
    let message: String

    @State private var showsSpinner = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 20) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 200, height: 200)

                    VStack(alignment: .leading, spacing: 10) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.gray.opacity(0.2))
                            .frame(width: 220, height: 22)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.gray.opacity(0.15))
                            .frame(width: 150, height: 14)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.gray.opacity(0.15))
                            .frame(width: 110, height: 30)
                            .padding(.top, 6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)
                }

                Divider()

                if showsSpinner {
                    StatusMessageView(loading: message)
                        .transition(.opacity)
                }
            }
            .padding(24)
        }
        .task {
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                showsSpinner = true
            }
        }
    }
}
