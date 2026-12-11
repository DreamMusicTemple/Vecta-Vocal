// Vektur Vocal - face control using the TrueDepth camera (app only)
// Dream Music Temple
#if os(iOS)
import ARKit
import UIKit

private final class FaceSessionDelegate: NSObject, ARSessionDelegate {
    var onUpdate: ((Float, Float, Float, Float, Float) -> Void)?
    var onStop: (() -> Void)?

    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        guard let face = anchors.compactMap({ $0 as? ARFaceAnchor }).first, face.isTracked else { return }
        let shapes = face.blendShapes
        let jaw = shapes[.jawOpen]?.floatValue ?? 0
        let pucker = shapes[.mouthPucker]?.floatValue ?? 0
        let smile = ((shapes[.mouthSmileLeft]?.floatValue ?? 0) + (shapes[.mouthSmileRight]?.floatValue ?? 0)) * 0.5
        let brow = shapes[.browInnerUp]?.floatValue ?? 0
        let m = face.transform
        let roll = atan2(m.columns.0.y, m.columns.0.x)          // head tilt toward a shoulder, radians
        onUpdate?(jaw, pucker, smile, brow, max(-1, min(1, roll / 0.5)))
    }

    func session(_ session: ARSession, didFailWithError error: Error) { onStop?() }
    func sessionWasInterrupted(_ session: ARSession) { onStop?() }
}

/// Reads mouth shape, brows and head tilt and sends them to the engine. Nothing is recorded or stored.
final class ARFaceInput: FaceInput {
    private let session = ARSession()
    private let delegate = FaceSessionDelegate()
    private let bridge: VVEngineBridge
    private var frame = 0

    init(bridge: VVEngineBridge) {
        self.bridge = bridge
        super.init()
        available = ARFaceTrackingConfiguration.isSupported
        if !available {
            unavailableReason = "This device has no TrueDepth camera, so face control is not available here."
        }
        delegate.onUpdate = { [weak self] jaw, pucker, smile, brow, tilt in
            guard let self, self.running else { return }
            self.bridge.setFaceJaw(jaw, pucker: pucker, smile: smile, brow: brow, tilt: tilt, active: true)
            self.frame += 1
            if self.frame % 3 == 0 {   // the meters do not need every camera frame
                self.jaw = jaw; self.pucker = pucker; self.smile = smile; self.brow = brow; self.tilt = tilt
            }
        }
        delegate.onStop = { [weak self] in
            DispatchQueue.main.async { self?.stop() }
        }
        session.delegate = delegate
    }

    override func start() {
        guard available, !running else { return }
        let configuration = ARFaceTrackingConfiguration()
        session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        running = true
        UIApplication.shared.isIdleTimerDisabled = true
    }

    override func stop() {
        guard running else { return }
        session.pause()
        running = false
        jaw = 0; pucker = 0; smile = 0; brow = 0; tilt = 0
        bridge.setFaceJaw(0, pucker: 0, smile: 0, brow: 0, tilt: 0, active: false)
        UIApplication.shared.isIdleTimerDisabled = false
    }
}
#endif
