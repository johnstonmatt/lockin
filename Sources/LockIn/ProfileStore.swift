import Foundation
import LockInCore

extension Store {
    func updateProfile(_ edit: (inout Profile) -> Void) {
        guard canEdit, let index = state.profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        edit(&state.profiles[index]); persist()
    }
    func select(_ id: UUID) { guard !active else { return }; state.selectedProfileID = id; persist() }
    func addProfile() {
        guard !active else { return }
        let new = Profile(name: "New profile", symbol: "sparkles")
        state.profiles.append(new); state.selectedProfileID = new.id; persist()
    }
    func deleteProfile() {
        guard canEdit, state.profiles.count > 1 else { return }
        let id = profile.id
        state.profiles.removeAll { $0.id == id }
        state.selectedProfileID = state.profiles[0].id; persist()
    }
    /// Why websites can't be removed right now, or nil when they can.
    var websiteRemovalLockedReason: String? {
        if active { return "Websites can be removed once this session ends. During a session, the list can only get stricter." }
        if !canEdit { return "This profile is password protected. Unlock it in Settings to remove websites." }
        return nil
    }
    /// During a session only a block list can grow, as it only gets stricter; otherwise the profile must be editable.
    var canAddWebsite: Bool { state.session.map { $0.profile.blockingMode == .block } ?? canEdit }
    func addWebsite(_ raw: String) {
        guard let rule = WebsiteRule.normalize(raw) else { message = "Enter a domain or website URL, such as reddit.com or youtube.com/shorts."; return }
        // Locked block lists can only become stricter. Allow lists cannot be expanded.
        if var session = state.session {
            guard session.profile.blockingMode == .block else { message = "Allow lists cannot be expanded during a session."; return }
            if !session.profile.websites.contains(rule) { session.profile.websites.append(rule) }
            state.session = session; persist(); return
        }
        updateProfile { if !$0.websites.contains(rule) { $0.websites.append(rule) } }
    }
    func setPassword(_ password: String) {
        guard !password.isEmpty else { return }
        updateProfile { $0.setPassword(password) }
        unlockedProfiles.remove(profile.id)
    }
    func unlock(_ password: String) {
        guard profile.passwordHash != nil else { return }
        if profile.passwordMatches(password) { unlockedProfiles.insert(profile.id) }
        else { message = "That password didn’t match." }
    }
}
