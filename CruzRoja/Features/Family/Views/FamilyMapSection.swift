import MapKit
import SwiftUI

// Everyone who shares their location, plus me. Tapping someone shows how to reach them
struct FamilyMapSection: View {
    let viewModel: FamilyViewModel
    let onOpen: (FamilyMember) -> Void
    let onReport: (FamilyMember) -> Void
    @State private var selectedID: UUID?
    @State private var position: MapCameraPosition = .automatic

    private var selected: FamilyMember? {
        selectedID.flatMap { viewModel.member(id: $0) }
    }

    private var hiddenNames: [String] {
        viewModel.family.members.filter { $0.sharedCoordinate == nil }.map(\.firstName)
    }

    var body: some View {
        Section {
            Map(position: $position, selection: $selectedID) {
                if let myLocation = viewModel.myLocation {
                    Marker("Tú", systemImage: "person.fill", coordinate: CLLocationCoordinate2D(myLocation))
                        .tint(.blue)
                }
                ForEach(viewModel.membersOnMap) { member in
                    if let coordinate = member.sharedCoordinate {
                        Marker(member.firstName, systemImage: "person.fill",
                               coordinate: CLLocationCoordinate2D(coordinate))
                            .tint(member.status.color)
                            .tag(member.id)
                    }
                }
            }
            .frame(height: 260)
            .listRowInsets(EdgeInsets())
            .overlay(alignment: .topTrailing) {
                if selectedID != nil {
                    Button("Ver a todos", systemImage: "person.3.fill") {
                        withAnimation {
                            selectedID = nil
                            position = .automatic
                        }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .background(.regularMaterial, in: Capsule())
                    .padding(10)
                }
            }
            .onChange(of: selectedID) { _, id in
                guard let coordinate = id.flatMap({ viewModel.member(id: $0)?.sharedCoordinate }) else { return }
                withAnimation {
                    position = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(coordinate),
                                                          span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)))
                }
            }

            if let member = selected {
                VStack(alignment: .leading, spacing: 12) {
                    Button { onOpen(member) } label: {
                        HStack(spacing: 12) {
                            MemberAvatar(member: member, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(member.name).font(.headline)
                                Text([viewModel.distance(to: member), member.status.text].compactMap { $0 }.joined(separator: " · "))
                                    .font(.subheadline)
                                    .foregroundStyle(member.status == .needHelp ? Color.brandRed : .secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    MemberActions(member: member, viewModel: viewModel, onReport: onReport)
                }
                .padding(.vertical, 4)
            } else if !viewModel.membersOnMap.isEmpty {
                Text("Toca a alguien en el mapa para llamarle o ver cómo llegar.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } footer: {
            if !hiddenNames.isEmpty {
                Text("\(ListFormatter.localizedString(byJoining: hiddenNames)) no \(hiddenNames.count == 1 ? "comparte su" : "comparten su") ubicación.")
            }
        }
    }
}
