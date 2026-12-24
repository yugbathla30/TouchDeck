import Foundation

/// Video and audio on the page in front, through each browser's "Allow JavaScript from
/// Apple Events" setting. The page is asked only for its player: nothing else is read,
/// and nothing is kept.
struct BrowserIntegration: MediaIntegration {
    enum Family: Sendable { case safari, chromium }

    let id: String
    let name: String
    let family: Family
    let runner: ScriptRunner

    var bundleIDs: [String] { [id] }
    var capabilities: MediaCapabilities { [.playPause, .readPosition, .seek, .speed] }

    /// Where the person switches the setting on.
    var settingPath: String {
        family == .safari ? "Safari, Settings, Developer, “Allow JavaScript from Apple Events”"
            : "\(name), View, Developer, “Allow JavaScript from Apple Events”"
    }

    func state() async throws -> MediaState? { try await run("") }
    func seek(to seconds: Double) async throws { try await run("m.currentTime = Math.min(\(Self.number(seconds)), limit);") }
    func playPause() async throws { try await run("if (m.paused) { m.play(); } else { m.pause(); }") }
    func setSpeed(_ speed: Double) async throws { try await run("m.playbackRate = \(Self.number(speed));") }

    /// Never a comma, whatever the region.
    private static func number(_ value: Double) -> String { String(max(0, value.isFinite ? value : 0)) }

    @discardableResult private func run(_ change: String) async throws -> MediaState? {
        try await runner.call("tdrun", [.text(Self.page(change))], in: source, app: id).text.flatMap(parse)
    }

    private struct Answer: Decodable {
        var title: String
        var position: Double
        var duration: Double?
        var playing: Bool
        var speed: Double
        var movable: Bool
    }

    private func parse(_ text: String) -> MediaState? {
        var data = Data(text.utf8)
        // Arc wraps a text answer in a second layer of quotes.
        if let inner = try? JSONDecoder().decode(String.self, from: data) { data = Data(inner.utf8) }
        guard let a = try? JSONDecoder().decode(Answer.self, from: data) else { return nil }
        return MediaState(bundleID: id, source: name, title: a.title, position: a.position, duration: a.duration,
                          isPlaying: a.playing, speed: a.speed, canSeek: a.movable)
    }

    /// Asks the front tab of each window, front window first, and stops at the first one that
    /// has a player. Reading and changing therefore always reach the same page.
    private var source: String {
        let ask = family == .safari ? "do JavaScript theCode in current tab of window i" : "execute active tab of window i javascript theCode"
        return """
        on tdrun(theCode)
            if application id "\(id)" is not running then error number -600
            tell application id "\(id)"
                with timeout of 2 seconds
                    set n to count of windows
                    if n > 8 then set n to 8
                    repeat with i from 1 to n
                        try
                            set theAnswer to \(ask)
                            if theAnswer is not missing value and theAnswer is not "" then return theAnswer
                        on error theMessage number theNumber
                            if theNumber is in {8, 12, -1743, -1712} then error theMessage number theNumber
                        end try
                    end repeat
                end timeout
            end tell
            return ""
        end tdrun
        """
    }

    /// Finds the player people mean. Playing and audible count the same, then size decides, so a
    /// silent preview or advert never beats the video that was paused. Answers with an empty
    /// text when the page has none, and then the next window is asked.
    private static func page(_ change: String) -> String {
        """
        (function () {
          var list = Array.from(document.querySelectorAll('video, audio'));
          if (!list.length) {
            var all = document.querySelectorAll('*');
            for (var i = 0; i < all.length && i < 20000; i++) {
              var inside = all[i].shadowRoot;
              if (!inside && all[i].tagName === 'IFRAME') { try { inside = all[i].contentDocument; } catch (e) {} }
              if (inside) { list = list.concat(Array.from(inside.querySelectorAll('video, audio'))); }
            }
          }
          var m = null, best = -1;
          list.forEach(function (x) {
            if (!(x.readyState > 0)) { return; }
            var r = x.getBoundingClientRect();
            var score = r.width * r.height + (x.paused || x.ended ? 0 : 1e8) + (x.muted || x.volume === 0 ? 0 : 1e8);
            if (score > best) { best = score; m = x; }
          });
          if (!m) { return ''; }
          var end = m.seekable.length ? m.seekable.end(m.seekable.length - 1) : 0;
          var limit = isFinite(m.duration) ? m.duration : end;
          \(change)
          var known = navigator.mediaSession && navigator.mediaSession.metadata;
          return JSON.stringify({
            title: (known && known.title) || document.title || '',
            position: m.currentTime || 0,
            duration: isFinite(m.duration) && m.duration > 0 ? m.duration : null,
            playing: !m.paused && !m.ended,
            speed: m.playbackRate || 1,
            movable: limit > 0 && !/(^|\\.)netflix\\.com$/.test(location.hostname)
          });
        })()
        """
    }
}
