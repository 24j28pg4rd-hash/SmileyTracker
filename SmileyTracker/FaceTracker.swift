import AVFoundation
import Combine
import CoreGraphics
import Foundation
import Vision

final class FaceTracker: NSObject, ObservableObject {
    enum PermissionState {
        case notDetermined
        case authorized
        case denied
        case unavailable
    }

    @Published var permissionState: PermissionState = .notDetermined
    @Published var gazeOffset: CGSize = .zero
    @Published var faceDetected: Bool = false

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.smileytracker.session")
    private let videoOutputQueue = DispatchQueue(label: "com.smileytracker.video", qos: .userInteractive)
    private var isConfigured = false

    // Smoothing factor (0 = frozen, 1 = instant snap)
    private let smoothing: CGFloat = 0.25
    // Boosts sensitivity so normal head movement visibly moves the eyes
    private let sensitivity: CGFloat = 2.4

    override init() {
        super.init()
        checkCurrentPermission()
    }

    func checkCurrentPermission() {
        guard AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil else {
            DispatchQueue.main.async {
                self.permissionState = .unavailable
            }
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            DispatchQueue.main.async {
                self.permissionState = .authorized
            }
            startSession()
        case .notDetermined:
            DispatchQueue.main.async {
                self.permissionState = .notDetermined
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                self.permissionState = .denied
            }
        @unknown default:
            DispatchQueue.main.async {
                self.permissionState = .denied
            }
        }
    }

    func requestPermission() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        guard status == .notDetermined else {
            checkCurrentPermission()
            return
        }

        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.permissionState = granted ? .authorized : .denied
                if granted {
                    self.startSession()
                }
            }
        }
    }

    func startSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.isConfigured {
                self.configureSession()
            }
            if self.isConfigured && !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .medium

        guard let frontCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: frontCamera),
              session.canAddInput(input) else {
            DispatchQueue.main.async {
                self.permissionState = .unavailable
            }
            return
        }

        session.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        output.setSampleBufferDelegate(self, queue: videoOutputQueue)

        guard session.canAddOutput(output) else {
            DispatchQueue.main.async {
                self.permissionState = .unavailable
            }
            return
        }

        session.addOutput(output)

        if let connection = output.connection(with: .video) {
            if #available(iOS 17.0, *) {
                if connection.isVideoRotationAngleSupported(90) {
                    connection.videoRotationAngle = 90
                }
            } else if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }

            if connection.isVideoMirroringSupported {
                connection.isVideoMirrored = true
            }
        }

        isConfigured = true
    }

    private func updateGaze(with face: VNFaceObservation?) {
        guard let face = face else {
            DispatchQueue.main.async {
                self.faceDetected = false
                self.gazeOffset = CGSize(
                    width: self.gazeOffset.width * 0.85,
                    height: self.gazeOffset.height * 0.85
                )
            }
            return
        }

        // Because the output is portrait + mirrored, Vision's normalized boundingBox
        // matches the screen horizontally (0 = left, 1 = right) and is bottom-up vertically.
        let rawX = (face.boundingBox.midX - 0.5) * sensitivity
        let rawY = (0.5 - face.boundingBox.midY) * sensitivity

        let distance = hypot(rawX, rawY)
        let clampedX: CGFloat
        let clampedY: CGFloat
        if distance > 1.0 {
            clampedX = rawX / distance
            clampedY = rawY / distance
        } else {
            clampedX = rawX
            clampedY = rawY
        }

        DispatchQueue.main.async {
            self.faceDetected = true
            self.gazeOffset = CGSize(
                width: self.gazeOffset.width + (clampedX - self.gazeOffset.width) * self.smoothing,
                height: self.gazeOffset.height + (clampedY - self.gazeOffset.height) * self.smoothing
            )
        }
    }
}

extension FaceTracker: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let request = VNDetectFaceRectanglesRequest { [weak self] request, _ in
            guard let self = self else { return }
            let faces = request.results as? [VNFaceObservation] ?? []
            // Pick the largest (closest) face in frame.
            let closestFace = faces.max { a, b in
                (a.boundingBox.width * a.boundingBox.height) < (b.boundingBox.width * b.boundingBox.height)
            }
            self.updateGaze(with: closestFace)
        }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        try? handler.perform([request])
    }
}
