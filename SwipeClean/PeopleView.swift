import SwiftUI
import Contacts
import UniformTypeIdentifiers
import CryptoKit
import Security
import CommonCrypto
import UIKit

private enum PeopleError: LocalizedError {
    case fullAccess, invalid, archive, unsafeMerge, changed
    var errorDescription: String? {
        switch self {
        case .fullAccess: AppLanguage.localized("Full contacts access is required")
        case .invalid: AppLanguage.localized("The selected item is no longer available")
        case .archive: AppLanguage.localized("Unable to open contact archive")
        case .changed: AppLanguage.localized("An item changed. Refresh and review again.")
        case .unsafeMerge: AppLanguage.localized("These contacts contain conflicting details. Review them in Contacts.")
        }
    }
}
private enum ContactVault {
    static let service = "com.talhaates.dustlet.contacts"
    static func key() throws -> SymmetricKey {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "archive-key"]
        var result: CFTypeRef?
        var read = query
        read[kSecReturnData as String] = true
        let status = SecItemCopyMatching(read as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 { return SymmetricKey(data: data) }
        guard status == errSecItemNotFound else { throw PeopleError.archive }
        let key = SymmetricKey(size: .bits256)
        var add = query
        add[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw PeopleError.archive }
        return key
    }
    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ContactVault", isDirectory: true)
    }
    static func archive(_ data: Data) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let sealed = try AES.GCM.seal(data, using: key()).combined else { throw PeopleError.archive }
        let url = directory.appendingPathComponent("contacts-" + UUID().uuidString + ".dustlet")
        try sealed.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
    static func read(_ url: URL) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: Data(contentsOf: url)), using: key())
    }
    static func list() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey])) ?? []).filter { $0.pathExtension == "dustlet" }.sorted {
            ((try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast)
        }
    }
}
private enum PeopleFilter: String, CaseIterable, Identifiable {
    case all, incomplete, samePhone, duplicates
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .all: "All contacts"
        case .incomplete: "Incomplete contacts"
        case .samePhone: "Same phone number"
        case .duplicates: "Possible duplicate contacts"
        }
    }
}
private enum PhoneFormat: String, CaseIterable, Identifiable {
    case compact, turkey, northAmerica
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .compact: "Remove separators"
        case .turkey: "Türkiye (+90)"
        case .northAmerica: "US / Canada (+1)"
        }
    }
    func convert(_ value: String) -> String? {
        guard let digits = PeopleStore.digits(value) else { return nil }
        let raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.dropFirst().allSatisfy({ $0 != "+" }), !digits.hasPrefix("00") else { return nil }
        if self == .compact { return digits }
        let number: String
        let prefix: String
        switch self {
        case .compact: return digits
        case .turkey:
            prefix = "+90"
            if digits.hasPrefix("+90"), digits.count == 13 { number = String(digits.dropFirst(3)) }
            else if digits.hasPrefix("0"), digits.count == 11 { number = String(digits.dropFirst()) }
            else if !digits.hasPrefix("+"), digits.count == 10 { number = digits }
            else { return nil }
            guard let first = number.first, "23458".contains(first) else { return nil }
        case .northAmerica:
            prefix = "+1"
            if digits.hasPrefix("+1"), digits.count == 12 { number = String(digits.dropFirst(2)) }
            else if digits.hasPrefix("1"), digits.count == 11 { number = String(digits.dropFirst()) }
            else if !digits.hasPrefix("+"), digits.count == 10 { number = digits }
            else { return nil }
            guard let first = number.first, "23456789".contains(first), "23456789".contains(number[number.index(number.startIndex, offsetBy: 3)]) else { return nil }
        }
        return prefix + number
    }
}
private struct PersonGroup: Identifiable {
    let id: String
    let people: [CNContact]
}
@MainActor private final class PeopleStore: ObservableObject {
    let store = CNContactStore()
    @Published var contacts: [CNContact] = []
    @Published var groups: [CNGroup] = []
    @Published var status = CNContactStore.authorizationStatus(for: .contacts)
    @Published var error: String?
    @Published var archives: [URL] = ContactVault.list()
    static let keys: [CNKeyDescriptor] = [
        CNContactVCardSerialization.descriptorForRequiredKeys(),
        CNContactIdentifierKey as CNKeyDescriptor, CNContactGivenNameKey as CNKeyDescriptor,
        CNContactFamilyNameKey as CNKeyDescriptor, CNContactOrganizationNameKey as CNKeyDescriptor,
        CNContactPhoneNumbersKey as CNKeyDescriptor, CNContactEmailAddressesKey as CNKeyDescriptor,
        CNContactFormatter.descriptorForRequiredKeys(for: .fullName)
    ]
    var readable: Bool { status == .authorized || status == .limited }
    var full: Bool { status == .authorized }
    func request() async {
        do { _ = try await store.requestAccess(for: .contacts); reload() }
        catch { self.error = error.localizedDescription }
    }
    func reload() {
        status = CNContactStore.authorizationStatus(for: .contacts)
        guard readable else { contacts = []; groups = []; return }
        do {
            let request = CNContactFetchRequest(keysToFetch: Self.keys)
            request.unifyResults = false
            var result: [CNContact] = []
            try store.enumerateContacts(with: request) { contact, _ in result.append(contact) }
            contacts = result.sorted { Self.name($0).localizedStandardCompare(Self.name($1)) == .orderedAscending }
            groups = full ? try store.groups(matching: nil) : []
            archives = ContactVault.list()
        } catch { self.error = error.localizedDescription }
    }
    static func name(_ c: CNContact) -> String {
        let name = CNContactFormatter.string(from: c, style: .fullName) ?? ""
        return name.isEmpty ? (c.organizationName.isEmpty ? AppLanguage.localized("Unnamed contact") : c.organizationName) : name
    }
    nonisolated static func digits(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) || "+-(). ".unicodeScalars.contains($0) }) else { return nil }
        let digits = trimmed.compactMap { $0.wholeNumberValue }.map(String.init).joined()
        guard digits.count >= 7, digits.count <= 15 else { return nil }
        return (trimmed.hasPrefix("+") ? "+" : "") + digits
    }
    func groupsFor(_ filter: PeopleFilter) -> [PersonGroup] {
        var map: [String: [CNContact]] = [:]
        for c in contacts {
            let numbers = Set(c.phoneNumbers.compactMap { Self.digits($0.value.stringValue) })
            let emails = Set(c.emailAddresses.map { ($0.value as String).trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty })
            let name = (c.givenName + " " + c.familyName).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let keys = filter == .samePhone ? numbers.map { "p:" + $0 } : numbers.map { "p:" + $0 } + emails.map { "e:" + $0 } + (name.isEmpty ? [] : ["n:" + name])
            for key in keys { map[key, default: []].append(c) }
        }
        return map.filter { $0.value.count > 1 }.map { PersonGroup(id: $0.key, people: $0.value) }.sorted { $0.id < $1.id }
    }
    func filtered(_ filter: PeopleFilter) -> [CNContact] {
        switch filter {
        case .all: contacts
        case .incomplete: contacts.filter { ($0.givenName.isEmpty && $0.familyName.isEmpty && $0.organizationName.isEmpty) || ($0.phoneNumbers.isEmpty && $0.emailAddresses.isEmpty) }
        case .samePhone, .duplicates:
            { let ids = Set(groupsFor(filter).flatMap { $0.people.map(\.identifier) }); return contacts.filter { ids.contains($0.identifier) } }()
        }
    }
    func current(_ id: String, expected: CNContact? = nil) throws -> CNContact {
        guard full, CNContactStore.authorizationStatus(for: .contacts) == .authorized else { throw PeopleError.fullAccess }
        guard let item = contacts.first(where: { $0.identifier == id }) else { throw PeopleError.invalid }
        let predicate = CNContact.predicateForContacts(withIdentifiers: [item.identifier])
        let request = CNContactFetchRequest(keysToFetch: Self.keys)
        request.predicate = predicate; request.unifyResults = false
        var value: CNContact?
        try store.enumerateContacts(with: request) { contact, _ in value = contact }
        guard let value else { throw PeopleError.invalid }
        if let expected, try Self.signature(value) != Self.signature(expected) { throw PeopleError.changed }
        return value
    }
    func backup(_ list: [CNContact]) throws {
        guard !list.isEmpty else { return }
        _ = try ContactVault.archive(CNContactVCardSerialization.data(with: list))
        archives = ContactVault.list()
    }
    func remove(_ ids: Set<String>, expected: [CNContact]) throws {
        let snapshots = Dictionary(uniqueKeysWithValues: expected.map { ($0.identifier, $0) })
        let values = try ids.sorted().map { id in
            guard let snapshot = snapshots[id] else { throw PeopleError.changed }
            return try current(id, expected: snapshot)
        }
        try backup(values)
        let request = CNSaveRequest()
        for c in values {
            guard let mutable = c.mutableCopy() as? CNMutableContact else { throw PeopleError.invalid }
            request.delete(mutable)
        }
        try store.execute(request); reload()
    }
    func normalize(_ ids: Set<String>, format: PhoneFormat, expected: [CNContact]) throws {
        let snapshots = Dictionary(uniqueKeysWithValues: expected.map { ($0.identifier, $0) })
        let values = try ids.sorted().map { id in
            guard let snapshot = snapshots[id] else { throw PeopleError.changed }
            return try current(id, expected: snapshot)
        }
        try backup(values)
        let request = CNSaveRequest()
        for c in values {
            guard let mutable = c.mutableCopy() as? CNMutableContact else { throw PeopleError.invalid }
            mutable.phoneNumbers = c.phoneNumbers.map { number in
                guard let clean = format.convert(number.value.stringValue) else { return number }
                return number.settingValue(CNPhoneNumber(stringValue: clean))
            }
            request.update(mutable)
        }
        try store.execute(request); reload()
    }
    // Only merge vCard-equivalent duplicates, ignoring UID and revision. Preserve all other fields.
    // Contacts with complementary or conflicting fields are intentionally not destructively merged.
    static func signature(_ c: CNContact) throws -> [String] {
        let data = try CNContactVCardSerialization.data(with: [c])
        let text = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r\n ", with: "").replacingOccurrences(of: "\r\n\t", with: "")
        return text.components(separatedBy: .newlines).filter {
            let key = $0.uppercased()
            return !key.hasPrefix("UID:") && !key.hasPrefix("REV:") && !key.isEmpty
        }.sorted()
    }
    // Union labeled phone/email fields only if all other exported fields agree.
    static func mergePreview(_ list: [CNContact], keep: String) throws -> CNMutableContact {
        guard list.count > 1, let first = list.first(where: { $0.identifier == keep }),
              let merged = first.mutableCopy() as? CNMutableContact else { throw PeopleError.invalid }
        func baseSignature(_ c: CNContact) throws -> [String] {
            guard let copy = c.mutableCopy() as? CNMutableContact else { throw PeopleError.invalid }
            copy.phoneNumbers = []; copy.emailAddresses = []
            return try signature(copy)
        }
        let base = try baseSignature(first)
        guard try list.allSatisfy({ try baseSignature($0) == base }) else { throw PeopleError.unsafeMerge }
        var phones = first.phoneNumbers
        var emails = first.emailAddresses
        for c in list where c.identifier != keep {
            for number in c.phoneNumbers where !phones.contains(where: { $0.label == number.label && $0.value.stringValue == number.value.stringValue }) {
                phones.append(CNLabeledValue(label: number.label, value: number.value))
            }
            for email in c.emailAddresses where !emails.contains(where: { $0.label == email.label && $0.value == email.value }) {
                emails.append(CNLabeledValue(label: email.label, value: email.value))
            }
        }
        merged.phoneNumbers = phones; merged.emailAddresses = emails
        guard try baseSignature(merged) == base else { throw PeopleError.unsafeMerge }
        return merged
    }
    func merge(_ expected: [CNContact], keep: String) throws {
        let list = try expected.map { try current($0.identifier, expected: $0) }
        let merged = try Self.mergePreview(list, keep: keep)
        let removing = list.filter { $0.identifier != keep }
        let containers = try list.map { c in
            try store.containers(matching: CNContainer.predicateForContainerOfContact(withIdentifier: c.identifier)).first?.identifier
        }
        guard let firstContainer = containers.first ?? nil, containers.allSatisfy({ $0 == firstContainer }) else { throw PeopleError.unsafeMerge }
        // Reject linked contacts: deleting one backing record may alter a unified person.
        for c in list {
            let unified = try store.unifiedContact(withIdentifier: c.identifier, keysToFetch: Self.keys)
            guard try Self.signature(unified) == Self.signature(c) else { throw PeopleError.unsafeMerge }
        }
        let request = CNSaveRequest()
        let removedIDs = Set(removing.map(\.identifier))
        for group in try store.groups(matching: nil) {
            let ids = try members(group)
            if !removedIDs.isDisjoint(with: ids) && !ids.contains(keep) { request.addMember(merged, to: group) }
        }
        try backup(list)
        request.update(merged)
        for c in removing {
            guard let mutable = c.mutableCopy() as? CNMutableContact else { throw PeopleError.invalid }
            request.delete(mutable)
        }
        try store.execute(request); reload()
    }
    func exportVCF() throws -> URL {
        guard readable, !contacts.isEmpty else { throw PeopleError.invalid }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Dustlet-contacts-" + UUID().uuidString + ".vcf")
        try CNContactVCardSerialization.data(with: contacts).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
    func restore(_ data: Data) throws {
        guard full, CNContactStore.authorizationStatus(for: .contacts) == .authorized else { throw PeopleError.fullAccess }
        let imported = try CNContactVCardSerialization.contacts(with: data)
        guard !imported.isEmpty, imported.count <= 5000 else { throw PeopleError.invalid }
        let fresh = CNContactFetchRequest(keysToFetch: Self.keys)
        fresh.unifyResults = false
        var currentContacts: [CNContact] = []
        try store.enumerateContacts(with: fresh) { item, _ in currentContacts.append(item) }
        let existing = Set(try currentContacts.map { try Self.signature($0).joined(separator: "\n") })
        var seen = existing
        let request = CNSaveRequest()
        var count = 0
        for c in imported {
            let sign = try Self.signature(c).joined(separator: "\n")
            guard seen.insert(sign).inserted else { continue }
            guard let mutable = c.mutableCopy() as? CNMutableContact else { throw PeopleError.invalid }
            request.add(mutable, toContainerWithIdentifier: nil); count += 1
        }
        if count > 0 { try store.execute(request) }
        reload()
    }
    func editGroup(_ id: String?, name: String) throws {
        guard full, CNContactStore.authorizationStatus(for: .contacts) == .authorized else { throw PeopleError.fullAccess }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PeopleError.invalid }
        let req = CNSaveRequest()
        if let id {
            guard let group = try store.groups(matching: CNGroup.predicateForGroups(withIdentifiers: [id])).first,
                  let mutable = group.mutableCopy() as? CNMutableGroup else { throw PeopleError.invalid }
            mutable.name = name; req.update(mutable)
        } else {
            let group = CNMutableGroup(); group.name = name; req.add(group, toContainerWithIdentifier: nil)
        }
        try store.execute(req); reload()
    }
    func members(_ group: CNGroup) throws -> Set<String> {
        let request = CNContactFetchRequest(keysToFetch: [CNContactIdentifierKey as CNKeyDescriptor])
        request.unifyResults = false
        request.predicate = CNContact.predicateForContactsInGroup(withIdentifier: group.identifier)
        var ids = Set<String>()
        try store.enumerateContacts(with: request) { c, _ in ids.insert(c.identifier) }
        return ids
    }
    func membership(_ group: CNGroup, desired: Set<String>) throws {
        guard full, CNContactStore.authorizationStatus(for: .contacts) == .authorized, let currentGroup = try store.groups(matching: CNGroup.predicateForGroups(withIdentifiers: [group.identifier])).first else { throw PeopleError.invalid }
        let old = try members(currentGroup)
        let request = CNSaveRequest()
        for id in desired.subtracting(old) { request.addMember(try current(id), to: currentGroup) }
        for id in old.subtracting(desired) { request.removeMember(try current(id), from: currentGroup) }
        try store.execute(request); reload()
    }
}
struct PeopleView: View {
    @StateObject private var model = PeopleStore()
    @Environment(\.dismiss) private var dismiss
    @State private var filter: PeopleFilter = .all
    @State private var showSwipe = false
    @State private var export: URL?
    @State private var importVCF = false
    @State private var importData: Data?
    @State private var confirmImport = false
    @State private var showGroups = false
    @State private var showNormalize = false
    @State private var normalizeIDs = Set<String>()
    @State private var normalizeSnapshot: [CNContact] = []
    @State private var phoneFormat: PhoneFormat = .compact
    @State private var confirmNormalize = false
    @State private var portableArchive = false
    @State private var showMerge = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var mergeGroup: PersonGroup?
    @State private var keepID = ""
    @State private var showArchive = false
    @State private var archiveToDelete: URL?
    @State private var confirmArchiveDelete = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    DustletModuleHeader(symbol: "person.crop.circle", title: "People", subtitle: "Review contacts, organize groups and protect your address book.")
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                if model.readable {
                    Section {
                        LabeledContent("Contacts", value: model.contacts.count.formatted())
                        if !model.full { Text("Limited access: editing and restore require full access.").font(.caption).foregroundStyle(.secondary) }
                        Picker("Media category", selection: $filter) { ForEach(PeopleFilter.allCases) { Text($0.title).tag($0) } }
                        Button { showSwipe = true } label: { Label("Swipe contacts", systemImage: "person.crop.rectangle.stack") }
                        if filter == .samePhone || filter == .duplicates {
                            ForEach(model.groupsFor(filter)) { group in
                                Button { mergeGroup = group; keepID = group.people.first?.identifier ?? "" } label: {
                                    VStack(alignment: .leading) {
                                        ForEach(group.people, id: \.identifier) { c in Text(PeopleStore.name(c)) }
                                        Text("\(group.people.count) items").font(.caption).foregroundStyle(.secondary)
                                    }
                                }.disabled(!model.full)
                            }
                        } else {
                            LabeledContent("Matching contacts", value: model.filtered(filter).count.formatted())
                        }
                    } header: { Text("People") }
                    Section {
                        Button { normalizeIDs = []; normalizeSnapshot = model.contacts; showNormalize = true } label: { Label("Format phone numbers", systemImage: "phone") }.disabled(!model.full)
                        Button { showGroups = true } label: { Label("Contact groups", systemImage: "person.3") }.disabled(!model.full)
                    }
                    Section {
                        Button("Prepare VCF backup") { perform { if let export { try? FileManager.default.removeItem(at: export) }; export = try model.exportVCF() } }
                        if let export { ShareLink(item: export) { Label("Share VCF backup", systemImage: "square.and.arrow.up") } }
                        Button("Restore VCF backup") { importVCF = true }.disabled(!model.full)
                        Button("Create encrypted archive") { perform { try model.backup(model.contacts) } }
                        Button("Encrypted archives") { showArchive = true }
                        Button("Portable encrypted backup") { portableArchive = true }
                        Text("Local archives use a device-only key. Portable encrypted backups use your password. vCard backups do not include every account-specific field.").font(.caption).foregroundStyle(.secondary)
                    } header: { Text("Contact backup") }
                } else {
                    Section {
                        Text("Allow contacts access to review your address book.")
                        Button("Allow contacts access") {
                            if model.status == .notDetermined { Task { await model.request() } }
                            else if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                }
            }.navigationTitle("People").toolbar { Button("Done") { dismiss() } }
                .onAppear { model.reload() }
                .onChange(of: scenePhase) { _, phase in if phase == .active { model.reload() } }
                .sheet(isPresented: $showSwipe) { PeopleSwipe(model: model, items: model.filtered(filter)) }
                .sheet(isPresented: $showGroups) { ContactGroupsView(model: model) }
                .sheet(isPresented: $portableArchive) { PortableContactBackupView(model: model) }
                .sheet(isPresented: $showNormalize) {
                    NavigationStack {
                        List {
                            Text("Choose a numbering region only for contacts you know belong to it. Extensions and ambiguous numbers are left unchanged.").font(.caption)
                            Picker("Phone format", selection: $phoneFormat) { ForEach(PhoneFormat.allCases) { Text($0.title).tag($0) } }
                                .onChange(of: phoneFormat) { _, _ in normalizeIDs = [] }
                            ForEach(normalizeSnapshot.filter { c in c.phoneNumbers.contains { p in phoneFormat.convert(p.value.stringValue).map { $0 != p.value.stringValue } ?? false } }, id: \.identifier) { c in
                                Button { if normalizeIDs.contains(c.identifier) { normalizeIDs.remove(c.identifier) } else { normalizeIDs.insert(c.identifier) } } label: {
                                    VStack(alignment: .leading) {
                                        Label(PeopleStore.name(c), systemImage: normalizeIDs.contains(c.identifier) ? "checkmark.circle.fill" : "circle")
                                        ForEach(c.phoneNumbers, id: \.identifier) { p in
                                            if let clean = phoneFormat.convert(p.value.stringValue), clean != p.value.stringValue { Text(p.value.stringValue + " → " + clean).font(.caption).foregroundStyle(.secondary) }
                                        }
                                    }.foregroundStyle(.primary)
                                }
                            }
                            Button("Apply selected formatting") { confirmNormalize = true }.disabled(normalizeIDs.isEmpty)
                        }.navigationTitle("Format phone numbers").toolbar { Button("Done") { showNormalize = false } }
                            .confirmationDialog("Apply phone number changes?", isPresented: $confirmNormalize, titleVisibility: .visible) {
                                Button("Apply selected formatting") { perform { try model.normalize(normalizeIDs, format: phoneFormat, expected: normalizeSnapshot); showNormalize = false } }
                                Button("Cancel", role: .cancel) {}
                            }
                            .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
                    }
                }
                .sheet(item: $mergeGroup) { group in
                    NavigationStack {
                        List {
                            Text("Phone numbers and email addresses can be combined when other exported details agree. Conflicts and different accounts are blocked. A protected backup is created first.").font(.footnote)
                            Picker("Keep contact", selection: $keepID) { ForEach(group.people, id: \.identifier) { c in Text(PeopleStore.name(c)).tag(c.identifier) } }
                            ForEach(group.people, id: \.identifier) { c in
                                VStack(alignment: .leading) {
                                    Text(PeopleStore.name(c)).font(.headline)
                                    ForEach(c.phoneNumbers, id: \.identifier) { Text($0.value.stringValue) }
                                    ForEach(c.emailAddresses, id: \.identifier) { Text($0.value as String) }
                                }
                            }
                            if let merged = try? PeopleStore.mergePreview(group.people, keep: keepID) {
                                Section("Merged contact preview") {
                                    Text(PeopleStore.name(merged)).font(.headline)
                                    ForEach(merged.phoneNumbers, id: \.identifier) { Text($0.value.stringValue) }
                                    ForEach(merged.emailAddresses, id: \.identifier) { Text($0.value as String) }
                                }
                                Button("Merge selected contacts", role: .destructive) { showMerge = true }
                            } else { Text("These contacts contain conflicting details. Review them in Contacts.").foregroundStyle(.secondary) }
                        }.navigationTitle("Possible duplicate contacts").toolbar { Button("Done") { mergeGroup = nil } }
                            .confirmationDialog("Merge selected contacts?", isPresented: $showMerge, titleVisibility: .visible) {
                                Button("Merge selected contacts", role: .destructive) { perform { try model.merge(group.people, keep: keepID); mergeGroup = nil } }
                                Button("Cancel", role: .cancel) {}
                            }
                            .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
                    }
                }
                .sheet(isPresented: $showArchive) {
                    NavigationStack {
                        List {
                            if model.archives.isEmpty { Text("No encrypted archives") }
                            ForEach(model.archives, id: \.self) { url in
                                Button { perform { importData = try ContactVault.read(url); showArchive = false; confirmImport = true } } label: {
                                    VStack(alignment: .leading) {
                                        Text("Encrypted contact archive")
                                        if let date = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate { Text(date, style: .date).font(.caption) }
                                    }
                                }.disabled(!model.full)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) { archiveToDelete = url; confirmArchiveDelete = true } label: { Label("Delete archive", systemImage: "trash") }
                                }
                            }
                        }.navigationTitle("Encrypted archives").toolbar { Button("Done") { showArchive = false } }
                            .confirmationDialog("Permanently delete this archive?", isPresented: $confirmArchiveDelete, titleVisibility: .visible) {
                                Button("Delete archive", role: .destructive) { perform { if let url = archiveToDelete, model.archives.contains(url) { try FileManager.default.removeItem(at: url); model.archives = ContactVault.list() }; archiveToDelete = nil } }
                                Button("Cancel", role: .cancel) { archiveToDelete = nil }
                            }
                            .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
                    }
                }
                .fileImporter(isPresented: $importVCF, allowedContentTypes: [.vCard]) { result in
                    perform {
                        let url = try result.get()
                        let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
                        guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 20_000_000 else { throw PeopleError.invalid }
                        importData = try Data(contentsOf: url); confirmImport = true
                    }
                }
                .confirmationDialog("Restore contacts as new entries?", isPresented: $confirmImport, titleVisibility: .visible) {
                    Button("Restore contacts") { perform { if let importData { try model.restore(importData) }; importData = nil } }
                    Button("Cancel", role: .cancel) { importData = nil }
                } message: { Text("Exact existing entries are skipped. Other entries may be added as duplicates.") }
                .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
        }.onDisappear { if let export { try? FileManager.default.removeItem(at: export) } }
    }
    private func perform(_ action: () throws -> Void) { do { try action() } catch { model.error = error.localizedDescription } }
}
private struct PeopleSwipe: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var model: PeopleStore
    let items: [CNContact]
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var marked = Set<String>()
    @State private var offset: CGFloat = 0
    @State private var confirm = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                ProgressView(value: Double(index), total: Double(max(1, items.count)))
                if index < items.count {
                    let c = items[index]
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill").font(.system(size: 72)).foregroundStyle(DustletBrand.indigo)
                        Text(PeopleStore.name(c)).font(.title.bold())
                        ForEach(c.phoneNumbers, id: \.identifier) { Text($0.value.stringValue) }
                        ForEach(c.emailAddresses, id: \.identifier) { Text($0.value as String) }
                    }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 28))
                        .offset(x: offset)
                        .gesture(DragGesture().onChanged { offset = $0.translation.width }.onEnded { value in
                            if value.translation.width < -85 && model.full { next(true) }
                            else if value.translation.width > 85 { next(false) }
                            else { withAnimation(.spring) { offset = 0 } }
                        })
                    HStack {
                        Button("Delete", role: .destructive) { next(true) }.buttonStyle(.bordered).disabled(!model.full)
                        Spacer()
                        Button("Keep") { next(false) }.buttonStyle(.borderedProminent)
                    }
                } else { ContentUnavailableView("All caught up!", systemImage: "checkmark.seal") }
                if index > 0 { Button("Undo") { index -= 1; marked.remove(items[index].identifier) } }
                if !marked.isEmpty {
                    ForEach(items.filter { marked.contains($0.identifier) }, id: \.identifier) { c in
                        Button { marked.remove(c.identifier) } label: { Label(PeopleStore.name(c), systemImage: "minus.circle") }.font(.caption)
                    }
                    Button("Remove marked contacts", role: .destructive) { confirm = true }.buttonStyle(.borderedProminent).tint(.red)
                }
            }.padding().navigationTitle("Swipe contacts").toolbar { Button("Done") { dismiss() } }
                .confirmationDialog("Remove marked contacts?", isPresented: $confirm, titleVisibility: .visible) {
                    Button("Remove marked contacts", role: .destructive) {
                        do { try model.remove(marked, expected: items); marked.removeAll(); dismiss() } catch { model.error = error.localizedDescription }
                    }
                    Button("Cancel", role: .cancel) {}
                }
                .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
        }
    }
    private func next(_ remove: Bool) {
        guard index < items.count else { return }
        if remove { marked.insert(items[index].identifier) }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { index += 1; offset = 0 }
    }
}
private struct ContactGroupsView: View {
    @ObservedObject var model: PeopleStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var editing: String?
    @State private var selected: CNGroup?
    @State private var members = Set<String>()
    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Group name", text: $name)
                    Button(editing == nil ? "Create group" : "Rename group") {
                        do { try model.editGroup(editing, name: name); name = ""; editing = nil }
                        catch { model.error = error.localizedDescription }
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ForEach(model.groups, id: \.identifier) { group in
                    Section(group.name) {
                        Button("Rename group") { editing = group.identifier; name = group.name }
                        Button("Edit members") {
                            do { members = try model.members(group); selected = group } catch { model.error = error.localizedDescription }
                        }
                    }
                }
            }.navigationTitle("Contact groups").toolbar { Button("Done") { dismiss() } }
                .sheet(isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })) {
                    if let group = selected {
                        NavigationStack {
                            List(model.contacts, id: \.identifier) { c in
                                Button {
                                    if members.contains(c.identifier) { members.remove(c.identifier) } else { members.insert(c.identifier) }
                                } label: { Label(PeopleStore.name(c), systemImage: members.contains(c.identifier) ? "checkmark.circle.fill" : "circle") }
                            }.navigationTitle(group.name).toolbar {
                                Button("Save") {
                                    do { try model.membership(group, desired: members); selected = nil } catch { model.error = error.localizedDescription }
                                }
                            }
                            .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
                        }
                    }
                }
                .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
        }
    }
}

private enum PortableArchive {
    // Version 1: 8-byte magic, 16-byte salt, CryptoKit combined nonce/ciphertext/tag.
    // PBKDF2-HMAC-SHA256 (600,000 rounds), AES-256-GCM with header authentication.
    static let magic = Data("DUSTLET1".utf8)
    static let limit = 20_000_000
    private static func key(_ password: String, salt: Data) throws -> SymmetricKey {
        let secret = Data(password.utf8)
        guard !secret.isEmpty, secret.count <= 4096, salt.count == 16 else { throw PeopleError.archive }
        var bytes = Data(repeating: 0, count: 32)
        let status = bytes.withUnsafeMutableBytes { output in
            secret.withUnsafeBytes { input in
                salt.withUnsafeBytes { random in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                        input.bindMemory(to: Int8.self).baseAddress, secret.count,
                        random.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000,
                        output.bindMemory(to: UInt8.self).baseAddress, 32)
                }
            }
        }
        guard status == kCCSuccess else { throw PeopleError.archive }
        return SymmetricKey(data: bytes)
    }
    static func seal(_ data: Data, password: String) throws -> Data {
        guard !data.isEmpty, data.count <= limit else { throw PeopleError.invalid }
        var salt = Data(repeating: 0, count: 16)
        let status = salt.withUnsafeMutableBytes { bytes in
            SecRandomCopyBytes(kSecRandomDefault, 16, bytes.baseAddress!)
        }
        guard status == errSecSuccess else { throw PeopleError.archive }
        let header = magic + salt
        guard let combined = try AES.GCM.seal(data, using: key(password, salt: salt), authenticating: header).combined else { throw PeopleError.archive }
        return header + combined
    }
    static func open(_ data: Data, password: String) throws -> Data {
        guard data.count >= 52, data.count <= limit + 52, data.prefix(8) == magic else { throw PeopleError.archive }
        let header = Data(data.prefix(24))
        let salt = Data(header.suffix(16))
        let box = try AES.GCM.SealedBox(combined: Data(data.dropFirst(24)))
        return try AES.GCM.open(box, using: key(password, salt: salt), authenticating: header)
    }
}
private struct PortableContactBackupView: View {
    @ObservedObject var model: PeopleStore
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var repeatPassword = ""
    @State private var importPassword = ""
    @State private var encrypted: Data?
    @State private var imported: Data?
    @State private var names: [String] = []
    @State private var exportURL: URL?
    @State private var chooseFile = false
    @State private var busy = false
    @State private var confirmRestore = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Use a strong password. Dustlet cannot recover a forgotten backup password. Keep the exported file somewhere safe.").font(.footnote).foregroundStyle(.secondary)
                    SecureField("Backup password", text: $password).textContentType(.newPassword)
                    SecureField("Repeat password", text: $repeatPassword).textContentType(.newPassword)
                    Button("Prepare encrypted backup") { Task { await prepare() } }
                        .disabled(busy || password.count < 12 || password != repeatPassword || model.contacts.isEmpty)
                    if let exportURL {
                        ShareLink(item: exportURL) { Label("Share encrypted backup", systemImage: "square.and.arrow.up") }.disabled(busy)
                    }
                    if !model.full { Text("Only accessible contacts are included.").font(.caption).foregroundStyle(.secondary) }
                } header: { Text("Export") }
                Section {
                    Button("Choose encrypted backup") { chooseFile = true }.disabled(busy || !model.full)
                    if encrypted != nil {
                        SecureField("Backup password", text: $importPassword).textContentType(.password)
                        Button("Unlock and preview") { Task { await unlock() } }.disabled(busy || importPassword.isEmpty)
                    }
                    if imported != nil {
                        LabeledContent("Contacts", value: names.count.formatted())
                        ForEach(0..<min(names.count, 30), id: \.self) { index in Text(names[index]) }
                        if names.count > 30 { Text("Only the first 30 entries are shown.").font(.caption) }
                        Text("Restoring adds new entries; existing exact matches are skipped. Groups and account-specific data may not be restored.").font(.footnote).foregroundStyle(.secondary)
                        Button("Restore contacts") { confirmRestore = true }.disabled(busy || !model.full)
                    }
                } header: { Text("Import") }
                if busy { ProgressView() }
            }.navigationTitle("Portable encrypted backup")
                .toolbar { Button("Done") { dismiss() }.disabled(busy) }
                .interactiveDismissDisabled(busy)
                .fileImporter(isPresented: $chooseFile, allowedContentTypes: [.data]) { result in
                    do {
                        let url = try result.get()
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size >= 52, size <= PortableArchive.limit + 52 else { throw PeopleError.archive }
                        let data = try Data(contentsOf: url)
                        guard data.prefix(8) == PortableArchive.magic else { throw PeopleError.archive }
                        encrypted = data; imported = nil; names = []; importPassword = ""
                    } catch { self.error = AppLanguage.localized("Unable to open contact archive") }
                }
                .confirmationDialog("Restore contacts as new entries?", isPresented: $confirmRestore, titleVisibility: .visible) {
                    Button("Restore contacts") {
                        do { if let imported { try model.restore(imported) }; clearImport() }
                        catch { self.error = error.localizedDescription }
                    }
                    Button("Cancel", role: .cancel) {}
                }
                .alert("Operation failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        }.onDisappear {
            if let exportURL { try? FileManager.default.removeItem(at: exportURL) }
            password = ""; repeatPassword = ""; clearImport()
        }
    }
    @MainActor private func prepare() async {
        guard !busy, password.count >= 12, password == repeatPassword, model.readable else { return }
        busy = true; defer { busy = false }
        let secret = password
        do {
            model.reload()
            guard model.readable, !model.contacts.isEmpty else { throw PeopleError.invalid }
            let data = try CNContactVCardSerialization.data(with: model.contacts)
            let sealed = try await Task.detached(priority: .userInitiated) { try PortableArchive.seal(data, password: secret) }.value
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Dustlet-contacts-" + UUID().uuidString + ".dustletbackup")
            try sealed.write(to: url, options: [.atomic, .completeFileProtection])
            if let exportURL { try? FileManager.default.removeItem(at: exportURL) }
            exportURL = url; password = ""; repeatPassword = ""
        } catch { self.error = error.localizedDescription }
    }
    @MainActor private func unlock() async {
        guard let encrypted, !busy, !importPassword.isEmpty else { return }
        busy = true; defer { busy = false }
        let secret = importPassword
        imported = nil; names = []
        do {
            let data = try await Task.detached(priority: .userInitiated) { try PortableArchive.open(encrypted, password: secret) }.value
            let values = try CNContactVCardSerialization.contacts(with: data)
            guard !values.isEmpty, values.count <= 5000 else { throw PeopleError.invalid }
            names = values.map(PeopleStore.name)
            imported = data; importPassword = ""
        } catch { self.error = AppLanguage.localized("Incorrect password or damaged backup") }
    }
    private func clearImport() {
        encrypted = nil; imported = nil; names = []; importPassword = ""
    }
}
