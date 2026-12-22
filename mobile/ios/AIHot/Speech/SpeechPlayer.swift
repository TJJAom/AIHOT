import AVFoundation
import MediaPlayer
import Observation
import UIKit

/// 用聽的：用系統語音把佇列一則一則唸出來。聲音在手機上合成，不連線。
/// 支援背景播放與鎖定畫面控制（Info.plist 的 UIBackgroundModes 有 audio），來電等中斷結束後自動續播，耳機拔掉會暫停。
@Observable
final class SpeechPlayer: NSObject, AVSpeechSynthesizerDelegate {
    enum State: Equatable { case idle, playing, paused }

    private(set) var state: State = .idle
    private(set) var queue: [SpeechItem] = []
    private(set) var queueTitle = ""
    /// 佇列來源（"deck"、"featured"、"item:<id>"、"report:<kind>-<key>"），畫面用來判斷播的是不是自己這一份。
    private(set) var source = ""
    private(set) var index = 0
    private(set) var chunkIndex = 0
    /// 目前這一小段唸到哪（0 到 1）。
    private(set) var chunkProgress = 0.0

    /// 語速（AVSpeechUtterance 的 rate）。播放中改語速，從目前這一小段重新唸。
    var rate: Double {
        didSet {
            UserDefaults.standard.set(rate, forKey: "speech.rate")
            if state == .playing { speakCurrentChunk() }
        }
    }

    @ObservationIgnored private var synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var utterance: AVSpeechUtterance?
    @ObservationIgnored private var voice: AVSpeechSynthesisVoice?
    @ObservationIgnored private var remoteCommandsReady = false
    @ObservationIgnored private var resumeAfterInterruption = false
    /// 聲音工作階段在這條佇列上啟用與關閉：這兩個呼叫可能等上一陣子，不放在主執行緒。
    @ObservationIgnored private let sessionQueue = DispatchQueue(label: "speech.session", qos: .userInitiated)
    @ObservationIgnored private var sessionActive = false
    /// 每次關掉工作階段就加一：啟用到一半被關掉的那一次，回來時不把它記成已啟用。
    @ObservationIgnored private var sessionEpoch = 0

    override init() {
        let saved = UserDefaults.standard.double(forKey: "speech.rate")
        rate = saved == 0 ? SpeechText.defaultRate : saved
        super.init()
        synthesizer.delegate = self
        let center = NotificationCenter.default
        _ = center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            self?.handleInterruption(note)
        }
        _ = center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            self?.handleRouteChange(note)
        }
    }

    // MARK: 狀態

    var isActive: Bool { state != .idle }
    var isPlaying: Bool { state == .playing }

    /// 正在唸（或暫停在）的那一則。
    var current: SpeechItem? {
        guard state != .idle, queue.indices.contains(index) else { return nil }
        return queue[index]
    }

    var currentID: String? { current?.id }

    /// 目前這一則的進度（0 到 1）。
    var itemProgress: Double {
        guard let item = current, !item.chunks.isEmpty else { return 0 }
        return min(1, (Double(chunkIndex) + chunkProgress) / Double(item.chunks.count))
    }

    /// 整份佇列的進度（0 到 1）。
    var queueProgress: Double {
        guard state != .idle, !queue.isEmpty else { return 0 }
        return min(1, (Double(index) + itemProgress) / Double(queue.count))
    }

    /// 目前用的語音品質，給設定頁顯示。
    var voiceQualityName: String {
        switch bestVoice()?.quality {
        case .premium: "高品質"
        case .enhanced: "優化"
        default: "標準"
        }
    }

    // MARK: 控制

    /// 開始播一份新的佇列（會取代正在播的那一份）。
    func play(_ items: [SpeechItem], title: String, source: String, startAt: Int = 0) {
        let items = items.filter { !$0.chunks.isEmpty }
        guard !items.isEmpty else { return }
        stopSpeaking()
        voice = nil
        queue = items
        queueTitle = title
        self.source = source
        index = min(max(0, startAt), items.count - 1)
        chunkIndex = 0
        chunkProgress = 0
        setupRemoteCommands()
        setRemoteCommands(enabled: true)
        state = .playing
        speakCurrentChunk()
    }

    func toggle() {
        switch state {
        case .playing: pause()
        case .paused: resume()
        case .idle: break
        }
    }

    func pause() {
        guard state == .playing else { return }
        synthesizer.pauseSpeaking(at: .immediate)
        state = .paused
        updateNowPlaying()
    }

    func resume() {
        guard state == .paused else { return }
        state = .playing
        if synthesizer.isPaused, let paused = utterance {
            updateNowPlaying()
            activateSession { [weak self] in
                guard let self, self.utterance === paused, self.state == .playing else { return }
                self.synthesizer.continueSpeaking()
            }
        } else {
            speakCurrentChunk()
        }
    }

    func next() {
        guard state != .idle else { return }
        if index + 1 < queue.count { jump(to: index + 1) } else { stop() }
    }

    /// 已經唸了一段就回到這一則開頭，否則回上一則。
    func previous() {
        guard state != .idle else { return }
        jump(to: chunkIndex > 0 || index == 0 ? index : index - 1)
    }

    func jump(to newIndex: Int) {
        guard state != .idle, queue.indices.contains(newIndex) else { return }
        index = newIndex
        chunkIndex = 0
        chunkProgress = 0
        state = .playing
        speakCurrentChunk()
    }

    func jump(toID id: String) {
        if let i = queue.firstIndex(where: { $0.id == id }) { jump(to: i) }
    }

    func stop() {
        stopSpeaking()
        state = .idle
        queue = []
        queueTitle = ""
        source = ""
        index = 0
        chunkIndex = 0
        chunkProgress = 0
        setRemoteCommands(enabled: false)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        sessionActive = false
        sessionEpoch += 1
        sessionQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    #if DEBUG
    /// 截圖驗收用：載入一份暫停中的佇列，不發出聲音。
    func debugLoad(_ items: [SpeechItem], title: String, at position: Int) {
        queue = items
        queueTitle = title
        source = "debug"
        index = min(max(0, position), max(0, items.count - 1))
        chunkIndex = 1
        chunkProgress = 0.5
        state = items.isEmpty ? .idle : .paused
    }
    #endif

    // MARK: 語音引擎

    private func speakCurrentChunk() {
        guard queue.indices.contains(index) else { stop(); return }
        let item = queue[index]
        guard item.chunks.indices.contains(chunkIndex) else { stop(); return }
        stopSpeaking()
        let next = AVSpeechUtterance(string: item.chunks[chunkIndex])
        next.voice = bestVoice()
        next.rate = Float(rate)
        // 一則唸完停久一點，聽得出換了下一則。
        next.postUtteranceDelay = chunkIndex == item.chunks.count - 1 ? 0.45 : 0.08
        utterance = next
        chunkProgress = 0
        updateNowPlaying()
        activateSession { [weak self] in
            // 等工作階段好了才開口；這中間使用者可能已經按了暫停、換一則或停止。
            guard let self, self.utterance === next, self.state == .playing else { return }
            self.synthesizer.speak(next)
        }
        debugLog("speak item \(index + 1)/\(queue.count) chunk \(chunkIndex + 1)/\(item.chunks.count)")
    }

    /// 一小段唸完：接下一段；這一則唸完換下一則；全部唸完就收掉。
    private func advance() {
        guard state == .playing, queue.indices.contains(index) else { return }
        if chunkIndex + 1 < queue[index].chunks.count {
            chunkIndex += 1
            speakCurrentChunk()
        } else if index + 1 < queue.count {
            index += 1
            chunkIndex = 0
            speakCurrentChunk()
        } else {
            debugLog("finished all \(queue.count) items")
            stop()
        }
    }

    /// 只在 Debug 建置輸出：模擬器驗收時用來確認語音引擎真的一段一段往下唸。
    private func debugLog(_ message: String) {
        #if DEBUG
        print("[speech] \(message)")
        #endif
    }

    private func stopSpeaking() {
        utterance = nil
        if synthesizer.isPaused {
            // 暫停中直接 stop，有些系統版本下一句會唸不出來；換一個新的合成器最穩。
            synthesizer.delegate = nil
            synthesizer.stopSpeaking(at: .immediate)
            synthesizer = AVSpeechSynthesizer()
            synthesizer.delegate = self
        } else if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    /// 使用者在系統設定下載過「優化」或「高品質」的台灣中文語音就用最好的那個，沒有就用系統預設的語音（美佳）。
    /// 不能只比品質：系統另外附的 Eloquence 合成音（Eddy、Flo…）也標成 zh-TW、品質同樣是標準，聽起來像機器人。
    private func bestVoice() -> AVSpeechSynthesisVoice? {
        if let voice { return voice }
        let downloaded = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "zh-TW" && $0.quality != .default }
            .max { $0.quality.rawValue < $1.quality.rawValue }
        let best = downloaded ?? AVSpeechSynthesisVoice(language: "zh-TW")
        voice = best
        debugLog("voice \(best?.identifier ?? "none") quality \(best?.quality.rawValue ?? 0)")
        return best
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            guard let self, utterance === self.utterance else { return }
            self.utterance = nil
            self.advance()
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let length = (utterance.speechString as NSString).length
        guard length > 0 else { return }
        let progress = min(1, Double(characterRange.location + characterRange.length) / Double(length))
        DispatchQueue.main.async { [weak self] in
            guard let self, utterance === self.utterance else { return }
            self.chunkProgress = progress
        }
    }

    // MARK: 音訊工作階段

    /// 啟用聲音工作階段，好了之後回主執行緒做 `then`。已經啟用就直接做。
    private func activateSession(then: @escaping () -> Void) {
        if sessionActive {
            then()
            return
        }
        let epoch = sessionEpoch
        sessionQueue.async { [weak self] in
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .spokenAudio, options: [])
            try? session.setActive(true)
            DispatchQueue.main.async { [weak self] in
                if let self, self.sessionEpoch == epoch { self.sessionActive = true }
                then()
            }
        }
    }

    /// 來電、鬧鐘等中斷：開始時暫停；結束時若系統說可以續播就接著唸。
    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if type == .began {
                // 系統已經把工作階段停掉，續播之前要重新啟用。
                self.sessionActive = false
                self.sessionEpoch += 1
                if self.state == .playing {
                    self.resumeAfterInterruption = true
                    self.pause()
                }
            } else {
                if self.resumeAfterInterruption, shouldResume { self.resume() }
                self.resumeAfterInterruption = false
            }
        }
    }

    /// 耳機拔掉或藍牙斷線：暫停，不要改用喇叭外放。
    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
        DispatchQueue.main.async { [weak self] in self?.pause() }
    }

    // MARK: 鎖定畫面與耳機線控

    private func setupRemoteCommands() {
        guard !remoteCommandsReady else { return }
        remoteCommandsReady = true
        let center = MPRemoteCommandCenter.shared()
        on(center.playCommand) { $0.resume() }
        on(center.pauseCommand) { $0.pause() }
        on(center.togglePlayPauseCommand) { $0.toggle() }
        on(center.nextTrackCommand) { $0.next() }
        on(center.previousTrackCommand) { $0.previous() }
    }

    private func on(_ command: MPRemoteCommand, _ action: @escaping (SpeechPlayer) -> Void) {
        _ = command.addTarget { [weak self] _ in
            guard let self, self.isActive else { return .noActionableNowPlayingItem }
            DispatchQueue.main.async { action(self) }
            return .success
        }
    }

    /// 沒在播的時候停用：耳機的播放鍵留給其他 App。
    private func setRemoteCommands(enabled: Bool) {
        let center = MPRemoteCommandCenter.shared()
        for command in [center.playCommand, center.pauseCommand, center.togglePlayPauseCommand,
                        center.nextTrackCommand, center.previousTrackCommand] {
            command.isEnabled = enabled
        }
    }

    private func updateNowPlaying() {
        guard let item = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: item.title,
            MPMediaItemPropertyArtist: item.subtitle,
            MPMediaItemPropertyAlbumTitle: queueTitle.isEmpty ? AppCopy.siteName : "\(AppCopy.name) · \(queueTitle)",
            MPNowPlayingInfoPropertyPlaybackRate: state == .playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: index,
            MPNowPlayingInfoPropertyPlaybackQueueCount: queue.count,
        ]
        if let artwork = Self.artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// 鎖定畫面上的封面：用預設圖示的預覽圖。
    private static let artwork: MPMediaItemArtwork? = {
        guard let image = UIImage(named: AppCopy.artwork) else { return nil }
        return MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }()
}
