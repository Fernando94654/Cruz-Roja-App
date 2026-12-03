import SwiftUI

struct QuizView: View {
    let viewModel: QuizViewModel
    @Environment(\.dismiss) private var dismiss

    // The lesson screen starts writing the questions, so they're often ready by now
    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Ponte a prueba")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cerrar") { dismiss() }
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let error = viewModel.errorMessage {
            LoadErrorView(title: "No se pudo crear el quiz", message: error,
                          systemImage: "exclamationmark.triangle") { await viewModel.load() }
        } else if viewModel.isFinished {
            result
        } else if let question = viewModel.question {
            questionView(question)
        } else {
            ProgressView("Preparando tus preguntas…")
        }
    }

    // Question, its options and, once answered, the explanation
    private func questionView(_ question: QuizQuestion) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Pregunta \(viewModel.current + 1) de \(viewModel.questions.count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(question.question)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    optionButton(option, index: index, question: question)
                }

                if let picked = viewModel.picked {
                    Label(picked == question.answer ? "¡Correcto!" : "Incorrecto",
                          systemImage: picked == question.answer ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(picked == question.answer ? .green : Color.brandRed)
                    Text("Según el material de Cruz Roja: \(question.explanation)")
                    Button {
                        Task { await viewModel.next() }
                    } label: {
                        Text(viewModel.current + 1 < viewModel.questions.count ? "Siguiente" : "Ver resultado")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.brandRed)
                }
            }
            .padding()
        }
    }

    // Green for the right option and red for a wrong pick once answered
    private func optionButton(_ option: String, index: Int, question: QuizQuestion) -> some View {
        let isAnswer = index == question.answer
        let isWrongPick = index == viewModel.picked && !isAnswer
        let color: Color = viewModel.picked == nil ? .primary : isAnswer ? .green : isWrongPick ? Color.brandRed : .secondary
        return Button {
            viewModel.choose(index)
        } label: {
            HStack {
                Text(option)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if viewModel.picked != nil, isAnswer || isWrongPick {
                    Image(systemName: isAnswer ? "checkmark" : "xmark")
                }
            }
            .padding()
            .foregroundStyle(color)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityValue(viewModel.picked == nil ? "" : isAnswer ? "Correcta" : isWrongPick ? "Tu respuesta" : "")
    }

    // Score, whether the lesson was completed, and buttons to retry or close
    private var result: some View {
        VStack(spacing: 16) {
            Image(systemName: viewModel.passed ? "checkmark.seal.fill" : "arrow.counterclockwise.circle")
                .font(.system(size: 64))
                .foregroundStyle(viewModel.passed ? .green : Color.brandRed)
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("\(viewModel.score) de \(viewModel.questions.count)")
                    .font(.brand(34))
                Text(viewModel.passed ? "Lección completada" : "Repasa la lección e inténtalo de nuevo")
                    .multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)
            Button("Repetir") {
                Task { await viewModel.load() }
            }
            .buttonStyle(.bordered)
            .tint(.primary)
            Button("Cerrar") { dismiss() }
                .buttonStyle(.borderedProminent)
                .tint(Color.brandRed)
        }
        .padding()
    }
}

#Preview {
    let lesson = Lesson(id: UUID(), title: "RCP", guideID: "cardiac_arrest", videoURL: nil, summary: nil,
                        publisher: nil, durationSeconds: nil, position: 0, steps: [])
    let questions = [
        QuizQuestion(question: "Alguien no responde y no respira normal. ¿Qué haces primero?",
                     options: ["Llamar al 911 y empezar compresiones", "Darle agua", "Esperar a que despierte"],
                     answer: 0, explanation: "Llama al 911 y empieza las compresiones en el centro del pecho."),
        QuizQuestion(question: "¿A qué ritmo das las compresiones?",
                     options: ["40 por minuto", "100 a 120 por minuto", "200 por minuto"],
                     answer: 1, explanation: "Comprime de 100 a 120 veces por minuto."),
    ]
    let progress = LessonProgress(service: MockLessonProgressService(),
                                  store: LessonProgressStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
    let quiz = QuizViewModel(lesson: lesson, maker: MockQuizMaker(questions: questions), progress: progress)
    QuizView(viewModel: quiz)
        .task { await quiz.load() }
}
