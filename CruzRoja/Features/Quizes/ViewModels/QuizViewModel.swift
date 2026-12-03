import Foundation
import Observation

@MainActor
@Observable
final class QuizViewModel {
    static let passingScore = 2

    let lesson: Lesson
    private(set) var questions: [QuizQuestion] = []
    // The option picked for each answered question
    private(set) var answers: [Int] = []
    // The question on screen; it stays after answering to show the explanation
    private(set) var current = 0
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let maker: QuizMaking
    private let progress: LessonProgress

    init(lesson: Lesson, maker: QuizMaking, progress: LessonProgress) {
        self.lesson = lesson
        self.maker = maker
        self.progress = progress
    }

    var question: QuizQuestion? { questions.indices.contains(current) ? questions[current] : nil }
    // The option picked for the question on screen, nil until answered
    var picked: Int? { answers.indices.contains(current) ? answers[current] : nil }
    var isFinished: Bool { !questions.isEmpty && current >= questions.count }
    var score: Int { zip(questions, answers).filter { $0.answer == $1 }.count }
    var passed: Bool { score >= Self.passingScore }

    // Asks for new questions and starts over
    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        questions = []
        answers = []
        current = 0
        defer { isLoading = false }
        do {
            questions = try await maker.quiz(for: lesson)
        } catch {
            Log.ai.error("Quiz failed: \(String(reflecting: error), privacy: .public)")
            errorMessage = "No se pudieron preparar las preguntas. Intenta de nuevo."
        }
    }

    // Saves the picked option for the question on screen
    func choose(_ option: Int) {
        guard let question, picked == nil, question.options.indices.contains(option) else { return }
        answers.append(option)
    }

    // Goes to the next question; passing marks the lesson completed
    func next() async {
        guard picked != nil else { return }
        current += 1
        if isFinished, passed, !progress.isCompleted(lesson) {
            await progress.toggle(lesson)
        }
    }
}
