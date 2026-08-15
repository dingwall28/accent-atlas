import Foundation
import Supabase

struct SupabaseConfiguration: Sendable {
    let client: SupabaseClient
    let url: URL
    let publishableKey: String
}

enum SupabaseBootstrap {
    static func configuredClient() -> SupabaseConfiguration? {
        #if PERSONAL_TEAM_BUILD
        return nil
        #else
        guard let urlString = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
              let key = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_PUBLISHABLE_KEY") as? String,
              !urlString.contains("REPLACE_ME"),
              !key.contains("REPLACE_ME"),
              let url = URL(string: urlString) else {
            return nil
        }
        return SupabaseConfiguration(
            client: SupabaseClient(supabaseURL: url, supabaseKey: key),
            url: url,
            publishableKey: key
        )
        #endif
    }
}
