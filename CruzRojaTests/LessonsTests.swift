import Foundation
import Testing
@testable import CruzRoja

// Test-only payloads; the app contains no lesson content or video catalog.
private let fixtureData = try! JSONSerialization.data(withJSONObject:
    ["cardiac_arrest", "choking", "bleeding", "burn"].enumerated().map { index, guideID in
        ["id": String(format: "00000000-0000-4000-8000-%012d", index + 1),
         "title": "Título del servidor", "position": index,
         "guide_id": guideID, "description": NSNull(), "duration_seconds": NSNull(),
         "video_url": "https://www.youtube.com/watch?v=7SBBka5fwW8",
         "publisher": "Editor de prueba \(index)",
         "steps": ["Paso del servidor B", "Paso del servidor A"]] as [String: Any]
    })
private let fixtures = try! JSONDecoder().decode([Lesson].self, from: fixtureData)

private actor RetryService: LessonsServicing {
    var attempts = 0
    func fetchLessons() async throws -> [Lesson] {
        attempts += 1
        if attempts == 1 { throw APIError.offline }
        return fixtures
    }
}

private struct EmptyService: LessonsServicing {
    func fetchLessons() async throws -> [Lesson] { [] }
}

@MainActor
private final class FakeVideoPlayer: LessonVideoPlayback {
    var pauses = 0
    var stops = 0
    var onPlayback: (@MainActor () -> Void)?

    func pause() { pauses += 1 }
    func stop() { stops += 1 }
    func monitorPlayback(onPlayback: @escaping @MainActor () -> Void) async {
        self.onPlayback = onPlayback
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }
}

@MainActor
private final class TrackingSpeech: SpeechSynthesizing {
    var isSpeaking = false
    var isMuted = false
    var stops = 0
    func speak(_ text: String) { isSpeaking = true }
    func stop() { isSpeaking = false; stops += 1 }
}

// Answers every request with the fixtures, or 404 for the host missing.test
private final class LessonsProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let code = request.url!.host == "missing.test" ? 404 : 200
        let body = code == 404 ? Data("{}".utf8) : fixtureData
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private actor RecordingProgressService: LessonProgressServicing {
    var server: Set<UUID> = []
    var sent: [[UUID]] = []
    var removed: [UUID] = []
    var fails = false

    func setServer(_ ids: Set<UUID>) { server = ids }
    func setFails(_ value: Bool) { fails = value }

    func complete(_ lessonIDs: [UUID]) async throws -> Set<UUID> {
        if fails { throw APIError.offline }
        sent.append(lessonIDs)
        server.formUnion(lessonIDs)
        return server
    }

    func uncomplete(_ lessonID: UUID) async throws {
        if fails { throw APIError.offline }
        removed.append(lessonID)
        server.remove(lessonID)
    }
}

// Waits for something that depends on a timer, up to 2 seconds
@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
struct LessonsTests {
    @Test("Las lecciones del servidor conservan su UUID y un 404 no se convierte en catálogo vacío")
    func lessonsComeFromTheAPI() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LessonsProtocol.self]
        let session = URLSession(configuration: configuration)
        let service = LessonsAPIService(client: APIClient(baseURL: URL(string: "https://lessons.test")!, session: session))
        let first = try await service.fetchLessons()[0]
        let again = try await service.fetchLessons()[0]
        #expect(first.id == again.id && first.id == fixtures[0].id)
        #expect(first.title == "Título del servidor" && first.summary == nil && first.duration == nil)
        #expect(first.steps == ["Paso del servidor B", "Paso del servidor A"] && first.publisher == "Editor de prueba 0")

        let missing = LessonsAPIService(client: APIClient(baseURL: URL(string: "https://missing.test")!, session: session))
        await #expect(throws: APIError.invalidResponse) {
            _ = try await missing.fetchLessons()
        }
    }

    @Test("Una lección se decodifica con los datos de la base y nunca inventa un UUID")
    func lessonDecoding() throws {
        let decoder = JSONDecoder()
        for sample in fixtures {
            let data = try JSONSerialization.data(withJSONObject: [
                "id": sample.id.uuidString, "title": "Otro título", "position": 7,
                "guide_id": sample.guideID!, "duration_seconds": 65,
                "steps": ["Una edición desde la base"], "publisher": "Un editor nuevo"
            ])
            let decoded = try decoder.decode(Lesson.self, from: data)
            #expect(decoded.steps == ["Una edición desde la base"] && decoded.id == sample.id
                    && decoded.publisher == "Un editor nuevo")
            #expect(decoded.duration == "1:05" && decoded.video == nil)
        }
        let unknown = try decoder.decode(Lesson.self, from: Data("""
        {"id":"00000000-0000-4000-8000-000000000099","title":"RCP","position":0,"guide_id":null,"publisher":null,"steps":[]}
        """.utf8))
        #expect(unknown.steps.isEmpty && unknown.video == nil && unknown.publisher == nil)
        #expect(throws: (any Error).self) {
            _ = try decoder.decode(Lesson.self, from: Data("{\"title\":\"Sin ID\",\"position\":0}".utf8))
        }
    }

    @Test("Solo se aceptan enlaces https de YouTube con un id válido",
          arguments: ["http://www.youtube.com/watch?v=7SBBka5fwW8", "https://youtube.com.evil.test/watch?v=7SBBka5fwW8",
                      "https://user@youtube.com/watch?v=7SBBka5fwW8", "javascript:alert(1)",
                      "https://youtube.com/watch?v=bad", "https://youtube.com/watch?v=7SBBka5fwW8&v=cECkv6xUuTY",
                      "https://youtube.com:444/watch?v=7SBBka5fwW8"])
    func invalidVideoLinks(link: String) {
        #expect(YouTubeVideo(link) == nil)
    }

    @Test("Un enlace corto de YouTube da el id del video")
    func shortVideoLink() {
        #expect(YouTubeVideo("https://youtu.be/7SBBka5fwW8")?.id == "7SBBka5fwW8")
    }

    @Test("El reproductor pausa la voz, reintenta y marca el video como no disponible si no carga")
    func playerLifecycle() async throws {
        let speech = TrackingSpeech()
        let lesson = LessonViewModel(lesson: fixtures[0], speech: speech)
        var players: [FakeVideoPlayer] = []
        let player = LessonPlayerViewModel(lesson: lesson, loadingTimeout: .milliseconds(30)) {
            let player = FakeVideoPlayer()
            players.append(player)
            return player
        }
        player.appear()
        #expect(player.isVisible && player.isLoading && !player.isUnavailable)
        let firstRevision = player.revision
        player.didLoad(revision: firstRevision)
        #expect(!player.isLoading && !player.isUnavailable)
        player.toggleSpeech()
        #expect(speech.isSpeaking && players.last!.pauses == 1)
        await waitUntil { players.last!.onPlayback != nil }
        #expect(players.last!.onPlayback != nil)
        players.last!.onPlayback?()
        #expect(!speech.isSpeaking) // native playback interrupts speech
        try await Task.sleep(for: .milliseconds(45))
        #expect(!player.isUnavailable) // successful load cancels the timeout
        player.toggleSpeech()
        player.scenePhaseChanged(isActive: false)
        #expect(!speech.isSpeaking && players.last!.pauses == 3)
        player.toggleSpeech()
        player.openInYouTube()
        #expect(!speech.isSpeaking && players.last!.pauses == 5)

        let oldPlayer = players.last!
        player.didFail(revision: firstRevision)
        #expect(player.isUnavailable && !player.isLoading)
        player.retry()
        #expect(oldPlayer.stops == 1 && players.count == 3) // initial, appear, retry
        #expect(player.isLoading && !player.isUnavailable)
        player.didLoad(revision: firstRevision)
        player.toggleSpeech()
        oldPlayer.onPlayback?()
        #expect(player.isLoading && speech.isSpeaking) // late callbacks cannot change the new session
        player.toggleSpeech()
        await waitUntil { player.isUnavailable }
        #expect(player.isUnavailable && !player.isLoading) // unavailable fallback
        let activePlayer = players.last!
        player.toggleSpeech()
        player.disappear()
        #expect(!player.isVisible && activePlayer.stops == 1 && !speech.isSpeaking)
        player.didLoad(revision: player.revision)
        #expect(player.isUnavailable) // hidden player cannot update presentation
    }

    @Test("Un catálogo vacío se muestra sin error")
    func emptyCatalog() async {
        let empty = LearnViewModel(service: EmptyService())
        await empty.load()
        #expect(empty.hasLoaded && empty.lessons.isEmpty && empty.errorMessage == nil)
    }

    @Test("Cada guía de emergencia se relaciona con su lección por el guide_id")
    func guidesMatchLessons() async {
        let learn = LearnViewModel(service: RetryService())
        await learn.load()
        await learn.load()
        let assistant = KeywordFirstAidAssistant(delay: .zero)
        let phrases = ["no respira", "atragantando", "sangra", "quemó"]
        for (phrase, expected) in zip(phrases, ["cardiac_arrest", "choking", "bleeding", "burn"]) {
            #expect(assistant.search(phrase).guide?.id == expected)
            #expect(learn.lessons.first { $0.guideID == expected }?.id == fixtures.first { $0.guideID == expected }?.id)
        }
        for phrase in ["convulsiones", "desmayó", "hola"] {
            let guideID = assistant.search(phrase).guide?.id ?? ""
            #expect(learn.lessons.first { $0.guideID == guideID } == nil)
        }
    }

    @Test("La guía por voz sigue funcionando si falla el video y se calla al detenerla")
    func voiceGuidanceIsIndependent() async {
        let assistant = KeywordFirstAidAssistant(delay: .zero)
        let speech = SilentSpeech()
        let emergency = FirstAidViewModel(assistant: assistant, speech: speech, dictation: SilentDictation(), lessonsService: RetryService())
        await emergency.lessons.load()
        await emergency.send("sangra")
        #expect(emergency.messages.count == 2 && !speech.spoken.isEmpty)
        #expect(emergency.lessons.errorMessage != nil) // text/voice survives video backend failure
        emergency.stop()
        let count = speech.spoken.count
        await emergency.send("sangra")
        #expect(speech.spoken.count == count) // a late answer cannot speak over video
        let guide = GuideViewModel(guide: FirstAidGuide.bundled[0], speech: speech, lessonsService: EmptyService())
        guide.stop()
        await guide.runStep()
        #expect(speech.spoken.count == count)
    }

    @Test("Las guías del servidor se guardan en caché y nunca dejan a la app sin guías")
    func guidesCache() throws {
        let guidesJSON = Data("""
        [{"id":"allergy","title":"Alergia","icon":"allergens","keywords":["alerg"],"position":0,
          "steps":[{"title":"Llama","instruction":"Pide ayuda.","icon":"phone.fill","seconds":null,"rate":null},
                   {"title":"Comprime","instruction":"Fuerte.","icon":"heart","seconds":18,"rate":110}]}]
        """.utf8)
        let served = try JSONDecoder().decode([FirstAidGuide].self, from: guidesJSON)
        #expect(served[0].steps[1].rate == 110 && served[0].steps[0].seconds == nil)
        let cacheFolder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: cacheFolder) }
        let guideCache = GuideCache(directory: cacheFolder)
        #expect(guideCache.load() == FirstAidGuide.bundled) // nothing cached yet
        guideCache.save([])
        #expect(guideCache.load() == FirstAidGuide.bundled) // an empty answer is ignored
        guideCache.save(served)
        #expect(guideCache.load().map(\.id) == ["allergy"])
        let cachedAssistant = KeywordFirstAidAssistant(delay: .zero, guides: { guideCache.load() })
        #expect(cachedAssistant.search("tiene una alergia").guide?.id == "allergy")
        #expect(cachedAssistant.search("sangra").guide == nil) // only the server's guides are searched
    }

    @Test("El progreso se guarda primero en el teléfono y se sincroniza solo con sesión iniciada")
    func progressIsLocalFirst() async {
        let suite = "lesson-progress-checks-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LessonProgressStore(defaults: defaults)
        let remote = RecordingProgressService()
        var signedIn = false
        let progress = LessonProgress(service: remote, store: store, isSignedIn: { signedIn })
        await progress.toggle(fixtures[0])
        #expect(progress.isCompleted(fixtures[0]) && store.completed == [fixtures[0].id])
        #expect(await remote.sent.isEmpty) // signed out: nothing leaves the device
        await progress.toggle(fixtures[1])
        await progress.toggle(fixtures[1]) // undone while signed out
        #expect(store.completed == [fixtures[0].id] && store.pendingRemovals == [fixtures[1].id])

        signedIn = true
        await remote.setServer([fixtures[1].id, fixtures[2].id]) // completed on another phone
        await progress.sync()
        #expect(await remote.removed == [fixtures[1].id]) // the local undo reaches the server
        #expect(await remote.sent == [[fixtures[0].id]])
        #expect(progress.completed == [fixtures[0].id, fixtures[2].id] && store.completed == progress.completed)
        #expect(store.pendingRemovals.isEmpty && progress.completedCount(in: fixtures) == 2)

        await remote.setFails(true)
        await progress.toggle(fixtures[3])
        #expect(progress.isCompleted(fixtures[3]) && store.completed.contains(fixtures[3].id)) // offline keeps the tap
        await remote.setFails(false)
        let learn = LearnViewModel(service: RetryService(), progress: progress)
        await learn.load()
        await learn.load()
        #expect(await remote.server.contains(fixtures[3].id)) // loading the list retries the sync

        store.clear() // what signing out does
        signedIn = false
        await progress.sync()
        #expect(progress.completed.isEmpty)
        let lessonModel = LessonViewModel(lesson: fixtures[0], speech: TrackingSpeech(), progress: progress)
        await lessonModel.toggleCompletion()
        #expect(lessonModel.isCompleted && progress.isCompleted(fixtures[0]))
        #expect(!LessonViewModel(lesson: fixtures[0], speech: TrackingSpeech()).isCompleted)
    }
}
