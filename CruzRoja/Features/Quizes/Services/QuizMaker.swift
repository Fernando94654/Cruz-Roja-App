import Foundation

protocol QuizMaking: Sendable {
    // Whether this lesson can have a quiz on this phone
    func canQuiz(_ lesson: Lesson) -> Bool
    // Writes the questions from the lesson's first-aid texts
    func quiz(for lesson: Lesson) async throws -> [QuizQuestion]
}

// Rules shared by every quiz maker
enum QuizMaker {
    struct NoQuiz: Error {}

    // The first-aid texts that share the lesson's guide
    static func texts(for lesson: Lesson, in chunks: [KnowledgeChunk]) -> [KnowledgeChunk] {
        guard let guideID = lesson.guideID else { return [] }
        return chunks.filter { $0.guideID == guideID }
    }

    // Mixes the right answer with the wrong ones; drops questions with blank or repeated options
    static func question(_ question: String, correct: String, wrong: [String], explanation: String) -> QuizQuestion? {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let explanation = explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        let correct = correct.trimmingCharacters(in: .whitespacesAndNewlines)
        let options = ([correct] + wrong.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }).shuffled()
        guard !question.isEmpty, !explanation.isEmpty, options.count >= 2,
              !options.contains(where: \.isEmpty),
              Set(options.map { $0.lowercased() }).count == options.count,
              let answer = options.firstIndex(of: correct) else { return nil }
        return QuizQuestion(question: question, options: options, answer: answer, explanation: explanation)
    }
}

struct MockQuizMaker: QuizMaking {
    var questions: [QuizQuestion] = []

    // Only offers the quiz when it has questions
    func canQuiz(_ lesson: Lesson) -> Bool {
        !questions.isEmpty
    }

    // Returns the fixed questions for previews and tests
    func quiz(for lesson: Lesson) async throws -> [QuizQuestion] {
        guard !questions.isEmpty else { throw QuizMaker.NoQuiz() }
        return questions
    }
}
