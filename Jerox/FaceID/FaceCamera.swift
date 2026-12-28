import AVFoundation
import Vision

/// The camera, on only while a face is looked for. Every picture is measured on this Mac and thrown away.
final class FaceCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.jxngrx.jerox.faceid", qos: .userInitiated)
    private var onFrame: ((FaceFrame?) -> Void)?
    private var isReady = false   // only used on `queue`

    static var isAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }

    /// `onFrame` is called on the main thread; nil means nobody is in the picture.
    func start(_ onFrame: @escaping (FaceFrame?) -> Void) {
        guard Self.isAllowed else { return }
        self.onFrame = onFrame
        queue.async { [self] in
            if !isReady { setUp() }
            if isReady && !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        onFrame = nil
        queue.async { [self] in if session.isRunning { session.stopRunning() } }
    }

    private func setUp() {
        // The Mac's own camera: another one could be a virtual camera that plays a video.
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera], mediaType: .video, position: .unspecified).devices.first,
              let input = try? AVCaptureDeviceInput(device: device) else { return }
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        session.addOutput(output)
        session.sessionPreset = session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high
        isReady = true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(buffer) else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        let frame = autoreleasepool { FacePrint.measure(VNImageRequestHandler(cvPixelBuffer: pixels), size: size, time: CMSampleBufferGetPresentationTimeStamp(buffer).seconds) }
        DispatchQueue.main.async { self.onFrame?(frame) }
    }
}

/// macOS can tell faces apart by itself (Photos does), but has no public call for it. Every name is checked before it is
/// used, so when a macOS update removes one, Face ID is unavailable instead of crashing.
enum FacePrint {
    private static let request = NSClassFromString("VNCreateFaceprintRequest") as? VNImageBasedRequest.Type
    static let isAvailable = request?.instancesRespond(to: NSSelectorFromString("setInputFaceObservations:")) == true
        && VNFaceObservation.instancesRespond(to: NSSelectorFromString("faceprint"))
    /// Changes when macOS gets another face model.
    static let model = Int(truncatingIfNeeded: request?.init().revision ?? 0)

    static func measure(_ handler: VNImageRequestHandler, size: CGSize, time: TimeInterval) -> FaceFrame? {
        guard isAvailable, let request = request?.init() else { return nil }
        // Only this detector measures how the head is turned; the landmarks keep its angles.
        let find = VNDetectFaceRectanglesRequest()
        find.revision = VNDetectFaceRectanglesRequestRevision3
        try? handler.perform([find])
        // The nearest face; too small means too far away to be sure.
        guard let nearest = find.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }), nearest.boundingBox.width * size.width >= 90 else { return nil }
        let marks = VNDetectFaceLandmarksRequest()
        marks.inputFaceObservations = [nearest]
        try? handler.perform([marks])
        guard let face = marks.results?.first, let yaw = face.yaw?.doubleValue, let pitch = face.pitch?.doubleValue,
              let left = face.landmarks?.leftEye, let right = face.landmarks?.rightEye else { return nil }
        request.setValue([face], forKey: "inputFaceObservations")
        try? handler.perform([request])
        guard let result = request.results?.first as? VNFaceObservation, let print = result.value(forKey: "faceprint") as? NSObject,
              let numbers = numbers(print) else { return nil }
        return FaceFrame(time: time, print: numbers, eyes: (openness(left, size) + openness(right, size)) / 2,
                         yaw: yaw, pitch: pitch)
    }

    private static func numbers(_ print: NSObject) -> [Float]? {
        guard ["descriptorData", "elementCount", "elementType"].allSatisfy({ print.responds(to: NSSelectorFromString($0)) }),
              let data = print.value(forKey: "descriptorData") as? Data, let count = print.value(forKey: "elementCount") as? Int,
              print.value(forKey: "elementType") as? Int == 1, count > 0, data.count >= count * 4 else { return nil }   // 1: 32-bit numbers
        return data.withUnsafeBytes { bytes in (0..<count).map { bytes.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) } }
    }

    /// Height of the eye by its width, at any tilt of the head.
    private static func openness(_ eye: VNFaceLandmarkRegion2D, _ size: CGSize) -> Double {
        let points = eye.pointsInImage(imageSize: size)
        var width = 0.0, axis = CGVector(dx: 1, dy: 0)
        for a in points { for b in points where hypot(b.x - a.x, b.y - a.y) > width {
            width = hypot(b.x - a.x, b.y - a.y)
            axis = CGVector(dx: (b.x - a.x) / width, dy: (b.y - a.y) / width)
        } }
        let across = points.map { $0.y * axis.dx - $0.x * axis.dy }
        guard width > 0, let low = across.min(), let high = across.max() else { return 0 }
        return (high - low) / width
    }
}
