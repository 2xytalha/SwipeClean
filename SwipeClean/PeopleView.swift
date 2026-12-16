import SwiftUI
import Contacts
import UniformTypeIdentifiers
import CryptoKit
import Security
import UIKit

private enum PeopleError: LocalizedError {
    case fullAccess, invalid, archive, unsafeMerge
    var errorDescription: String? {
        switch self {
        case .fullAccess: AppLanguage.localized("Full contacts access is required")
        case .invalid: AppLanguage.localized("The selected item is no longer available")
        case .archive: AppLanguage.localized("Unable to open contact archive")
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
    static func digits(_ raw: String) -> String? {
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
    func current(_ id: String) throws -> CNContact {
        guard full, CNContactStore.authorizationStatus(for: .contacts) == .authorized else { throw PeopleError.fullAccess }
        guard let item = contacts.first(where: { $0.identifier == id }) else { throw PeopleError.invalid }
        let predicate = CNContact.predicateForContacts(withIdentifiers: [item.identifier])
        let request = CNContactFetchRequest(keysToFetch: Self.keys)
        request.predicate = predicate; request.unifyResults = false
        var value: CNContact?
        try store.enumerateContacts(with: request) { contact, _ in value = contact }
        guard let value else { throw PeopleError.invalid }
        return value
    }
    func backup(_ list: [CNContact]) throws {
        guard !list.isEmpty else { return }
        _ = try ContactVault.archive(CNContactVCardSerialization.data(with: list))
        archives = ContactVault.list()
    }
    func remove(_ ids: Set<String>) throws {
        let values = try ids.sorted().map(current)
        try backup(values)
        let request = CNSaveRequest()
        for c in values {
            guard let mutable = c.mutableCopy() as? CNMutableContact else { throw PeopleError.invalid }
            request.delete(mutable)
        }
        try store.execute(request); reload()
    }
    func normalize(_ ids: Set<String>) throws {
        let values = try ids.sorted().map(current)
        try backup(values)
        let request = CNSaveRequest()
        for c in values {
            guard let mutable = c.mutableCopy() as? CNMutableContact else { throw PeopleError.invalid }
            mutable.phoneNumbers = c.phoneNumbers.map { number in
                guard let clean = Self.digits(number.value.stringValue) else { return number }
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
    func merge(_ ids: Set<String>, keep: String) throws {
        guard ids.count > 1, ids.contains(keep) else { throw PeopleError.invalid }
        let list = try ids.sorted().map(current)
        guard let first = list.first(where: { $0.identifier == keep }) else { throw PeopleError.invalid }
        let signature = try Self.signature(first)
        guard try list.allSatisfy({ try Self.signature($0) == signature }) else { throw PeopleError.unsafeMerge }
        let removing = ids.subtracting([keep])
        // Do not collapse cross-account entries or discard group membership.
        let containers = try list.map { c in
            try store.containers(matching: CNContainer.predicateForContainerOfContact(withIdentifier: c.identifier)).first?.identifier
        }
        guard let firstContainer = containers.first ?? nil, containers.allSatisfy({ $0 == firstContainer }) else { throw PeopleError.unsafeMerge }
        for group in try store.groups(matching: nil) {
            let ids = try members(group)
            if !removing.isDisjoint(with: ids) && !ids.contains(keep) { throw PeopleError.unsafeMerge }
        }
        try remove(removing)
    }
    func exportVCF() throws -> URL {
        guard readable, !contacts.isEmpty else { throw PeopleError.invalid }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Dustlet-contacts-" + UUID().uuidString + ".vcf")
        try CNContactVCardSerialization.data(with: contacts).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
    func restore(_ data: Data) throws {
        guard full else { throw PeopleError.fullAccess }
        let imported = try CNContactVCardSerialization.contacts(with: data)
        guard !imported.isEmpty, imported.count <= 5000 else { throw PeopleError.invalid }
        let existing = Set(try contacts.map { try Self.signature($0).joined(separator: "\n") })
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
        guard full, let currentGroup = try store.groups(matching: CNGroup.predicateForGroups(withIdentifiers: [group.identifier])).first else { throw PeopleError.invalid }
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
    @State private var showMerge = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var mergeGroup: PersonGroup?
    @State private var keepID = ""
    @State private var showArchive = false
    var body: some View {
        NavigationStack {
            List {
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
                        Button { normalizeIDs = []; showNormalize = true } label: { Label("Format phone numbers", systemImage: "phone") }.disabled(!model.full)
                        Button { showGroups = true } label: { Label("Contact groups", systemImage: "person.3") }.disabled(!model.full)
                    }
                    Section {
                        Button("Prepare VCF backup") { perform { if let export { try? FileManager.default.removeItem(at: export) }; export = try model.exportVCF() } }
                        if let export { ShareLink(item: export) { Label("Share VCF backup", systemImage: "square.and.arrow.up") } }
                        Button("Restore VCF backup") { importVCF = true }.disabled(!model.full)
                        Button("Create encrypted archive") { perform { try model.backup(model.contacts) } }
                        Button("Encrypted archives") { showArchive = true }
                        Text("Encrypted archives use a device-only key. Export VCF separately for transfer to another device. VCF does not include every account-specific field.").font(.caption).foregroundStyle(.secondary)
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
                .sheet(isPresented: $showNormalize) {
                    NavigationStack {
                        List {
                            Text("Only formatting characters are removed. Country codes and extensions are not guessed.").font(.caption)
                            ForEach(model.contacts.filter { c in c.phoneNumbers.contains { p in PeopleStore.digits(p.value.stringValue).map { $0 != p.value.stringValue } ?? false } }, id: \.identifier) { c in
                                Button { if normalizeIDs.contains(c.identifier) { normalizeIDs.remove(c.identifier) } else { normalizeIDs.insert(c.identifier) } } label: {
                                    VStack(alignment: .leading) {
                                        Label(PeopleStore.name(c), systemImage: normalizeIDs.contains(c.identifier) ? "checkmark.circle.fill" : "circle")
                                        ForEach(c.phoneNumbers, id: \.identifier) { p in
                                            if let clean = PeopleStore.digits(p.value.stringValue) { Text(p.value.stringValue + " → " + clean).font(.caption).foregroundStyle(.secondary) }
                                        }
                                    }.foregroundStyle(.primary)
                                }
                            }
                            Button("Apply selected formatting") { perform { try model.normalize(normalizeIDs); showNormalize = false } }.disabled(normalizeIDs.isEmpty)
                        }.navigationTitle("Format phone numbers").toolbar { Button("Done") { showNormalize = false } }
                    }
                }
                .sheet(item: $mergeGroup) { group in
                    NavigationStack {
                        List {
                            Text("Only identical exported contact details can be merged safely. A protected backup is created first.").font(.footnote)
                            Picker("Keep contact", selection: $keepID) { ForEach(group.people, id: \.identifier) { c in Text(PeopleStore.name(c)).tag(c.identifier) } }
                            ForEach(group.people, id: \.identifier) { c in
                                VStack(alignment: .leading) {
                                    Text(PeopleStore.name(c)).font(.headline)
                                    ForEach(c.phoneNumbers, id: \.identifier) { Text($0.value.stringValue) }
                                    ForEach(c.emailAddresses, id: \.identifier) { Text($0.value as String) }
                                }
                            }
                            Button("Merge identical contacts", role: .destructive) { showMerge = true }
                        }.navigationTitle("Possible duplicate contacts").toolbar { Button("Done") { mergeGroup = nil } }
                            .confirmationDialog("Merge selected contacts?", isPresented: $showMerge, titleVisibility: .visible) {
                                Button("Merge identical contacts", role: .destructive) { perform { try model.merge(Set(group.people.map(\.identifier)), keep: keepID); mergeGroup = nil } }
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
                            }
                        }.navigationTitle("Encrypted archives").toolbar { Button("Done") { showArchive = false } }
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
                        do { try model.remove(marked); marked.removeAll(); dismiss() } catch { model.error = error.localizedDescription }
                    }
                    Button("Cancel", role: .cancel) {}
                }
                .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
        }
    }
    private func next(_ remove: Bool) {
        guard index < items.count else { return }
        if remove { marked.insert(items[index].identifier) }
        withAnimation(.easeOut(duration: 0.18)) { index += 1; offset = 0 }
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
