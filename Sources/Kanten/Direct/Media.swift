import Foundation

/// Asks what is playing and scrubs. Goes through a small helper in /usr/bin/perl (see helper/media.m).
final class Media {
    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var waiting: [(number: Int, answer: (NowPlaying?) -> Void)] = []
    private var counter = 0
    private let library = Bundle.main.bundlePath + "/Contents/Frameworks/libmedia.dylib"

    static var nothingPlaying: String { tr("Nothing is playing", "Gerade läuft nichts") }
    /// macOS itself does the scrubbing here, so there is no need to press arrow keys.
    let canPressArrowKeys = false
    var arrowKeyHint: String { Media.nothingPlaying }
    func pressArrowKey(forward: Bool) {}

    /// Starts the helper unless it is already running.
    func prepare() {
        guard process?.isRunning != true else { return }
        let p = Process(), stdin = Pipe(), stdout = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-MDynaLoader", "-e", """
            my $h = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
            my $s = DynaLoader::dl_find_symbol($h, 'kanten_media') or die 'function missing';
            DynaLoader::dl_install_xsub('main::run', $s); &main::run();
            """, library]
        p.standardInput = stdin
        p.standardOutput = stdout
        p.standardError = FileHandle.nullDevice
        stdout.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            if data.isEmpty { h.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.receive(data) }
        }
        p.terminationHandler = { [weak self] ended in
            DispatchQueue.main.async { self?.died(ended) }
        }
        // If the helper dies, writing should return an error instead of ending the app.
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        buffer = Data()
        guard (try? p.run()) != nil else { return }
        process = p
        input = stdin.fileHandleForWriting
    }

    func query(_ answer: @escaping (NowPlaying?) -> Void) {
        prepare()
        counter += 1
        let number = counter
        waiting.append((number, answer))
        write("info\n")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            // No answer: the helper hangs. Restart it instead of waiting silently.
            guard let self, let i = waiting.firstIndex(where: { $0.number == number }) else { return }
            if let process { process.terminate() } else { waiting.remove(at: i).answer(nil) }
        }
    }

    func seek(to seconds: Double) { write(String(format: "seek %.3f\n", locale: Locale(identifier: "en_US_POSIX"), seconds)) }

    func send(_ command: MediaCommand) -> Bool {
        prepare()
        write("command \([.playPause: 2, .nextTrack: 4, .previousTrack: 5][command]!)\n")
        return true
    }

    func finish() { try? input?.close(); input = nil }

    private func write(_ text: String) { try? input?.write(contentsOf: Data(text.utf8)) }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of: 10) {
            let line = buffer[buffer.startIndex..<end]
            buffer = Data(buffer[buffer.index(after: end)...])
            if !waiting.isEmpty { waiting.removeFirst().answer(try? JSONDecoder().decode(NowPlaying.self, from: line)) }
        }
    }

    private func died(_ p: Process) {
        guard p === process else { return }
        process = nil; input = nil
        let open = waiting
        waiting = []
        open.forEach { $0.answer(nil) }
    }
}
