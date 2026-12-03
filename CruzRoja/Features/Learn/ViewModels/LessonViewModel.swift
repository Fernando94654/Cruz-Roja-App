import Foundation
import Observation

@MainActor
@Observable
final class LessonViewModel {
    let lesson: Lesson
    let progress: LessonProgress?
    // Nil when this lesson has no quiz
    let quiz: QuizViewModel?

    private let speech: SpeechSynthesizing

    // Progress is optional so lessons opened from an emergency skip the completion button and the quiz
    init(lesson: Lesson, speech: SpeechSynthesizing, progress: LessonProgress? = nil, quizMaker: QuizMaking? = nil) {
        self.lesson = lesson
        self.speech = speech
        self.progress = progress
        if let progress, let quizMaker, quizMaker.canQuiz(lesson) {
            quiz = QuizViewModel(lesson: lesson, maker: quizMaker, progress: progress)
        } else {
            quiz = nil
        }
    }

    var isCompleted: Bool { progress?.isCompleted(lesson) ?? false }

    // Marks or unmarks this lesson as completed
    func toggleCompletion() async {
        await progress?.toggle(lesson)
    }

    var isSpeaking: Bool { speech.isSpeaking }

    // Reads the title and steps aloud, or stops reading
    func toggleSpeech() {
        if speech.isSpeaking {
            speech.stop()
        } else {
            speech.speak(([lesson.title] + lesson.steps).joined(separator: ". "))
        }
    }

    // Stops reading aloud
    func stop() {
        speech.stop()
    }
}
