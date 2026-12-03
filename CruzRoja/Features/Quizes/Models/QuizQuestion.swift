import Foundation

// A multiple-choice question about a lesson
struct QuizQuestion: Sendable, Hashable {
    let question: String
    let options: [String]
    // Index of the correct option
    let answer: Int
    // Why the answer is right, taken from the lesson texts
    let explanation: String
}
