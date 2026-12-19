import Foundation

/// Foto das contas da Expo: não há URL pública pelo login, vem da API.
extension SettingsViewModel {
    func resolveMissingPhotos() async {
        for account in accounts where account.service == .eas && account.photoURL == nil {
            guard let token = readToken(for: account),
                  let photo = await eas.fetchPhotoURL(token: token) else { continue }
            setPhoto(photo, for: account.id)
        }
    }
}
