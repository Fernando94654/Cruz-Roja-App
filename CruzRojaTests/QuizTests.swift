import Foundation
import Testing
@testable import CruzRoja

private func lesson(guideID: String?) -> Lesson {
    Lesson(id: UUID(), title: "Lección de prueba", guideID: guideID, videoURL: nil, summary: nil,
           publisher: nil, durationSeconds: nil, position: 0, steps: [])
}

private let questions = (1...3).map {
    QuizQuestion(question: "Pregunta \($0)", options: ["A", "B", "C"], answer: 0, explanation: "Porque sí")
}

@MainActor
private func progress() -> LessonProgress {
    LessonProgress(service: MockLessonProgressService(),
                   store: LessonProgressStore(defaults: UserDefaults(suiteName: "quiz-tests-\(UUID().uuidString)")!),
                   isSignedIn: { false })
}

// Answers every question, the first ones right and the rest wrong
@MainActor
private func answer(_ quiz: QuizViewModel, right: Int) async {
    for (index, question) in quiz.questions.enumerated() {
        quiz.choose(index < right ? question.answer : (question.answer + 1) % question.options.count)
        await quiz.next()
    }
}

@MainActor
struct QuizTests {
    @Test("La lección de RCP usa los 4 textos de sus dos temas")
    func lessonGetsItsGuideTexts() {
        let chunks = KnowledgeCache(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)).load()
        let texts = QuizMaker.texts(for: lesson(guideID: "cardiac_arrest"), in: chunks)
        #expect(texts.count == 4)
        #expect(Set(texts.map(\.topic)) == ["paro-cardiaco-rcp-adulto", "rcp-ninos-bebes"])
        #expect(QuizMaker.texts(for: lesson(guideID: nil), in: chunks).isEmpty)
    }

    @Test("Una lección sin guía o abierta desde una emergencia no tiene quiz")
    func quizOnlyWithGuideAndProgress() {
        let maker = FoundationModelQuizMaker(cache: KnowledgeCache())
        #expect(!maker.canQuiz(lesson(guideID: nil)))
        let mock = MockQuizMaker(questions: questions)
        #expect(LessonViewModel(lesson: lesson(guideID: "burn"), speech: SilentSpeech(), quizMaker: mock).quiz == nil)
        #expect(LessonViewModel(lesson: lesson(guideID: "burn"), speech: SilentSpeech(), progress: progress(),
                                quizMaker: mock).quiz != nil)
    }

    @Test("La respuesta correcta queda en su lugar aunque se revuelvan las opciones")
    func correctAnswerSurvivesTheShuffle() throws {
        for _ in 0..<20 {
            let question = try #require(QuizMaker.question(" ¿Qué haces? ", correct: "Correcta ", wrong: ["Mal 1", "Mal 2"],
                                                           explanation: "Lo dice el texto"))
            #expect(question.options[question.answer] == "Correcta")
            #expect(question.options.count == 3 && question.question == "¿Qué haces?")
        }
    }

    @Test("Se descartan preguntas con respuestas repetidas o vacías, o sin explicación")
    func brokenQuestionsAreDropped() {
        #expect(QuizMaker.question("P", correct: "A", wrong: ["a ", "B"], explanation: "E") == nil)
        #expect(QuizMaker.question("P", correct: "A", wrong: ["", "B"], explanation: "E") == nil)
        #expect(QuizMaker.question("P", correct: "A", wrong: [], explanation: "E") == nil)
        #expect(QuizMaker.question("P", correct: "A", wrong: ["B", "C"], explanation: " ") == nil)
    }

    @Test("Acertar 2 de 3 marca la lección como completada")
    func passingCompletesTheLesson() async {
        let progress = progress()
        let quiz = QuizViewModel(lesson: lesson(guideID: "burn"), maker: MockQuizMaker(questions: questions), progress: progress)
        await quiz.load()
        await answer(quiz, right: 2)
        #expect(quiz.isFinished && quiz.score == 2 && quiz.passed)
        #expect(progress.isCompleted(quiz.lesson))
    }

    @Test("Acertar 1 de 3 no la marca")
    func failingDoesNotComplete() async {
        let progress = progress()
        let quiz = QuizViewModel(lesson: lesson(guideID: "burn"), maker: MockQuizMaker(questions: questions), progress: progress)
        await quiz.load()
        await answer(quiz, right: 1)
        #expect(quiz.isFinished && !quiz.passed)
        #expect(!progress.isCompleted(quiz.lesson))
    }

    @Test("Aprobar una lección ya completada la deja completada")
    func passingAgainKeepsItCompleted() async {
        let progress = progress()
        let quiz = QuizViewModel(lesson: lesson(guideID: "burn"), maker: MockQuizMaker(questions: questions), progress: progress)
        await progress.toggle(quiz.lesson)
        await quiz.load()
        await answer(quiz, right: 3)
        #expect(progress.isCompleted(quiz.lesson))
    }

    @Test("Solo cuenta la primera opción que se toca")
    func secondTapIsIgnored() async {
        let quiz = QuizViewModel(lesson: lesson(guideID: "burn"), maker: MockQuizMaker(questions: questions), progress: progress())
        await quiz.load()
        quiz.choose(1)
        quiz.choose(0)
        #expect(quiz.answers == [1] && quiz.picked == 1)
    }

    @Test("Repetir trae preguntas nuevas y empieza de cero")
    func retryStartsOver() async {
        let quiz = QuizViewModel(lesson: lesson(guideID: "burn"), maker: MockQuizMaker(questions: questions), progress: progress())
        await quiz.load()
        await answer(quiz, right: 3)
        await quiz.load()
        #expect(quiz.current == 0 && quiz.answers.isEmpty && !quiz.isFinished && quiz.questions.count == 3)
    }
}
