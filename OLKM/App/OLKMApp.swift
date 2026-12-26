import SwiftUI

@main
struct OLKMApp: App {
    @StateObject private var session = AppSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .preferredColorScheme(.dark)
                .tint(Theme.primary)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var session: AppSession

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if session.booting {
                SplashView()
            } else if session.loggedIn {
                HomeTabView()
            } else {
                AuthFlowView()
            }
        }
        .task {
            if session.booting {
                await session.boot()
            }
        }
        .onOpenURL { url in
            guard url.scheme?.lowercased() == "olkm-app" else { return }
            Task {
                if let bundle = await QuickLoginService.shared.complete(url: url) {
                    session.apply(tokens: bundle)
                }
            }
        }
    }
}

struct SplashView: View {
    var body: some View {
        VStack(spacing: 18) {
            Text("OLKM")
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .foregroundColor(Theme.primary)
            Text("Moustache 工作室 · OLKM 团队")
                .font(.system(size: 13))
                .foregroundColor(Theme.textDim)
            ProgressView()
                .tint(Theme.primary)
                .padding(.top, 8)
        }
    }
}
