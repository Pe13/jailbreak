import AVFoundation
import AVKit
import Darwin
import UIKit

/// The iPad's cameras for desktop programs. iOS gives a camera only to an app, so this one
/// captures and serves the frames on a Unix socket (linux-build/media/xios_media_protocol.h).
///
/// The camera is on only while a client is connected, and iOS shows its indicator for this app.
/// Behind other apps iOS allows it to an app that shows a picture-in-picture window, so the
/// camera's own picture moves into one then, and a process assertion keeps the app running. A client may first send what it wants: size, rate and camera.
/// One that asks for nothing gets the front camera, 640x480 BGRA.
final class XiosCameraBroker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let shared = XiosCameraBroker()

    private struct Request: Equatable {
        var width: Int32 = 640, height: Int32 = 480, fps: Int32 = 30
        var position = AVCaptureDevice.Position.front
        var pixelFormat = kCVPixelFormatType_32BGRA
    }

    private final class Client {
        let fd: Int32, request: Request
        var hangup: DispatchSourceRead?
        init(fd: Int32, request: Request) { self.fd = fd; self.request = request }
    }

    private static let magic: UInt32 = 0x4d4f4958, version: UInt32 = 1
    private static let msgFrame: UInt32 = 1, msgRequest: UInt32 = 3
    private static let formatBGRA: UInt32 = 1, formatNV12: UInt32 = 2

    private let acceptQueue = DispatchQueue(label: "xios.camera.accept")
    /// Owns everything below.
    private let queue = DispatchQueue(label: "xios.camera")
    private var clients: [Client] = []
    private var session: AVCaptureSession?
    private var running: Request?
    private var frameIndex: UInt32 = 0
    private var keepRunning: NSObject?
    private let orientation = InterfaceOrientation()
    private var logged = Set<String>()
    private var socketPath: String { XiosRuntimePaths.tmp("xios-media-video.sock") }

    func start() {
        for name in [AVCaptureSession.wasInterruptedNotification, .AVCaptureSessionInterruptionEnded,
                     .AVCaptureSessionRuntimeError] as [Notification.Name] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                let detail = note.userInfo?[AVCaptureSessionInterruptionReasonKey] ?? note.userInfo?[AVCaptureSessionErrorKey] ?? ""
                self?.log("\(name.rawValue) \(detail)")
            }
        }
        acceptQueue.async { self.listen() }
    }

    // MARK: Clients

    private func listen() {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        guard strlcpy(&addr.sun_path, socketPath, MemoryLayout.size(ofValue: addr.sun_path))
                < MemoryLayout.size(ofValue: addr.sun_path) else { return log("socket path too long") }
        unlink(socketPath)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard fd >= 0, bound == 0, chmod(socketPath, 0o600) == 0, Darwin.listen(fd, 16) == 0 else {
            return log("\(socketPath): \(String(cString: strerror(errno)))")
        }
        while true {
            let client = accept(fd, nil, nil)
            if client >= 0 {
                greet(client)
            } else if errno != EINTR {
                return log("accept: \(String(cString: strerror(errno)))")
            }
        }
    }

    /// Reads what the client asks for. The programs that came before requests send nothing.
    private func greet(_ fd: Int32) {
        setOption(fd, SO_NOSIGPIPE, Int32(1))
        setOption(fd, SO_SNDTIMEO, timeval(tv_sec: 1, tv_usec: 0))
        setOption(fd, SO_RCVTIMEO, timeval(tv_sec: 0, tv_usec: 300_000))
        var request = Request()
        var words = [UInt32](repeating: 0, count: 8)
        if recv(fd, &words, 32, MSG_WAITALL) == 32, words[0] == Self.magic, words[2] == Self.msgRequest {
            let (width, height) = words[5] > 720 ? (1920, 1080) : words[5] > 480 ? (1280, 720) : (640, 480)
            request = Request(width: Int32(width), height: Int32(height),
                              fps: Int32(min(max(words[6], 1), 30)),
                              position: words[7] == 1 ? .back : .front,
                              pixelFormat: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
        }
        queue.async {
            let client = Client(fd: fd, request: request)
            let hangup = DispatchSource.makeReadSource(fileDescriptor: fd, queue: self.queue)
            hangup.setEventHandler { [weak client] in
                var byte: UInt8 = 0
                let n = recv(fd, &byte, 1, MSG_DONTWAIT)
                if let client, n == 0 || (n < 0 && errno != EAGAIN && errno != EINTR) { self.drop(client) }
            }
            hangup.setCancelHandler { close(fd) }
            client.hangup = hangup
            self.clients.append(client)
            hangup.resume()
            self.update()
        }
    }

    private func drop(_ client: Client) {
        guard clients.contains(where: { $0 === client }) else { return }
        clients.removeAll { $0 === client }
        client.hangup?.cancel()
        update()
    }

    // MARK: Capture

    /// Brings the camera in line with the clients: off without any, else as the newest asked.
    /// A client that can't take NV12 makes it BGRA for all.
    private func update() {
        guard var wanted = clients.last?.request else { return stop() }
        if clients.contains(where: { $0.request.pixelFormat == kCVPixelFormatType_32BGRA }) {
            wanted.pixelFormat = kCVPixelFormatType_32BGRA
        }
        guard wanted != running else { return }
        guard AVCaptureDevice.authorizationStatus(for: .video) != .notDetermined else {
            return AVCaptureDevice.requestAccess(for: .video) { granted in
                self.queue.async { granted ? self.update() : self.log("camera access denied") }
            }
        }
        stop()
        do {
            try start(wanted)
            running = wanted
            log("camera on: \(wanted.position == .front ? "front" : "back") \(wanted.width)x\(wanted.height)")
        } catch {
            log("camera: \(error.localizedDescription)")
            clients.forEach { $0.hangup?.cancel() }
            clients = []
            stop()
        }
    }

    private func start(_ request: Request) throws {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: request.position)
                ?? AVCaptureDevice.default(for: .video) else { throw CocoaError(.featureUnsupported) }
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: request.pixelFormat]
        output.setSampleBufferDelegate(self, queue: queue)

        let session = AVCaptureSession()
        session.automaticallyConfiguresApplicationAudioSession = false
        session.beginConfiguration()
        let preset: AVCaptureSession.Preset =
            request.height > 720 ? .hd1920x1080 : request.height > 480 ? .hd1280x720 : .vga640x480
        guard session.canAddInput(input), session.canAddOutput(output) else { throw CocoaError(.featureUnsupported) }
        session.addInput(input)
        session.addOutput(output)
        if session.canSetSessionPreset(preset) { session.sessionPreset = preset }
        if session.isMultitaskingCameraAccessSupported { session.isMultitaskingCameraAccessEnabled = true }
        session.commitConfiguration()
        if (try? device.lockForConfiguration()) != nil {
            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: request.fps)
            device.unlockForConfiguration()
        }

        keepRunning = ProcessAssertion.acquire(domain: "com.apple.mediaexperience", name: "AudioRecording",
                                               explanation: "Xios camera", log: log)
        self.session = session
        DispatchQueue.main.async { CameraWindow.shared.show(session, log: self.log) }
        session.startRunning()
    }

    private func stop() {
        guard let session else { return }
        session.stopRunning()
        DispatchQueue.main.async { CameraWindow.shared.hide(session) }
        self.session = nil
        running = nil
        ProcessAssertion.release(keepRunning)
        keepRunning = nil
        log("camera off")
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        // iOS turns the picture upright. A change shows in a later frame.
        if let now = orientation.current, let video = AVCaptureVideoOrientation(rawValue: now.rawValue),
           connection.isVideoOrientationSupported, connection.videoOrientation != video {
            connection.videoOrientation = video
        }
        guard let image = CMSampleBufferGetImageBuffer(sampleBuffer),
              CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }

        let planar = CVPixelBufferIsPlanar(image)
        let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
        var parts: [UnsafeRawBufferPointer] = []
        let stride = planar ? CVPixelBufferGetBytesPerRowOfPlane(image, 0) : CVPixelBufferGetBytesPerRow(image)
        if planar {
            guard CVPixelBufferGetPlaneCount(image) == 2, CVPixelBufferGetBytesPerRowOfPlane(image, 1) == stride,
                  let luma = CVPixelBufferGetBaseAddressOfPlane(image, 0),
                  let chroma = CVPixelBufferGetBaseAddressOfPlane(image, 1) else { return logOnce("unexpected planes") }
            parts = [UnsafeRawBufferPointer(start: luma, count: stride * height),
                     UnsafeRawBufferPointer(start: chroma, count: stride * CVPixelBufferGetHeightOfPlane(image, 1))]
        } else {
            guard let base = CVPixelBufferGetBaseAddress(image) else { return }
            parts = [UnsafeRawBufferPointer(start: base, count: stride * height)]
        }

        frameIndex &+= 1
        let seconds = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        let nanoseconds = seconds.isFinite && seconds > 0 ? UInt64(seconds * 1e9) : 0
        let size = parts.reduce(32) { $0 + $1.count }
        // A message header, then the frame header (little endian, like the CPU).
        let header: [UInt32] = [
            Self.magic, Self.version, Self.msgFrame, UInt32(size),
            UInt32(truncatingIfNeeded: nanoseconds), UInt32(nanoseconds >> 32),
            UInt32(width), UInt32(height), UInt32(stride), planar ? Self.formatNV12 : Self.formatBGRA, frameIndex, 0,
        ]
        for client in clients {
            // A client still busy with the last frame misses this one.
            var unsent: Int32 = 0, length = socklen_t(4)
            if getsockopt(client.fd, SOL_SOCKET, SO_NWRITE, &unsent, &length) == 0, unsent > 0 { continue }
            if !header.withUnsafeBytes({ send($0, to: client.fd) }) || !parts.allSatisfy({ send($0, to: client.fd) }) {
                queue.async { self.drop(client) }
            }
        }
    }

    private func send(_ bytes: UnsafeRawBufferPointer, to fd: Int32) -> Bool {
        var sent = 0
        while sent < bytes.count {
            let n = Darwin.send(fd, bytes.baseAddress! + sent, bytes.count - sent, 0)
            if n > 0 { sent += n } else if n == 0 || errno != EINTR { return false }
        }
        return true
    }

    private func setOption<T>(_ fd: Int32, _ name: Int32, _ value: T) {
        withUnsafePointer(to: value) { _ = setsockopt(fd, SOL_SOCKET, name, $0, socklen_t(MemoryLayout<T>.size)) }
    }

    private func logOnce(_ message: String) {
        if logged.insert(message).inserted { log(message) }
    }

    private func log(_ message: String) {
        NSLog("XiosCamera: %@", message)
        StatusWriter.shared.write("xios-camera.txt", message + "\n")
    }
}

/// The picture-in-picture window with the camera's picture. iOS opens it when the app leaves the
/// screen with the camera on; it closes when the app is back or the camera goes off.
private final class CameraWindow: NSObject, AVPictureInPictureControllerDelegate {
    static let shared = CameraWindow()
    private var controller: AVPictureInPictureController?
    private var session: AVCaptureSession?
    private var observer: NSObjectProtocol?
    private var log: (String) -> Void = { _ in }

    private final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }

    func show(_ session: AVCaptureSession, log: @escaping (String) -> Void) {
        self.log = log
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        guard AVPictureInPictureController.isPictureInPictureSupported(),
              let source = window?.rootViewController?.view else { return log("no picture in picture") }
        let preview = Preview()
        let layer = preview.layer as! AVCaptureVideoPreviewLayer
        layer.session = session
        layer.videoGravity = .resizeAspectFill
        let content = AVPictureInPictureVideoCallViewController()
        content.preferredContentSize = CGSize(width: 320, height: 240)
        preview.frame = content.view.bounds
        preview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        content.view.addSubview(preview)
        let controller = AVPictureInPictureController(contentSource: .init(activeVideoCallSourceView: source,
                                                                          contentViewController: content))
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.delegate = self
        self.controller = controller
        self.session = session
        observer = observer ?? NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.controller?.stopPictureInPicture()
            }
    }

    /// `session` keeps a camera that went off from closing the window of the next one.
    func hide(_ session: AVCaptureSession) {
        guard self.session === session else { return }
        controller?.stopPictureInPicture()
        controller = nil
        self.session = nil
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        log("picture in picture: \(error.localizedDescription)")
    }
}

/// How the iPad's screen is turned, also while another app is in front.
private final class InterfaceOrientation {
    private let observer: NSObject?

    init() {
        dlopen("/System/Library/PrivateFrameworks/FrontBoardServices.framework/FrontBoardServices", RTLD_LAZY)
        observer = (NSClassFromString("FBSOrientationObserver") as? NSObject.Type)?.init()
    }

    var current: UIInterfaceOrientation? {
        guard let value = observer?.value(forKey: "activeInterfaceOrientation") as? Int, value != 0 else { return nil }
        return UIInterfaceOrientation(rawValue: value)
    }
}

/// A RunningBoard assertion on this process: iOS doesn't suspend it while one is held.
private enum ProcessAssertion {
    private typealias Make = @convention(c) (AnyObject, Selector, NSString, AnyObject, NSArray) -> Unmanaged<NSObject>?
    private typealias Acquire = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> Bool

    /// Needs the entitlement its domain names (/System/Library/LifecyclePolicy/DomainAttributes).
    static func acquire(domain: String, name: String, explanation: String, log: (String) -> Void) -> NSObject? {
        dlopen("/System/Library/PrivateFrameworks/RunningBoardServices.framework/RunningBoardServices", RTLD_LAZY)
        let make = NSSelectorFromString("initWithExplanation:target:attributes:")
        let acquire = NSSelectorFromString("acquireWithError:")
        guard let type = NSClassFromString("RBSAssertion") as? NSObject.Type,
              let target = (NSClassFromString("RBSTarget") as? NSObject.Type)?
                .perform(NSSelectorFromString("currentProcess"))?.takeUnretainedValue(),
              let attribute = (NSClassFromString("RBSDomainAttribute") as? NSObject.Type)?
                .perform(NSSelectorFromString("attributeWithDomain:name:"), with: domain, with: name)?.takeUnretainedValue(),
              let makeIMP = class_getMethodImplementation(type, make),
              let acquireIMP = class_getMethodImplementation(type, acquire),
              let blank = type.perform(NSSelectorFromString("alloc"))?.takeUnretainedValue(),
              let assertion = unsafeBitCast(makeIMP, to: Make.self)(blank, make, explanation as NSString, target,
                                                                   [attribute])?.takeRetainedValue()
        else { log("no process assertions"); return nil }
        var error: NSError?
        if !unsafeBitCast(acquireIMP, to: Acquire.self)(assertion, acquire, &error) {
            log("process assertion: \(error?.localizedDescription ?? "refused")")
        }
        return assertion
    }

    static func release(_ assertion: NSObject?) {
        _ = assertion?.perform(NSSelectorFromString("invalidate"))
    }
}
