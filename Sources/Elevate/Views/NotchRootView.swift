import SwiftUI

/// Everything drawn in the notch panel: one black notch shape at the top
/// centre whose size, corners and content follow `NotchViewModel.mode`.
struct NotchRootView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var settings = AppSettings.shared
    @Namespace var namespace

    var body: some View {
        let size = viewModel.bodySize
        let top = viewModel.topRadius
        let shape = NotchShape(topRadius: top, bottomRadius: viewModel.bottomRadius)
        let expanded = viewModel.mode == .expanded

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                Color.black
                NotchContent(
                    viewModel: viewModel,
                    nowPlaying: viewModel.nowPlaying,
                    battery: viewModel.battery,
                    orders: viewModel.orders,
                    tennis: viewModel.tennis,
                    namespace: namespace
                )
                .padding(.horizontal, top)
            }
            .frame(width: size.width + top * 2, height: size.height)
            .clipShape(shape)
            .contentShape(shape)
            .shadow(color: Color.black.opacity(expanded ? 0.6 : 0), radius: 24, x: 0, y: 10)
            .opacity(viewModel.isShapeVisible ? 1 : 0)
            .onTapGesture { viewModel.handleTap() }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .animation(viewModel.animation, value: viewModel.mode)
        .animation(viewModel.animation, value: size)
    }
}

/// Picks the content for the current mode and cross-fades between them.
struct NotchContent: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var nowPlaying: NowPlayingService
    @ObservedObject var battery: BatteryService
    @ObservedObject var orders: OrderTrackService
    @ObservedObject var tennis: TennisBotService
    let namespace: Namespace.ID

    var body: some View {
        ZStack(alignment: .top) {
            switch viewModel.mode {
            case .idle, .peek:
                Color.clear
            case .compact:
                CompactMusicView(viewModel: viewModel, nowPlaying: nowPlaying, namespace: namespace)
                    .transition(.notchContent)
            case .alert:
                if case .headphones(let info)? = viewModel.alert {
                    HeadphonesPopView(viewModel: viewModel, info: info)
                        .transition(.notchContent)
                } else if case .nowPlaying(let title, let artist)? = viewModel.alert {
                    TrackPopView(
                        viewModel: viewModel,
                        nowPlaying: nowPlaying,
                        title: title,
                        artist: artist,
                        namespace: namespace
                    )
                    .transition(.notchContent)
                } else if let alert = viewModel.alert, alert.isCard {
                    CardPopView(viewModel: viewModel, alert: alert)
                        .transition(.notchContent)
                } else if let alert = viewModel.alert {
                    AlertView(alert: alert, gap: viewModel.notchSize.width)
                        .transition(.notchContent)
                }
            case .expanded:
                ExpandedView(
                    viewModel: viewModel,
                    nowPlaying: nowPlaying,
                    battery: battery,
                    orders: orders,
                    tennis: tennis,
                    namespace: namespace
                )
                .transition(.notchContent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Content fades in from a soft blur, slightly after the notch starts growing,
/// and leaves quickly so it never spills while the notch shrinks.
private struct BlurFade: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        content
            .blur(radius: active ? 10 : 0)
            .scaleEffect(active ? 0.92 : 1, anchor: .top)
            .opacity(active ? 0 : 1)
    }
}

extension AnyTransition {
    static var notchContent: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurFade(active: true), identity: BlurFade(active: false))
                .animation(.spring(response: 0.38, dampingFraction: 0.86).delay(0.06)),
            removal: .modifier(active: BlurFade(active: true), identity: BlurFade(active: false))
                .animation(.easeIn(duration: 0.12))
        )
    }
}

/// A row split around the camera: something on the left, a gap the width of
/// the notch, something on the right.
struct CompactRow<Leading: View, Trailing: View>: View {
    let gap: CGFloat
    let leading: Leading
    let trailing: Trailing

    init(gap: CGFloat, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.gap = gap
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 0) {
            leading.frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: gap)
            trailing.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}

/// Buttons shrink a little while pressed and spring back.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.85 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
