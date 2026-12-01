import MediaPlayer
import UIKit

/// AirPods stem presses. iOS sends them to whichever app is "Now Playing": a triple press
/// is "previous track" and a double press is "next track". While Superior Mode runs, EDITH
/// claims Now Playing with her silent keep-alive, so those presses reach her.
enum StemControl {
    private static var targets: [Any] = []

    static func enable(onTriple: @escaping () -> Void, onDouble: @escaping () -> Void) {
        disable()
        let center = MPRemoteCommandCenter.shared()
        center.previousTrackCommand.isEnabled = true
        targets.append(center.previousTrackCommand.addTarget { _ in
            DispatchQueue.main.async { onTriple() }
            return .success
        })
        center.nextTrackCommand.isEnabled = true
        targets.append(center.nextTrackCommand.addTarget { _ in
            DispatchQueue.main.async { onDouble() }
            return .success
        })
        // A single press must not stop EDITH's silent keep-alive.
        for command in [center.playCommand, center.pauseCommand, center.togglePlayPauseCommand] {
            command.isEnabled = true
            targets.append(command.addTarget { _ in .success })
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "EDITH",
            MPMediaItemPropertyArtist: "Superior Mode",
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyIsLiveStream: true,
        ]
        UIApplication.shared.beginReceivingRemoteControlEvents()
    }

    static func disable() {
        let center = MPRemoteCommandCenter.shared()
        for command in [center.previousTrackCommand, center.nextTrackCommand, center.playCommand,
                        center.pauseCommand, center.togglePlayPauseCommand] {
            command.removeTarget(nil)
        }
        targets.removeAll()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
