//
//  FreedeckApp.swift
//  Freedeck
//
//  Created by Server on 7/11/26.
//

import SwiftUI

@main
struct FreedeckApp: App {
    @AppStorage("hasLaunchedBefore") var hasLaunchedBefore: Bool = false
    @AppStorage("url") var appUrl = ""

    var body: some Scene {
        
        WindowGroup {	
            if hasLaunchedBefore || !appUrl.isEmpty {
                ContentView()
            } else {
                OnboardingView()
            }
        }
    }
}
