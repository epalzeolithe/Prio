import AVFoundation
import Speech

/// Dictée vocale de la saisie rapide (français), sur l'appareil quand c'est possible.
@MainActor
final class Dictation: ObservableObject {
    @Published private(set) var isRecording = false

    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "fr-FR"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var session = 0        // ignore les résultats arrivant après l'arrêt
    private var starting = false

    /// `onText` reçoit la transcription complète à chaque progression ; `onError` un message à afficher.
    func start(onText: @escaping @MainActor (String) -> Void, onError: @escaping @MainActor (String) -> Void) async {
        guard !isRecording, !starting else { return }
        starting = true; defer { starting = false }
        guard await Self.speechAllowed(), await AVAudioApplication.requestRecordPermission() else {
            return onError("Autorisez le micro et la reconnaissance vocale pour Prio dans les réglages du système.")
        }
        guard let recognizer, recognizer.isAvailable else { return onError("La dictée est indisponible pour le moment.") }

        do {
            #if os(iOS)
            try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
            #endif
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = false
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                stop(); return onError("Aucun micro disponible.")
            }
            Self.installTap(on: input, format: format, feeding: request)
            engine.prepare()
            try engine.start()

            self.request = request
            isRecording = true
            session += 1
            let current = session
            task = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let ended = error != nil || result?.isFinal == true
                Task { @MainActor in
                    guard let self, self.session == current else { return }
                    if let text, !text.isEmpty { onText(text) }
                    if ended { self.stop() }
                }
            }
        } catch {
            stop()
            onError("Impossible de démarrer la dictée : \(error.localizedDescription)")
        }
    }

    func stop() {
        session += 1
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio(); task?.cancel()
        request = nil; task = nil
        isRecording = false
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    // Hors de l'acteur principal : ces rappels arrivent sur d'autres fils.
    private nonisolated static func speechAllowed() async -> Bool {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }
    private nonisolated static func installTap(on node: AVAudioInputNode, format: AVAudioFormat, feeding request: SFSpeechAudioBufferRecognitionRequest) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
    }
}
