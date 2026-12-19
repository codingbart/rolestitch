import ClerkKit
import ClerkKitUI
import SwiftUI

struct AccountControl: View {
    @Environment(Clerk.self) private var clerk: Clerk?
    @State private var showsAuth = false
    var title = "Sign In"

    var body: some View {
        Group {
            if clerk != nil {
                UserButton(signedOutContent: {
                    Button(title, systemImage: "person.crop.circle") { showsAuth = true }
                })
                .environment(\.clerkTheme, .roleStitchProfile)
            } else {
                Text("Sign-in unavailable").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: $showsAuth) { SignInSheet() }
    }
}

struct SignInSheet: View {
    var body: some View {
        AuthView()
            .clerkAppIconView {
                Image("RoleStitchMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 112, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .padding(.bottom, 10)
                    .accessibilityHidden(true)
            }
            .tint(Palette.lime)
            .preferredColorScheme(.dark)
    }
}
