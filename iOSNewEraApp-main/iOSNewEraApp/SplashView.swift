import Foundation
import SwiftUI

struct SplashView: View {
    @Binding var isActive: Bool

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()

            VStack {
                LottieView(animationName: "splash")
                    .frame(width: 250, height: 250)
            }
        }
        .onAppear {
            // Show splash for 2.5 seconds, then transition
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                withAnimation {
                    isActive = false
                }
            }
        }
    }
}
