import Foundation

// Trae, agrega, edita y borra los familiares del usuario que inició sesión
protocol DependentProfilesServicing: Sendable {
    func fetchDependents() async throws -> [DependentProfile]
    func createDependent(_ dependent: DependentProfile) async throws -> DependentProfile
    func updateDependent(_ dependent: DependentProfile) async throws -> DependentProfile
    func deleteDependent(id: UUID) async throws
    // The relative now uses the app: the same profile becomes theirs
    func transferDependent(id: UUID, to memberID: UUID) async throws
}

// Versión real: se conecta al API
struct DependentProfilesAPIService: DependentProfilesServicing {
    var client = APIClient()

    func fetchDependents() async throws -> [DependentProfile] {
        try await client.get(path(), as: [DependentProfile].self) ?? []
    }

    func createDependent(_ dependent: DependentProfile) async throws -> DependentProfile {
        try await client.post(path(), body: dependent, as: DependentProfile.self)
    }

    func updateDependent(_ dependent: DependentProfile) async throws -> DependentProfile {
        try await client.put(path(dependent.id), body: dependent, as: DependentProfile.self)
    }

    func deleteDependent(id: UUID) async throws {
        try await client.delete(path(id))
    }

    private struct TransferBody: Encodable {
        let memberID: UUID

        enum CodingKeys: String, CodingKey {
            case memberID = "member_id"
        }
    }

    func transferDependent(id: UUID, to memberID: UUID) async throws {
        try await client.post("\(path(id))/transfer", body: TransferBody(memberID: memberID))
    }

    // El servidor sabe de quién son los familiares por el inicio de sesión
    private func path(_ dependentID: UUID? = nil) -> String {
        guard let dependentID else { return "me/dependents" }
        return "me/dependents/\(dependentID.pathComponent)"
    }
}

// Versión de prueba: funciona sin el API
actor MockDependentProfilesService: DependentProfilesServicing {
    private var dependents: [DependentProfile]

    init(dependents: [DependentProfile] = [.sample]) {
        self.dependents = dependents
    }

    func fetchDependents() async throws -> [DependentProfile] {
        dependents
    }

    func createDependent(_ dependent: DependentProfile) async throws -> DependentProfile {
        var saved = dependent
        saved.id = UUID()
        saved.profile.updatedAt = Date()
        dependents.append(saved)
        return saved
    }

    func updateDependent(_ dependent: DependentProfile) async throws -> DependentProfile {
        guard let index = dependents.firstIndex(where: { $0.id == dependent.id }) else {
            throw APIError.server(status: 404, message: "Familiar no encontrado")
        }
        var saved = dependent
        saved.profile.updatedAt = Date()
        dependents[index] = saved
        return saved
    }

    func deleteDependent(id: UUID) async throws {
        dependents.removeAll { $0.id == id }
    }

    func transferDependent(id: UUID, to memberID: UUID) async throws {
        dependents.removeAll { $0.id == id }
    }
}
