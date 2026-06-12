import SwiftUI

@main
struct BaresipIOSApp: App {
    init() {
        // Start the SIP stack when the app launches
        BaresipManager.shared.start()
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
