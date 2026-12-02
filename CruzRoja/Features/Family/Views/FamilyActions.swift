import MapKit
import SwiftUI

// Call, directions and report for one member, the three things you need in an emergency
struct MemberActions: View {
    let member: FamilyMember
    let viewModel: FamilyViewModel
    let onReport: (FamilyMember) -> Void

    var body: some View {
        HStack(spacing: 8) {
            CallButton(member: member, viewModel: viewModel)
            if let coordinate = member.sharedCoordinate {
                DirectionsMenu(coordinate: coordinate)
            }
            ActionButton("Reportar", systemImage: "staroflife.fill", prominent: true) {
                onReport(member)
            }
        }
    }
}

struct ActionButton: View {
    let title: String
    let systemImage: String
    var prominent = false
    let action: () -> Void

    init(_ title: String, systemImage: String, prominent: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.prominent = prominent
        self.action = action
    }

    var body: some View {
        let button = Button(action: action) {
            ActionLabel(title: title, systemImage: systemImage)
        }
        if prominent {
            button.buttonStyle(.borderedProminent).tint(Color.brandRed)
        } else {
            button.buttonStyle(.bordered).tint(.primary)
        }
    }
}

struct ActionLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
            Text(title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }
}

struct CallButton: View {
    let member: FamilyMember
    let viewModel: FamilyViewModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let url = member.phoneURL {
            ActionButton("Llamar", systemImage: "phone.fill") {
                // The simulator and iPads can't make calls, show the number instead
                openURL(url) { accepted in
                    if !accepted {
                        viewModel.notice = "Este dispositivo no puede llamar. El número de \(member.firstName) es \(member.formattedPhone ?? "")."
                    }
                }
            }
        }
    }
}

struct DirectionsMenu: View {
    let coordinate: Coordinate
    @Environment(\.openURL) private var openURL

    var body: some View {
        Menu {
            Button("Apple Maps", systemImage: "map") { openURL(Directions.appleMaps(to: coordinate)) }
            Button("Google Maps", systemImage: "car") { openURL(Directions.googleMaps(to: coordinate)) }
        } label: {
            ActionLabel(title: "Cómo llegar", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .tint(.primary)
    }
}

extension FamilyMember {
    var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}
