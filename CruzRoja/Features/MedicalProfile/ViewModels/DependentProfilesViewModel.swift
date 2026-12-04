import Foundation
import Observation

// Controla la lista de familiares
@MainActor
@Observable
final class DependentProfilesViewModel {
    enum State: Equatable {
        case loading
        case ready
        case failed(String)
    }

    private(set) var dependents: [DependentProfile] = []
    private(set) var state: State = .loading
    private(set) var isShowingCachedCopy = false
    private(set) var isSaving = false
    // Family members with an account, who can take over a dependent's profile
    private(set) var familyMembers: [FamilyMember] = []
    var errorMessage: String?

    private let service: DependentProfilesServicing
    private let cache: DependentProfilesCache
    private let family: FamilyServicing?

    init(service: DependentProfilesServicing, cache: DependentProfilesCache = DependentProfilesCache(),
         family: FamilyServicing? = nil) {
        self.service = service
        self.cache = cache
        self.family = family
    }

    var canAddMore: Bool {
        dependents.count < DependentProfile.maxDependents
    }

    func dependent(id: UUID) -> DependentProfile? {
        dependents.first { $0.id == id }
    }

    // Muestra primero la copia guardada y luego la actualiza desde el API
    func load() async {
        if state != .ready, let cached = cache.load() {
            dependents = cached
            state = .ready
        }

        do {
            let remote = try await service.fetchDependents()
            dependents = remote
            cache.save(remote)
            isShowingCachedCopy = false
            state = .ready
        } catch {
            if Task.isCancelled { return }
            if state == .ready {
                isShowingCachedCopy = true
            } else {
                state = .failed(error.localizedDescription)
            }
        }
    }

    // Agrega o edita un familiar
    @discardableResult
    func save(_ draft: DependentProfile) async -> Bool {
        let cleaned = draft.cleaned()
        if let message = cleaned.validationMessage {
            errorMessage = message
            return false
        }

        let isNew = dependent(id: cleaned.id) == nil
        if isNew && !canAddMore {
            errorMessage = "Puedes registrar hasta \(DependentProfile.maxDependents) familiares."
            return false
        }

        isSaving = true
        defer { isSaving = false }

        do {
            if isNew {
                let saved = try await service.createDependent(cleaned)
                dependents.append(saved)
            } else {
                let saved = try await service.updateDependent(cleaned)
                if let index = dependents.firstIndex(where: { $0.id == saved.id }) {
                    dependents[index] = saved
                }
            }
            cache.save(dependents)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    // Borra un familiar
    @discardableResult
    func delete(_ dependent: DependentProfile) async -> Bool {
        do {
            try await service.deleteDependent(id: dependent.id)
            dependents.removeAll { $0.id == dependent.id }
            cache.save(dependents)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func loadFamilyMembers() async {
        familyMembers = (try? await family?.fetchFamily().members) ?? []
    }

    // Hands the profile to the relative's own account; it leaves this list, no copy stays
    @discardableResult
    func transfer(_ dependent: DependentProfile, to member: FamilyMember) async -> Bool {
        do {
            try await service.transferDependent(id: dependent.id, to: member.id)
            dependents.removeAll { $0.id == dependent.id }
            cache.save(dependents)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    // Borra la lista de la pantalla y del teléfono (al cerrar sesión)
    func clear() {
        dependents = []
        state = .loading
        isShowingCachedCopy = false
        errorMessage = nil
        cache.clear()
    }
}
