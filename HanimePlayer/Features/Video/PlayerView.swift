import SwiftUI
import AVKit
import UIKit

struct PlayerView: UIViewControllerRepresentable {
    let player: AVPlayer
    var showsPlaybackControls: Bool = true
    var onExitFullScreen: (() -> Void)? = nil

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player
        vc.allowsPictureInPicturePlayback = true
        vc.canStartPictureInPictureAutomaticallyFromInline = true
        vc.showsPlaybackControls = showsPlaybackControls
        vc.videoGravity = .resizeAspect
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        uiViewController.player = player
        uiViewController.showsPlaybackControls = showsPlaybackControls
        context.coordinator.onExitFullScreen = onExitFullScreen
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onExitFullScreen: onExitFullScreen)
    }

    final class Coordinator: NSObject, AVPlayerViewControllerDelegate {
        var onExitFullScreen: (() -> Void)?

        init(onExitFullScreen: (() -> Void)?) {
            self.onExitFullScreen = onExitFullScreen
        }

        func playerViewController(
            _ playerViewController: AVPlayerViewController,
            willEndFullScreenPresentationWithAnimationCoordinator coordinator: any UIViewControllerTransitionCoordinator
        ) {
            coordinator.animate(alongsideTransition: nil) { [weak self] _ in
                self?.onExitFullScreen?()
            }
        }
    }
}

struct PlayerSurfaceView: View {
    let player: AVPlayer
    @State private var isLandscapePresented = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            PlayerView(player: player)

            Button {
                isLandscapePresented = true
            } label: {
                Image(systemName: "rectangle.landscape.rotate")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(.black.opacity(0.55), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("横屏播放")
            .padding(8)
        }
        .background(Color.black)
        .fullScreenCover(isPresented: $isLandscapePresented) {
            LandscapePlayerView(player: player)
        }
    }
}

private struct LandscapePlayerView: View {
    let player: AVPlayer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            PlayerView(
                player: player,
                showsPlaybackControls: true,
                onExitFullScreen: { dismiss() }
            )
            .ignoresSafeArea()
        }
        .statusBarHidden(true)
        .onAppear {
            OrientationController.requestLandscape()
            player.play()
        }
        .onDisappear {
            OrientationController.requestPortraitThenUnlock()
        }
    }
}

@MainActor
private enum OrientationController {
    private static let defaultMask: UIInterfaceOrientationMask = [.portrait, .landscapeLeft, .landscapeRight]

    static func requestLandscape() {
        AppDelegate.orientationLock = .landscape
        requestGeometry(.landscapeRight)
    }

    static func requestPortraitThenUnlock() {
        AppDelegate.orientationLock = defaultMask
        requestGeometry(.portrait)
    }

    private static func requestGeometry(_ orientations: UIInterfaceOrientationMask) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
        else { return }

        scene.windows.first(where: { $0.isKeyWindow })?.rootViewController?
            .setNeedsUpdateOfSupportedInterfaceOrientations()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientations)) { error in
            print("Orientation request failed: \(error.localizedDescription)")
        }
    }
}
