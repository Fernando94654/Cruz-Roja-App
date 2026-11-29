import SwiftUI

struct GuideView: View {
    @State private var viewModel: GuideViewModel

    // Keeps the view model alive across view updates
    init(viewModel: GuideViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    private var step: GuideStep { viewModel.step }

    // Current step, its indicator and the Anterior / Repetir / Siguiente controls
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // The step only scrolls when it doesn't fit (very large text), so the controls never leave the screen
            ViewThatFits(in: .vertical) {
                stepContent
                ScrollView { stepContent }
            }

            HStack(spacing: 12) {
                Button {
                    withAnimation { viewModel.previous() }
                } label: {
                    Text("Anterior").lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity).frame(height: 44)
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isFirstStep)

                Button {
                    viewModel.repeatInstruction()
                } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 44, height: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Repetir instrucción")

                Button {
                    withAnimation { viewModel.next() }
                } label: {
                    Text("Siguiente").lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity).frame(height: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isLastStep)
            }
            .tint(.black)

            if viewModel.isLastStep {
                RelatedLessonLink(guideID: viewModel.guide.id, lessons: viewModel.lessons, stopSpeech: viewModel.stop)
            }

            Text("Basado en protocolos de Cruz Roja")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .padding()
        .navigationTitle(viewModel.guide.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button {
                viewModel.isMuted.toggle()
            } label: {
                Image(systemName: viewModel.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
            }
            .tint(.primary)
            .accessibilityLabel(viewModel.isMuted ? "Activar voz" : "Silenciar voz")
        }
        .task(id: viewModel.stepIndex) { await viewModel.runStep() }
        .task(id: viewModel.stepIndex) { await viewModel.runBeat() }
        .onAppear { viewModel.start() }
        .onDisappear { viewModel.stop() }
        .sensoryFeedback(.impact(weight: .heavy), trigger: viewModel.beat)
    }

    private var stepContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Paso \(viewModel.stepIndex + 1) de \(viewModel.guide.steps.count)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                ProgressView(value: Double(viewModel.stepIndex + 1), total: Double(viewModel.guide.steps.count))
                    .tint(Color.brandRed)
                    .accessibilityHidden(true)
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                indicator
                Spacer()
            }

            Text(step.title)
                .font(.brand(28))
                .accessibilityAddTraits(.isHeader)
            Text(step.instruction)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    // Circle with the step icon, the timer ring and the compression rhythm
    private var indicator: some View {
        ZStack {
            Circle().fill(.gray.opacity(0.12))
            if let total = step.seconds, let left = viewModel.secondsLeft {
                Circle()
                    .trim(from: 0, to: Double(left) / Double(total))
                    .stroke(Color.brandRed, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: left)
                    .padding(4)
            }
            VStack(spacing: 6) {
                Image(systemName: step.icon)
                    .font(.system(size: 52))
                    .foregroundStyle(Color.brandRed)
                    .scaleEffect(step.rate != nil && viewModel.beat ? 1.15 : 1)
                    .animation(.easeOut(duration: 0.1), value: viewModel.beat)
                    .accessibilityHidden(true)
                if let left = viewModel.secondsLeft {
                    Text(String(format: "%d:%02d", left / 60, left % 60))
                        .font(.title3.monospacedDigit().weight(.semibold))
                }
                if let rate = step.rate {
                    Text("\(rate) por minuto")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 190, height: 190)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let container = AppContainer.preview
    GuidesRefreshed(container: container) {
        NavigationStack { GuideView(viewModel: container.makeGuideViewModel(guide: container.guides[0])) }
    }
}
