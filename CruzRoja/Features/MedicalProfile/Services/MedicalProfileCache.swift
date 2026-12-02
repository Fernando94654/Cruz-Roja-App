import Foundation

// Keeps the profiles on the phone to use them without internet
typealias MedicalProfileCache = JSONFileStore<MedicalProfile>
typealias DependentProfilesCache = JSONFileStore<[DependentProfile]>

extension JSONFileStore where Value == MedicalProfile {
    init(directory: URL? = nil) {
        self.init(name: "medical-profile.json", directory: directory, isProtected: true)
    }
}

extension JSONFileStore where Value == [DependentProfile] {
    init(directory: URL? = nil) {
        self.init(name: "dependent-profiles.json", directory: directory, isProtected: true)
    }
}
