import Foundation
import TouchDeckCore

/// Whatever macOS shows in Control Center as now playing, from any app: a browser, Prime
/// Video, Telegram. Needs no permission.
///
/// macOS answers questions about it only to Apple's own programs, so the reading is done by
/// a short script in /usr/bin/osascript, once per gesture and never on a timer. Commands go
/// straight to MediaRemote.
struct SystemNowPlaying: MediaIntegration {
    let id = "system"
    let name = "Now playing"
    let bundleIDs: [String] = []
    let remote: MediaRemoteAPI

    var capabilities: MediaCapabilities { [.playPause, .skip, .readPosition, .seek] }

    func playPause() async throws { try send(.toggle) }
    func next() async throws { try send(.next) }
    func previous() async throws { try send(.previous) }
    func seek(to seconds: Double) async throws { remote.setElapsedTime(max(0, seconds)) }

    private func send(_ command: MediaRemoteAPI.Command) throws {
        guard remote.send(command) else { throw ActionProblem("macOS did not accept the media command.") }
    }

    func state() async throws -> MediaState? {
        let result = try await Tool.run("/usr/bin/osascript", ["-l", "JavaScript", "-e", Self.script], timeout: 2)
        guard result.status == 0, !result.timedOut else { throw ScriptProblem.failed(Int(result.status), result.output) }
        struct Answer: Decodable {
            var app: String?
            var name: String?
            var title: String?
            var position: Double?
            var duration: Double?
            var playing: Bool
        }
        guard let line = result.lastLine, let a = try? JSONDecoder().decode(Answer.self, from: Data(line.utf8)) else { return nil }
        // Helpers such as com.apple.WebKit.GPU play for Safari.
        let app = a.app == "com.apple.WebKit.GPU" ? "com.apple.Safari" : a.app
        return MediaState(bundleID: app, source: a.name ?? name, title: a.title ?? "", position: a.position, duration: a.duration, isPlaying: a.playing)
    }

    /// Prints one line of JSON, or nothing when nothing is playing.
    private static let script = """
    ObjC.import('Foundation');
    function run() {
      const bundle = $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/');
      bundle.load;
      const request = $.NSClassFromString('MRNowPlayingRequest');
      const item = request.localNowPlayingItem;
      if (!item || item.isNil()) { return ''; }
      const info = item.nowPlayingInfo;
      if (!info || info.isNil()) { return ''; }
      const read = key => { const v = info.valueForKey('kMRMediaRemoteNowPlayingInfo' + key); return v.isNil() ? null : v; };
      const number = key => { const v = read(key); return v === null ? null : Number(v.js); };
      const title = read('Title'), stamp = read('Timestamp'), rate = number('PlaybackRate');
      let playing = rate > 0, app = null, name = null;
      try { const flag = request.localIsPlaying; if (flag !== undefined) { playing = Boolean(flag); } } catch (e) {}
      try {
        const client = request.localNowPlayingPlayerPath.client;
        const parent = client.parentApplicationBundleIdentifier;
        app = parent && !parent.isNil() ? parent.js : client.bundleIdentifier.js;
        name = client.displayName.js;
      } catch (e) {}
      let position = number('ElapsedTime');
      if (position !== null && playing && stamp !== null) {
        position += Math.max(0, Date.now() / 1000 - stamp.timeIntervalSince1970) * (rate || 1);
      }
      return JSON.stringify({ app: app, name: name, title: title === null ? null : String(title.js), position: position, duration: number('Duration'), playing: playing });
    }
    """
}
