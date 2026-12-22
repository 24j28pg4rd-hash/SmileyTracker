import Combine
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var tracker = FaceTracker()
    @State private var isBlinking = false
    @Environment(\.scenePhase) private var scenePhase

    private let blinkTimer = Timer.publish(every: 3.8, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.99, green: 0.97, blue: 0.90), Color(red: 0.98, green: 0.92, blue: 0.78)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 32) {
                Spacer()

                SmileyFaceView(
                    gazeOffset: tracker.permissionState == .authorized ? tracker.gazeOffset : .zero,
                    isBlinking: isBlinking
                )
                .frame(width: 280, height: 280)
                .animation(.interpolatingSpring(stiffness: 180, damping: 18), value: tracker.gazeOffset)

                statusBanner

                Spacer()
            }
            .padding()
        }
        .onAppear {
            tracker.requestPermission()
        }
        .onChange(of: scenePhase) { newPhase in
            switch newPhase {
            case .active:
                tracker.checkCurrentPermission()
            case .background, .inactive:
                tracker.stopSession()
            @unknown default:
                break
            }
        }
        .onReceive(blinkTimer) { _ in
            guard !isBlinking else { return }
            withAnimation(.easeInOut(duration: 0.1)) {
                isBlinking = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.easeInOut(duration: 0.14)) {
                    isBlinking = false
                }
            }
        }
    }

    @ViewBuilder
    private var statusBanner: some View {
        switch tracker.permissionState {
        case .authorized:
            Label(
                tracker.faceDetected ? "Looking at you" : "Looking around for your face...",
                systemImage: tracker.faceDetected ? "eye.fill" : "face.dashed"
            )
            .font(.subheadline.weight(.medium))
            .foregroundColor(.brown.opacity(0.85))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
        case .notDetermined:
            Text("Waiting for camera permission...")
                .font(.subheadline.weight(.medium))
                .foregroundColor(.brown.opacity(0.8))
        case .denied:
            VStack(spacing: 12) {
                Text("Camera access is off, so the eyes stay centered.")
                    .font(.subheadline)
                    .foregroundColor(.brown.opacity(0.85))
                    .multilineTextAlignment(.center)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }
        case .unavailable:
            Text("Front camera is unavailable on this device.")
                .font(.subheadline)
                .foregroundColor(.brown.opacity(0.85))
        }
    }
}

struct SmileyFaceView: View {
    let gazeOffset: CGSize
    let isBlinking: Bool

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let eyeWidth = size * 0.22
            let eyeHeight = size * 0.26
            let eyeSpacing = size * 0.21
            let eyeOffsetY = -size * 0.10

            ZStack {
                // Face circle
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 1.0, green: 0.90, blue: 0.28),
                                Color(red: 1.0, green: 0.78, blue: 0.10)
                            ],
                            center: .init(x: 0.38, y: 0.30),
                            startRadius: size * 0.05,
                            endRadius: size * 0.58
                        )
                    )
                    .overlay(
                        Circle()
                            .stroke(Color(red: 0.90, green: 0.64, blue: 0.05), lineWidth: size * 0.025)
                    )
                    .shadow(color: .orange.opacity(0.28), radius: 18, x: 0, y: 12)

                // Rosy cheeks
                HStack(spacing: size * 0.44) {
                    Circle()
                        .fill(Color.pink.opacity(0.28))
                        .frame(width: size * 0.16, height: size * 0.12)
                    Circle()
                        .fill(Color.pink.opacity(0.28))
                        .frame(width: size * 0.16, height: size * 0.12)
                }
                .offset(y: size * 0.09)

                // Eyes
                HStack(spacing: eyeSpacing - eyeWidth * 0.18) {
                    EyeView(width: eyeWidth, height: eyeHeight, gazeOffset: gazeOffset, isBlinking: isBlinking)
                    EyeView(width: eyeWidth, height: eyeHeight, gazeOffset: gazeOffset, isBlinking: isBlinking)
                }
                .offset(y: eyeOffsetY)

                // Smile arc
                SmileShape()
                    .stroke(
                        Color(red: 0.28, green: 0.17, blue: 0.04),
                        style: StrokeStyle(lineWidth: size * 0.048, lineCap: .round)
                    )
                    .frame(width: size * 0.48, height: size * 0.24)
                    .offset(y: size * 0.15)
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

struct EyeView: View {
    let width: CGFloat
    let height: CGFloat
    let gazeOffset: CGSize
    let isBlinking: Bool

    var body: some View {
        let pupilSize = width * 0.50
        let maxOffsetX = (width - pupilSize) * 0.40
        let maxOffsetY = (height - pupilSize) * 0.40

        ZStack {
            Capsule()
                .fill(Color.white)
                .frame(width: width, height: height)
                .overlay(
                    Capsule()
                        .stroke(Color(red: 0.28, green: 0.17, blue: 0.04), lineWidth: width * 0.07)
                )

            // Pupil + catchlight
            ZStack(alignment: .topLeading) {
                Circle()
                    .fill(Color(red: 0.13, green: 0.10, blue: 0.08))
                    .frame(width: pupilSize, height: pupilSize)

                Circle()
                    .fill(Color.white.opacity(0.95))
                    .frame(width: pupilSize * 0.30, height: pupilSize * 0.30)
                    .offset(x: pupilSize * 0.18, y: pupilSize * 0.18)
            }
            .offset(
                x: gazeOffset.width * maxOffsetX,
                y: gazeOffset.height * maxOffsetY
            )
        }
        .clipShape(Capsule())
        .scaleEffect(y: isBlinking ? 0.08 : 1.0, anchor: .center)
    }
}

struct SmileShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.15))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.15),
            control: CGPoint(x: rect.midX, y: rect.maxY * 1.15)
        )
        return path
    }
}
