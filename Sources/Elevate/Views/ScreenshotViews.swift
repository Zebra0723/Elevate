import AppKit
import SwiftUI

/// A screenshot you can drag out of the notch into any app. Click copies it.
struct ScreenshotThumb: View {
    let item: ScreenshotItem
    @ObservedObject var shots: ScreenshotService
    var width: CGFloat
    var height: CGFloat
    var corner: CGFloat = 10

    @State private var hovering = false

    init(item: ScreenshotItem, shots: ScreenshotService, width: CGFloat, height: CGFloat, corner: CGFloat = 10) {
        self.item = item
        self.shots = shots
        self.width = width
        self.height = height
        self.corner = corner
    }

    var body: some View {
        let copied = shots.justCopied == item.id

        Image(nsImage: item.thumbnail)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.white.opacity(hovering ? 0.45 : 0.16), lineWidth: 1)
            }
            .overlay {
                if copied {
                    ZStack {
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .fill(Color.black.opacity(0.55))
                        Label("Copied", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.white)
                    }
                    .transition(.opacity)
                }
            }
            .scaleEffect(hovering ? 1.04 : 1)
            .shadow(color: Color.black.opacity(0.35), radius: hovering ? 8 : 3, y: 2)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onTapGesture { shots.copy(item) }
            .onDrag {
                NSItemProvider(contentsOf: item.url) ?? NSItemProvider(object: item.thumbnail)
            }
            .contextMenu {
                Button("Copy") { shots.copy(item) }
                Button("Copy Text") { shots.copyText(item) }
                Divider()
                if shots.canExplain {
                    Button("Explain with Apple Intelligence") { shots.explain(item) }
                }
                Button("Ask Claude About It") { shots.askClaude(item) }
                Divider()
                Button("Open") { shots.open(item) }
                Button("Show in Finder") { shots.reveal(item) }
                Divider()
                Button("Move to Trash") { shots.trash(item) }
            }
            .help("Drag it anywhere. Click to copy.")
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: hovering)
            .animation(.easeOut(duration: 0.2), value: copied)
    }
}

/// The Screenshots tab: the last few, newest first.
struct ScreenshotsPanel: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var shots: ScreenshotService

    var body: some View {
        Group {
            if shots.recent.isEmpty {
                emptyState
            } else {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(shots.recent.prefix(4)) { item in
                        VStack(spacing: 5) {
                            ScreenshotThumb(item: item, shots: shots, width: 106, height: 70)
                            Text(TennisBotData.ago(item.date))
                                .font(.system(size: 10, weight: .medium).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.45))
                        }
                    }
                    Spacer(minLength: 0)
                    Button {
                        shots.openFolder()
                        viewModel.close()
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 18, weight: .semibold))
                            Text("All")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(Color.white.opacity(0.6))
                        .frame(width: 44, height: 70)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07)))
                    }
                    .buttonStyle(PressableStyle())
                    .help("Open the screenshot folder")
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
    }

    private var emptyState: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color(red: 0.36, green: 0.55, blue: 1.0), Color(red: 0.62, green: 0.36, blue: 0.98)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.white)
                Text(hint)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                if case .noAccess = shots.status {
                    Button {
                        ScreenshotService.openPrivacySettings()
                        viewModel.close()
                    } label: {
                        Text("Open Privacy Settings")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
    }

    private var title: String {
        switch shots.status {
        case .noAccess: return "Elevate can't see your screenshots"
        case .missingFolder: return "The screenshot folder is missing"
        default: return "No screenshots yet"
        }
    }

    private var hint: String {
        switch shots.status {
        case .noAccess(let name):
            return "Allow Elevate to access \(name) in Privacy & Security → Files and Folders."
        case .missingFolder:
            return "Pick a folder in ⇧⌘5 → Options → Save to."
        default:
            return "Take one with ⇧⌘4 and it pops up here, ready to drag into a chat."
        }
    }
}
