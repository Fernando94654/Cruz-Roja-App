import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// Apple's model writes the questions using only the lesson's first-aid texts
struct FoundationModelQuizMaker: QuizMaking {
    let cache: KnowledgeCache

    static let instructions = """
        Eres instructor de primeros auxilios de la Cruz Roja Mexicana. Con el texto que recibes escribes \
        preguntas de opción múltiple para comprobar que alguien aprendió la lección. Usa solo lo que dice \
        el texto: la respuesta correcta debe salir de una frase del texto. Las respuestas incorrectas deben \
        ser errores comunes, por ejemplo lo que el texto dice que no hay que hacer. No inventes pasos, \
        dosis, números ni datos. Escribe en español de México, hablando de tú, con frases cortas.
        """

    // Only lessons with a guide have texts; reading them waits until the quiz starts
    func canQuiz(_ lesson: Lesson) -> Bool {
        lesson.guideID != nil && OnDeviceModel.isAvailable
    }

    func quiz(for lesson: Lesson) async throws -> [QuizQuestion] {
        let texts = QuizMaker.texts(for: lesson, in: cache.load())
        guard !texts.isEmpty else { throw QuizMaker.NoQuiz() }
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, macOS 26.0, *) else { throw QuizMaker.NoQuiz() }
        let prompt = "Texto:\n\(texts.map(\.text).joined(separator: "\n\n"))\n\nEscribe 3 preguntas sobre este texto."
        // Apple's filter sometimes blocks a topic, like choking; the screen then offers to retry
        let session = LanguageModelSession(instructions: Self.instructions)
        let draft = try await session.respond(to: prompt, generating: QuizDraft.self).content
        let questions = draft.questions.compactMap {
            QuizMaker.question($0.question, correct: $0.correct, wrong: $0.wrong, explanation: $0.quote)
        }
        Log.ai.info("Quiz for \(lesson.title, privacy: .public): \(questions.count) questions")
        // One question alone isn't a quiz
        guard questions.count >= 2 else { throw QuizMaker.NoQuiz() }
        return questions
        #else
        throw QuizMaker.NoQuiz()
        #endif
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, macOS 26.0, *)
@Generable
struct QuizDraft {
    @Guide(description: "Las preguntas sobre el texto.", .count(3))
    var questions: [QuestionDraft]
}

// The quote comes before the answers so the model writes the right one from it
@available(iOS 26.0, macOS 26.0, *)
@Generable
struct QuestionDraft {
    @Guide(description: "Pregunta corta sobre cómo reconocer la emergencia o qué hacer. Pregunta qué sí hacer, nunca qué no hacer.")
    var question: String

    @Guide(description: "La frase del texto que responde la pregunta, copiada tal cual.")
    var quote: String

    @Guide(description: "La respuesta correcta en pocas palabras, según esa frase.")
    var correct: String

    @Guide(description: "Dos respuestas incorrectas pero creíbles, como errores comunes que el texto corrige.", .count(2))
    var wrong: [String]
}
#endif
