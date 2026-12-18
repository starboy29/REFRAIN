import Foundation

/// Reads whatever macOS itself calls "now playing", which covers browsers.
/// Only Apple's own tools get an answer since macOS 15.4, so this goes through osascript.
enum SystemPlayer {
    private static let load = """
    const b = $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/'); b.load;
    """

    private static let readScript = load + """

    function run() {
      try {
        const R = $.NSClassFromString('MRNowPlayingRequest');
        const info = R.localNowPlayingItem.nowPlayingInfo;
        const raw = k => info.valueForKey('kMRMediaRemoteNowPlayingInfo' + k);
        const get = (k, d) => { const v = raw(k); return v && v.js !== undefined ? v.js : d; };
        const rate = Number(get('PlaybackRate', 0));
        let at = Number(get('ElapsedTime', 0));
        if (rate > 0) {
          try {
            const then = Number(raw('Timestamp').timeIntervalSince1970);
            if (then > 0) at += (Date.now() / 1000 - then) * rate;
          } catch (e) {}
        }
        const client = R.localNowPlayingPlayerPath.client;
        const text = v => v && v.js !== undefined ? String(v.js) : '';
        let bundle = '';
        try { bundle = text(client.parentApplicationBundleIdentifier); } catch (e) {}
        if (!bundle) bundle = text(client.bundleIdentifier);
        return [rate > 0 ? 'playing' : 'paused', get('Title', ''), get('Artist', ''), get('Album', ''),
                Math.round(Number(get('Duration', 0)) * 1000), Math.round(at * 1000), '',
                bundle, text(client.displayName)].join(String.fromCharCode(31));
      } catch (e) { return 'none'; }
    }
    """

    private static let artworkScript = load + """

    function run() {
      try {
        const info = $.NSClassFromString('MRNowPlayingRequest').localNowPlayingItem.nowPlayingInfo;
        return info.valueForKey('kMRMediaRemoteNowPlayingInfoArtworkData').base64EncodedStringWithOptions(0).js;
      } catch (e) { return ''; }
    }
    """

    private static func run(_ script: String) async -> String? {
        guard let data = await runTool("/usr/bin/osascript", ["-l", "JavaScript", "-e", script]) else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
    }

    static func read() async -> (snapshot: PlayerSnapshot, bundle: String, name: String)? {
        guard let output = await run(readScript), let snapshot = PlayerSnapshot(scriptOutput: output) else { return nil }
        let parts = output.components(separatedBy: "\u{1F}")
        guard parts.count >= 9 else { return nil }
        return (snapshot, parts[7], parts[8].isEmpty ? "Browser" : parts[8])
    }

    static func artwork() async -> Data? {
        guard let text = await run(artworkScript) else { return nil }
        return Data(base64Encoded: text, options: .ignoreUnknownCharacters)
    }

    /// 2 is play or pause, 4 is next, 5 is previous.
    static func send(_ command: Int) async {
        _ = await run(load + "\nObjC.bindFunction('MRMediaRemoteSendCommand', ['bool', ['unsigned int', 'id']]);\n$.MRMediaRemoteSendCommand(\(command), $());")
    }

    static func seek(to seconds: Double) async {
        guard seconds.isFinite, seconds >= 0 else { return }
        _ = await run(load + "\nObjC.bindFunction('MRMediaRemoteSetElapsedTime', ['void', ['double']]);\n$.MRMediaRemoteSetElapsedTime(\(Int(seconds)));")
    }
}

/// Video titles look like "Artist - Song (Official Video)". Lyrics need just the song.
enum TitleCleaner {
    static func clean(title: String, artist: String, split: Bool) -> (title: String, artist: String) {
        var song = title.replacingOccurrences(of: #"\s*[\(\[\{][^\)\]\}]*[\)\]\}]"#, with: "", options: .regularExpression)
        song = song.components(separatedBy: " | ").first ?? song
        var singer = artist
            .replacingOccurrences(of: " - Topic", with: "")
            .replacingOccurrences(of: #"\s*VEVO$"#, with: "", options: [.regularExpression, .caseInsensitive])
        if split, let dash = song.range(of: #"\s+[-–—]\s+"#, options: .regularExpression) {
            singer = String(song[..<dash.lowerBound])
            song = String(song[dash.upperBound...])
        }
        song = song.replacingOccurrences(of: #"\s+(official|lyric|lyrics|full)\s+(music\s+)?(video|audio|song).*$"#, with: "",
                                         options: [.regularExpression, .caseInsensitive])
        let trimmed = song.trimmingCharacters(in: .whitespaces)
        return (trimmed.isEmpty ? title : trimmed, singer.trimmingCharacters(in: .whitespaces))
    }
}
