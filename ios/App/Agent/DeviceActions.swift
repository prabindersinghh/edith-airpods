import Contacts
import Foundation
import MediaPlayer

/// Finds an email address in the iPhone's contacts from a spoken name ("Rahul", "my manager").
enum ContactBook {
    static func email(for name: String) async -> String? {
        let store = CNContactStore()
        guard (try? await store.requestAccess(for: .contacts)) == true else { return nil }
        let query = name.replacingOccurrences(of: "my ", with: "").trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return nil }
        let keys = [CNContactEmailAddressesKey, CNContactGivenNameKey, CNContactFamilyNameKey] as [CNKeyDescriptor]
        let predicate = CNContact.predicateForContacts(matchingName: query)
        let found = (try? store.unifiedContacts(matching: predicate, keysToFetch: keys)) ?? []
        return found.lazy.compactMap { $0.emailAddresses.first?.value as String? }.first
    }
}

/// Plays, pauses and skips in the Music app.
enum MusicControl {
    static func perform(_ action: String) {
        let player = MPMusicPlayerController.systemMusicPlayer
        switch action {
        case "pause": player.pause()
        case "next": player.skipToNextItem()
        case "previous": player.skipToPreviousItem()
        default: player.play()
        }
    }
}
