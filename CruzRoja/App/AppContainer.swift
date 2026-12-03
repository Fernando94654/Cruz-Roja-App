import Foundation

// Composition root: builds the services once and hands each ViewModel its dependencies
@MainActor
final class AppContainer {
    let session: SessionStore
    let speech: SpeechSynthesizing
    let ambulance: AmbulanceTracker
    let locationProvider: LocationProviding
    let lessonProgress: LessonProgress
    private let dictationFactory: @MainActor () -> Dictating

    private let authService: AuthServicing
    private let medicalProfileService: MedicalProfileServicing
    private let medicalProfileCache: MedicalProfileCache
    private let dependentProfilesService: DependentProfilesServicing
    private let dependentProfilesCache: DependentProfilesCache
    private let emergencyReportService: EmergencyReportServicing
    private let reportExtractor: ReportExtracting
    private let firstAidAssistant: FirstAidAssisting
    private let alertsService: AlertsServicing
    private let familyService: FamilyServicing
    private let lessonsService: LessonsServicing
    private let guidesService: GuidesServicing
    private let guideCache: GuideCache
    private let knowledgeService: KnowledgeServicing
    private let knowledgeCache: KnowledgeCache
    private let knowledgeRetriever: KnowledgeRetriever
    private let quizMaker: QuizMaking

    // Receives every service; defaults to mocks so previews and tests need no server
    init(
        session: SessionStore,
        speech: SpeechSynthesizing,
        ambulance: AmbulanceTracker,
        locationProvider: LocationProviding,
        dictation: @escaping @MainActor () -> Dictating,
        authService: AuthServicing = MockAuthService(),
        medicalProfileService: MedicalProfileServicing,
        medicalProfileCache: MedicalProfileCache = MedicalProfileCache(),
        dependentProfilesService: DependentProfilesServicing = MockDependentProfilesService(),
        dependentProfilesCache: DependentProfilesCache = DependentProfilesCache(),
        emergencyReportService: EmergencyReportServicing = MockEmergencyReportService(),
        reportExtractor: ReportExtracting? = nil,
        firstAidAssistant: FirstAidAssisting? = nil,
        alertsService: AlertsServicing = MockAlertsService(),
        familyService: FamilyServicing = MockFamilyService(),
        lessonsService: LessonsServicing = MockLessonsService(),
        lessonProgressService: LessonProgressServicing = MockLessonProgressService(),
        lessonProgressStore: LessonProgressStore = LessonProgressStore(),
        guidesService: GuidesServicing = MockGuidesService(),
        guideCache: GuideCache = GuideCache(),
        knowledgeService: KnowledgeServicing = MockKnowledgeService(),
        knowledgeCache: KnowledgeCache = KnowledgeCache()
    ) {
        self.session = session
        self.speech = speech
        self.ambulance = ambulance
        self.locationProvider = locationProvider
        self.dictationFactory = dictation
        self.authService = authService
        self.medicalProfileService = medicalProfileService
        self.medicalProfileCache = medicalProfileCache
        self.dependentProfilesService = dependentProfilesService
        self.dependentProfilesCache = dependentProfilesCache
        // This account's medical data must not stay on the phone after signing out
        session.onSignOut = {
            medicalProfileCache.clear()
            dependentProfilesCache.clear()
        }
        self.emergencyReportService = emergencyReportService
        self.reportExtractor = reportExtractor ?? RuleBasedReportExtractor()
        let knowledgeRetriever = KnowledgeRetriever(cache: knowledgeCache)
        self.firstAidAssistant = firstAidAssistant ?? RAGFirstAidAssistant(
            retriever: knowledgeRetriever,
            guides: { guideCache.load() }
        )
        self.alertsService = alertsService
        self.familyService = familyService
        self.lessonsService = lessonsService
        self.lessonProgress = LessonProgress(service: lessonProgressService, store: lessonProgressStore)
        self.guidesService = guidesService
        self.guideCache = guideCache
        self.knowledgeService = knowledgeService
        self.knowledgeCache = knowledgeCache
        self.knowledgeRetriever = knowledgeRetriever
        self.quizMaker = FoundationModelQuizMaker(cache: knowledgeCache)
    }

    static let live = DemoMode.offline ? offline : online

    // Same phone features (voice, GPS, dictation) but the data is sample data, works without internet
    private static let offline = AppContainer(
        session: SessionStore(),
        speech: SpeechService(),
        ambulance: AmbulanceTracker(),
        locationProvider: CoreLocationService(),
        dictation: { SpeechDictation() },
        medicalProfileService: MockMedicalProfileService(),
        dependentProfilesCache: DependentProfilesCache(directory: FileManager.default.temporaryDirectory),
        reportExtractor: FallbackReportExtractor()
    )

    private static let online = AppContainer(
        session: SessionStore(),
        speech: SpeechService(),
        ambulance: AmbulanceTracker(),
        locationProvider: CoreLocationService(),
        dictation: { SpeechDictation() },
        authService: AuthAPIService(),
        medicalProfileService: MedicalProfileAPIService(),
        dependentProfilesService: DependentProfilesAPIService(),
        emergencyReportService: EmergencyReportAPIService(),
        reportExtractor: FallbackReportExtractor(),
        alertsService: DemoMode.isActive("alerts") ? MockAlertsService() : AlertsAPIService(locationProvider: CoreLocationService()),
        familyService: DemoMode.isActive("family") ? MockFamilyService() : FamilyAPIService(),
        lessonsService: LessonsAPIService(),
        lessonProgressService: DemoMode.isActive("learn", "lesson") ? MockLessonProgressService() : LessonProgressAPIService(),
        guidesService: GuidesAPIService(),
        knowledgeService: KnowledgeAPIService()
    )

    static let preview = AppContainer(
        session: SessionStore(defaults: UserDefaults(suiteName: "preview") ?? .standard),
        speech: SpeechService(),
        ambulance: AmbulanceTracker(),
        locationProvider: FixedLocationProvider(location: CurrentLocation(
            coordinate: Coordinate(latitude: 25.6516, longitude: -100.2895),
            address: "Ubicación simulada, Monterrey, Nuevo León",
            accuracyMeters: 100
        )),
        dictation: { SpeechDictation() },
        medicalProfileService: MockMedicalProfileService(),
        medicalProfileCache: MedicalProfileCache(directory: FileManager.default.temporaryDirectory),
        dependentProfilesCache: DependentProfilesCache(directory: FileManager.default.temporaryDirectory),
        lessonsService: LessonsAPIService(),
        lessonProgressService: LessonProgressAPIService(),
        lessonProgressStore: LessonProgressStore(defaults: UserDefaults(suiteName: "preview") ?? .standard),
        guidesService: GuidesAPIService(),
        guideCache: GuideCache(directory: FileManager.default.temporaryDirectory),
        knowledgeService: KnowledgeAPIService(),
        knowledgeCache: KnowledgeCache(directory: FileManager.default.temporaryDirectory)
    )

    var guides: [FirstAidGuide] { guideCache.load() }

    // Keeps the guides cached for offline use; on failure the last copy (or the bundled one) stays
    func refreshGuides() async {
        guard let guides = try? await guidesService.fetchGuides() else { return }
        guideCache.save(guides)
    }

    // Downloads the latest texts and loads the model so the first question is fast
    func refreshKnowledge() async {
        if let chunks = try? await knowledgeService.fetchKnowledge() {
            knowledgeCache.save(chunks)
        }
        await knowledgeRetriever.load()
    }

    // MARK: - ViewModels

    // Sign-in screen
    func makeAuthViewModel() -> AuthViewModel {
        AuthViewModel(service: authService, session: session)
    }

    // Medical profile screen, with its offline copy
    func makeMedicalProfileViewModel() -> MedicalProfileViewModel {
        MedicalProfileViewModel(service: medicalProfileService, cache: medicalProfileCache)
    }

    // People the user looks after, with their offline copy
    func makeDependentProfilesViewModel() -> DependentProfilesViewModel {
        DependentProfilesViewModel(service: dependentProfilesService, cache: dependentProfilesCache, family: familyService)
    }

    // Dependents saved on the phone (Perfil > Familiares), for the emergency report
    func savedDependents() -> [DependentProfile] {
        dependentProfilesCache.load() ?? []
    }

    // Last profile saved on the phone, for the simple mode buttons; the sample one in the screenshot demo
    func cachedMedicalProfile() -> MedicalProfile? {
        DemoMode.isActive("simple") ? .sample : medicalProfileCache.load()
    }

    // Emergency report; sending it dispatches the ambulance
    func makeEmergencyReportViewModel(report: EmergencyReport = EmergencyReport(),
                                      location: EmergencyLocation? = nil, shareURL: String? = nil) -> EmergencyReportViewModel {
        let cache = medicalProfileCache
        let dependentsCache = dependentProfilesCache
        let ambulance = ambulance
        return EmergencyReportViewModel(
            report: report,
            location: location,
            shareURL: shareURL,
            service: emergencyReportService,
            extractor: reportExtractor,
            locationProvider: locationProvider,
            dictation: dictationFactory(),
            medicalSummary: { cache.load()?.reportSummary },
            savedDependents: { dependentsCache.load() ?? [] },
            onSent: { ambulance.request() }
        )
    }

    // Report filled from the sample description, for the screenshot demo modes
    func demoReport() -> EmergencyReport {
        var report = EmergencyReport()
        report.description = EmergencyReport.demoDescription
        return report.merging(RuleBasedReportExtractor().fields(from: EmergencyReport.demoDescription))
    }

    // Assistant chat with the cached guides and the real microphone
    func makeFirstAidViewModel() -> FirstAidViewModel {
        FirstAidViewModel(assistant: firstAidAssistant, speech: speech, dictation: dictationFactory(),
                          lessonsService: lessonsService, guides: guideCache.load())
    }

    // Camera CPR coach; the simulator has no camera, so it gets a synthetic rescuer
    func makeCPRCoachViewModel() -> CPRCoachViewModel {
        #if targetEnvironment(simulator)
        let provider: BodyPoseProviding = MockBodyPoseProvider()
        #else
        let provider: BodyPoseProviding = DemoMode.isActive("cpr") ? MockBodyPoseProvider() : CameraPoseService()
        #endif
        return CPRCoachViewModel(provider: provider, speech: speech)
    }

    // Step-by-step voice guide
    func makeGuideViewModel(guide: FirstAidGuide) -> GuideViewModel {
        GuideViewModel(guide: guide, speech: speech, lessonsService: lessonsService)
    }

    // Community alerts screen
    func makeAlertsViewModel() -> AlertsViewModel {
        AlertsViewModel(service: alertsService)
    }

    // Family circle screen
    func makeFamilyViewModel() -> FamilyViewModel {
        FamilyViewModel(service: familyService, locationProvider: locationProvider)
    }

    // Aprende lesson list with the user's progress
    func makeLearnViewModel() -> LearnViewModel {
        LearnViewModel(service: lessonsService, progress: lessonProgress, guides: guideCache.load())
    }

    // One lesson, sharing the same progress as the list, with its quiz
    func makeLessonViewModel(lesson: Lesson) -> LessonViewModel {
        LessonViewModel(lesson: lesson, speech: speech, progress: lessonProgress, quizMaker: quizMaker)
    }
}
