// Vektur Vocal - live audio input switch, provided by the standalone app
// Dream Music Temple
import Combine
import Foundation

/// The app sets `setter` so the interface can switch the device input on and off. In the plug-ins it stays unavailable:
/// the FX version gets its audio from the host track instead.
public final class LiveInputModel: ObservableObject {
    @Published public var isOn = false
    @Published public var notice: String?
    public let available: Bool
    private let setter: ((Bool) -> Void)?

    public init(setter: ((Bool) -> Void)? = nil) {
        self.setter = setter
        self.available = setter != nil
    }

    public func set(_ on: Bool) { setter?(on) }
}
