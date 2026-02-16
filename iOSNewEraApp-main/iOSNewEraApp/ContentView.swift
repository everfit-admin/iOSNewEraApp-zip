import SwiftUI

struct ContentView: View {
    @State private var showSplash = true
    @StateObject private var coordinator = WebViewCoordinator()
    @State private var refreshID = UUID()

    var body: some View {
        ZStack {
            if showSplash {
                SplashView(isActive: $showSplash)
            } else {
                ZStack {
                    if coordinator.hasError {
                        VStack(spacing: 16) {
                            LottieView(animationName: "no_connection")
                                .frame(width: 200, height: 200)

                            Text("No Internet Connection")
                                .font(.title3)
                                .foregroundColor(.black)

                            Button("Try Again") {
                                coordinator.webView?.reload()
                                coordinator.hasError = false
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(Color.black)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                        }
                        .padding()
                    } else {
                        WebView(url: URL(string: "https://neweracap.ph")!, coordinator: coordinator)
                            .id(refreshID)
                    }
                }
                .refreshable {
                    refreshID = UUID()
                }
            }
        }
    }
}
