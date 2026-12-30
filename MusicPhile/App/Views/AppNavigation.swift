import SwiftUI

struct RouteDestinationBuilderKey: EnvironmentKey {
    static let defaultValue: (AnyHashable) -> AnyView = { _ in AnyView(EmptyView()) }
}

extension EnvironmentValues {
    var routeDestinationBuilder: (AnyHashable) -> AnyView {
        get { self[RouteDestinationBuilderKey.self] }
        set { self[RouteDestinationBuilderKey.self] = newValue }
    }
}

/// Enlace de navegación por ruta compatible con macOS 12 (Monterey) y macOS 13+.
struct RouteLink<Route: Hashable, Label: View>: View {
    let value: Route
    private let label: () -> Label
    @Environment(\.routeDestinationBuilder) private var buildDestination

    init(value: Route, @ViewBuilder label: @escaping () -> Label) {
        self.value = value
        self.label = label
    }

    var body: some View {
        if #available(macOS 13.0, *) {
            NavigationLink(value: value, label: label)
        } else {
            NavigationLink(destination: buildDestination(AnyHashable(value)), label: label)
        }
    }
}

extension View {
    @ViewBuilder
    func onChangeCompat<V: Equatable>(
        of value: V,
        perform action: @escaping (V) -> Void
    ) -> some View {
        if #available(macOS 14.0, *) {
            onChange(of: value) { _, newValue in
                action(newValue)
            }
        } else {
            onChange(of: value, perform: action)
        }
    }

    @ViewBuilder
    func inspectorCompat<InspectorContent: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> InspectorContent
    ) -> some View {
        if #available(macOS 14.0, *) {
            inspector(isPresented: isPresented, content: content)
        } else {
            HStack(spacing: 0) {
                self
                if isPresented.wrappedValue {
                    Divider()
                    content()
                        .frame(width: 300)
                }
            }
        }
    }

    @ViewBuilder
    func navigationDestinationCompat<Destination: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        if #available(macOS 13.0, *) {
            navigationDestination(isPresented: isPresented, destination: destination)
        } else {
            background(
                NavigationLink(
                    isActive: isPresented,
                    destination: destination,
                    label: { EmptyView() }
                )
                .hidden()
            )
        }
    }

    @ViewBuilder
    func sidebarListCompat() -> some View {
        if #available(macOS 14.0, *) {
            listRowSeparator(.hidden)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 0, for: .scrollContent)
        } else if #available(macOS 13.0, *) {
            listRowSeparator(.hidden)
                .scrollContentBackground(.hidden)
        } else {
            self
        }
    }

    @ViewBuilder
    func sidebarColumnWidthCompat(min: CGFloat, ideal: CGFloat, max: CGFloat) -> some View {
        if #available(macOS 13.0, *) {
            navigationSplitViewColumnWidth(min: min, ideal: ideal, max: max)
        } else {
            frame(minWidth: min, idealWidth: ideal, maxWidth: max)
        }
    }

    @ViewBuilder
    func toolbarCompat() -> some View {
        if #available(macOS 15.0, *) {
            toolbar(removing: .sidebarToggle)
                .toolbarBackground(.hidden, for: .windowToolbar)
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else if #available(macOS 14.0, *) {
            toolbar(removing: .sidebarToggle)
                .toolbarBackground(.hidden, for: .windowToolbar)
        } else if #available(macOS 13.0, *) {
            toolbarBackground(.hidden, for: .windowToolbar)
        } else {
            self
        }
    }
}
