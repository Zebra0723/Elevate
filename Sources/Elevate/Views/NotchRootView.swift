import SwiftUI

/// Everything drawn in the notch panel: one black notch shape at the top
/// centre whose size, corners and content follow `NotchViewModel.mode`.
struct NotchRootView: View {
    @ObservedObject var viewModel: NotchViewModel

    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.8)

    var body: some View {
        let size = viewModel.bodySize
        let top = viewModel.topRadius
        let shape = NotchShape(topRadius: top, bottomRadius: viewModel.bottomRadius)
        let expanded = viewModel.mode == .expanded

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                Color.black
                NotchContent(viewModel: viewModel, nowPlaying: viewModel.nowPlaying, battery: viewModel.battery)
                    .padding(.horizontal, top)
            }
            .frame(width: size.width + top * 2, height: size.height)
            .clipShape(shape)
            .contentShape(shape)
            .shadow(color: Color.black.opacity(expanded ? 0.55 : 0), radius: 18, x: 0, y: 8)
            .opacity(viewModel.isShapeVisible ? 1 : 0)
            .onTapGesture { viewModel.handleTap() }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .animation(Self.spring, value: viewModel.mode)
        .animation(Self.spring, value: size)
    }
}

/// Picks the content for the current mode and cross-fades between them.
struct NotchContent: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var nowPlaying: NowPlayingService
    @ObservedObject var battery: BatteryService

    var body: some View {
        ZStack(alignment: .top) {
            switch viewModel.mode {
            case .idle, .peek:
                Color.clear
            case .compact:
                CompactMusicView(viewModel: viewModel, nowPlaying: nowPlaying)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            case .alert:
                if let alert = viewModel.alert {
                    AlertView(alert: alert, gap: viewModel.notchSize.width)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            case .expanded:
                ExpandedView(viewModel: viewModel, nowPlaying: nowPlaying, battery: battery)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
