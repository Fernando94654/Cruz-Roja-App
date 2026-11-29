import Foundation
import Testing
@testable import CruzRoja

// Limit tests: the value right on the edge, one before and one after

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
}

private func member(_ name: String, _ status: MemberStatus, phone: String? = nil) -> FamilyMember {
    FamilyMember(id: UUID(), name: name, phone: phone, status: status, updatedAt: Date(), sharesLocation: false)
}

private func lesson(seconds: Int) throws -> Lesson {
    let json = "{\"id\":\"00000000-0000-4000-8000-000000000001\",\"title\":\"RCP\",\"position\":0,\"steps\":[],\"duration_seconds\":\(seconds)}"
    return try JSONDecoder().decode(Lesson.self, from: Data(json.utf8))
}

@MainActor
@Suite("Límites")
struct BoundaryTests {
    // MARK: - Medical profile

    @Test("Un teléfono es válido solo con 10 dígitos exactos",
          arguments: [("", false), ("811234567", false), ("8112345678", true), ("81123456789", false),
                      ("81-1234-5678", true), ("ochenta y uno", false)])
    func phoneLength(phone: String, isValid: Bool) {
        #expect(MedicalProfile.isValidPhone(phone) == isValid)
    }

    @Test("El teléfono solo se separa en grupos cuando tiene 10 dígitos")
    func phoneFormat() {
        #expect(MedicalProfile.formatPhone("8112345678") == "81 1234 5678")
        #expect(MedicalProfile.formatPhone("811234567") == "811234567")
        #expect(MedicalProfile.formatPhone("81123456789") == "81123456789")
    }

    @Test("El perfil acepta hasta 5 contactos y rechaza el sexto")
    func contactLimit() {
        let contact = EmergencyContact(name: "Ana", relationship: "Hija", phone: "8112345678")
        var profile = MedicalProfile(fullName: "María López")
        profile.contacts = Array(repeating: contact, count: MedicalProfile.maxContacts)
        #expect(profile.isValid)
        profile.contacts.append(contact)
        #expect(profile.validationErrors == ["Puedes registrar hasta 5 contactos."])
    }

    @Test("El nombre no puede ser solo espacios, pero una letra basta")
    func nameIsRequired() {
        #expect(MedicalProfile(fullName: "   ").validationErrors == ["Escribe el nombre de la persona."])
        #expect(MedicalProfile(fullName: "A").isValid)
    }

    @Test("La fecha de nacimiento puede ser de hace un momento, pero no futura")
    func birthDateIsNotInTheFuture() {
        var profile = MedicalProfile(fullName: "María López")
        profile.dateOfBirth = Date().addingTimeInterval(-1)
        #expect(profile.isValid)
        profile.dateOfBirth = Date().addingTimeInterval(60)
        #expect(profile.validationErrors == ["La fecha de nacimiento no puede ser futura."])
    }

    @Test("La edad cambia justo el día del cumpleaños")
    func ageChangesOnTheBirthday() {
        var profile = MedicalProfile(fullName: "María López")
        #expect(profile.age() == nil)
        profile.dateOfBirth = date(2000, 6, 15)
        #expect(profile.age(on: date(2020, 6, 14)) == 19)
        #expect(profile.age(on: date(2020, 6, 15)) == 20)
        #expect(profile.age(on: date(2000, 6, 15)) == 0)
    }

    @Test("Una fecha dictada solo se acepta si el día existe y no es antes de 1900",
          arguments: [(1, 1, 1900, true), (31, 12, 1899, false), (0, 5, 1980, false), (32, 5, 1980, false),
                      (15, 0, 1980, false), (15, 13, 1980, false), (31, 1, 1980, true), (31, 4, 1980, false),
                      (29, 2, 2024, true), (29, 2, 2023, false), (1, 1, 3000, false)])
    func dictatedBirthDate(day: Int, month: Int, year: Int, isValid: Bool) {
        #expect((ProfileFields.birthDate(day: day, month: month, year: year) != nil) == isValid)
    }

    @Test("La fecha en formato de la IA necesita año, mes y día")
    func isoBirthDate() {
        #expect(ProfileFields.birthDate(iso: "1958-03-14") == ProfileFields.birthDate(day: 14, month: 3, year: 1958))
        #expect(ProfileFields.birthDate(iso: "1958-03") == nil)
        #expect(ProfileFields.birthDate(iso: "") == nil)
    }

    @Test("Las listas quitan vacíos y repetidos, y el \"Sin…\" solo se queda si no hay nada más")
    func cleanList() {
        let none = MedicalProfile.noAllergies
        #expect(MedicalProfile.cleanList([]) == [])
        #expect(MedicalProfile.cleanList(["  ", ""]) == [])
        #expect(MedicalProfile.cleanList(["Polen", " polen ", "POLEN"]) == ["Polen"])
        #expect(MedicalProfile.cleanList([none], none: none) == [none])
        #expect(MedicalProfile.cleanList([none, "Polen"], none: none) == ["Polen"])
    }

    @Test("Se pueden registrar hasta 10 familiares")
    func dependentLimit() async {
        func viewModel(count: Int) async -> DependentProfilesViewModel {
            let dependents = (0..<count).map { _ in DependentProfile(relationship: "Hijo") }
            let cache = DependentProfilesCache(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
            let viewModel = DependentProfilesViewModel(service: MockDependentProfilesService(dependents: dependents), cache: cache)
            await viewModel.load()
            return viewModel
        }
        #expect(await viewModel(count: 0).canAddMore)
        #expect(await viewModel(count: DependentProfile.maxDependents - 1).canAddMore)
        #expect(await !viewModel(count: DependentProfile.maxDependents).canAddMore)
    }

    // MARK: - Family

    @Test("Una invitación acepta un celular de 10 dígitos o un correo completo",
          arguments: [("8112345678", true), ("811234567", false), ("81123456789", false), ("81 1234 5678", true),
                      ("a@b.c", true), ("@b.c", false), ("a@b", false), ("a b@c.d", false), ("a@b@c.d", false), ("", false)])
    func invitationContact(contact: String, isValid: Bool) {
        let viewModel = FamilyViewModel(service: MockFamilyService(), locationProvider: FixedLocationProvider())
        #expect((viewModel.validateInvitation(name: "Pedro", contact: contact) == nil) == isValid)
    }

    @Test("Una invitación necesita nombre")
    func invitationName() {
        let viewModel = FamilyViewModel(service: MockFamilyService(), locationProvider: FixedLocationProvider())
        #expect(viewModel.validateInvitation(name: "  ", contact: "8112345678") == "Escribe su nombre")
        #expect(viewModel.validateInvitation(name: "P", contact: "8112345678") == nil)
    }

    @Test("El teléfono de un familiar se separa en grupos solo con 10 dígitos")
    func memberPhoneFormat() {
        #expect(member("Ana López", .ok, phone: "8112345678").formattedPhone == "81 1234 5678")
        #expect(member("Ana López", .ok, phone: "811234567").formattedPhone == "811234567")
        #expect(member("Ana López", .ok).formattedPhone == nil)
    }

    @Test("El resumen de la familia concuerda con una, dos o tres personas")
    func summaryPlurals() {
        let names = ["Ana López", "Jorge López", "Lucía López"]
        func summary(_ count: Int, _ status: MemberStatus) -> String {
            RuleBasedFamilySummarizer.text(for: Family(members: names.prefix(count).map { member($0, status) }))
        }
        #expect(summary(1, .needHelp).hasPrefix("Ana necesita ayuda."))
        #expect(summary(2, .needHelp).hasPrefix("Ana y Jorge necesitan ayuda."))
        #expect(summary(3, .needHelp).hasPrefix("Ana, Jorge y Lucía necesitan ayuda."))
        #expect(summary(1, .waiting).hasPrefix("Ana no ha contestado."))
        #expect(summary(2, .waiting).hasPrefix("Ana y Jorge no han contestado."))
        #expect(summary(1, .ok) == "Ana está bien. Toda tu familia está bien.")
        #expect(summary(3, .ok) == "Ana, Jorge y Lucía están bien. Toda tu familia está bien.")
    }

    // MARK: - Learn

    @Test("La duración de una lección se muestra desde 1 segundo",
          arguments: [(-1, nil), (0, nil), (1, "0:01"), (59, "0:59"), (60, "1:00"), (61, "1:01"), (3600, "60:00")] as [(Int, String?)])
    func lessonDuration(seconds: Int, text: String?) throws {
        #expect(try lesson(seconds: seconds).duration == text)
    }

    @Test("El id de un video de YouTube tiene exactamente 11 caracteres",
          arguments: [("7SBBka5fwW", false), ("7SBBka5fwW8", true), ("7SBBka5fwW8x", false), ("7SBBka5fw 8", false)])
    func videoIDLength(id: String, isValid: Bool) {
        #expect((YouTubeVideo("https://youtu.be/\(id)") != nil) == isValid)
    }

    // MARK: - Alerts

    @Test("Un reporte vecinal necesita un título que no sean solo espacios")
    func communityReportTitle() async {
        let viewModel = AlertsViewModel(service: MockAlertsService())
        await viewModel.load()
        #expect(await !viewModel.publish(category: .fire, title: "  \n "))
        #expect(await viewModel.publish(category: .fire, title: "A"))
    }
}
