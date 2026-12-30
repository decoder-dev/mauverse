import Combine
import Foundation

@MainActor
final class SessionStore: ObservableObject {
    @Published private(set) var user: UserDTO?
    @Published var isBusy = false
    @Published var errorMessage: String?

    private let storageKey = "mauverse.native.session"
    private var sessionObserver: NSObjectProtocol?

    init() {
        if let data = KeychainStore.read(account: storageKey) {
            user = try? JSONDecoder().decode(UserDTO.self, from: data)
        } else if let legacy = UserDefaults.standard.data(forKey: storageKey) {
            user = try? JSONDecoder().decode(UserDTO.self, from: legacy)
            if user != nil, KeychainStore.write(legacy, account: storageKey) {
                UserDefaults.standard.removeObject(forKey: storageKey)
            }
        }
        if var current = user {
            Self.clearMistakenScheduleUID(&current)
            user = current
        }
        sessionObserver = NotificationCenter.default.addObserver(
            forName: .mauverseSessionExpired,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let expired = notification.object as? RequestSession else { return }
            Task { @MainActor in
                guard let self, self.user?.requestSession == expired else { return }
                self.signOut()
                self.errorMessage = "Сессия истекла. Войдите в аккаунт повторно"
            }
        }
        if user != nil {
            Task { await refreshProfile() }
        }
    }

    deinit {
        if let sessionObserver {
            NotificationCenter.default.removeObserver(sessionObserver)
        }
    }

    func signIn(username: String, password: String) async {
        let normalizedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedUsername.isEmpty, !password.isEmpty else {
            errorMessage = "Введите логин и пароль"
            return
        }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            var authenticated: UserDTO = try await APIClient.shared.post(
                "auth",
                body: LoginRequest(username: normalizedUsername, password: password)
            )
            guard authenticated.token?.isEmpty == false else {
                throw APIError.server(
                    authenticated.detail
                    ?? authenticated.error
                    ?? "Сервер не вернул токен авторизации"
                )
            }
            authenticated.username = authenticated.username ?? normalizedUsername
            Self.clearMistakenScheduleUID(&authenticated)
            user = authenticated
            persist()
            await refreshProfile()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func update(_ transform: (inout UserDTO) -> Void) {
        guard var current = user else { return }
        transform(&current)
        user = current
        persist()
    }

    func signOut() {
        user = nil
        errorMessage = nil
        KeychainStore.delete(account: storageKey)
        UserDefaults.standard.removeObject(forKey: storageKey)
    }

    func refreshProfile() async {
        guard let current = user else { return }
        do {
            let profile: UserDTO = try await APIClient.shared.post(
                "get_user_info",
                user: current,
                retryOnTransient: true
            )
            guard var merged = user, merged.applyProfile(profile, requestedFor: current) else { return }
            user = merged
            persist()
        } catch {
            // Keep the saved profile available offline. A real 401 response
            // independently invalidates the session in APIClient.
        }
    }

    private func persist() {
        guard let user, let data = try? JSONEncoder().encode(user) else { return }
        KeychainStore.write(data, account: storageKey)
    }

    /// Moodle numeric group ids were previously copied into scheduleGroupUID and broke lookups.
    private static func clearMistakenScheduleUID(_ user: inout UserDTO) {
        guard let uid = user.scheduleGroupUID, !uid.isEmpty else {
            user.scheduleGroupUID = nil
            return
        }
        if let groupId = user.groupId, uid == groupId {
            user.scheduleGroupUID = nil
        }
    }
}
