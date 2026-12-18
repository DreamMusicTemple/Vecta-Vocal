// Vektur Vocal - AUv3 extension principal class: creates the audio unit and its interface
// Dream Music Temple
import CoreAudioKit
import SwiftUI

#if os(iOS)
private typealias HostingController = UIHostingController
#else
private typealias HostingController = NSHostingController
#endif

public class AudioUnitViewController: AUViewController, AUAudioUnitFactory {
    private var audioUnit: VectaVocalAudioUnit?
    private var store: ParamStore?
    private var presets: PresetStore?
    private var hosting: HostingController<RootView>?

    #if os(macOS)
    // No nib on the Mac: build the container view in code.
    public override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 1024, height: 720))
    }
    #endif

    public override func viewDidLoad() {
        super.viewDidLoad()
        preferredContentSize = CGSize(width: 1024, height: 720)
        embedInterfaceIfReady()
    }

    /// Called by the host, possibly on a background thread and before or after the view loads.
    public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
        let unit = try VectaVocalAudioUnit(componentDescription: componentDescription, options: [])
        DispatchQueue.main.async {
            self.audioUnit = unit
            self.embedInterfaceIfReady()
        }
        return unit
    }

    private func embedInterfaceIfReady() {
        guard isViewLoaded, hosting == nil, let audioUnit else { return }
        let store = ParamStore(audioUnit: audioUnit)
        let presets = PresetStore(audioUnit: audioUnit)
        self.store = store
        self.presets = presets
        audioUnit.stateDidChange = { [weak store, weak presets] in
            store?.refreshAll()
            presets?.syncFromAudioUnit()
        }
        let root = RootView(store: store, presets: presets, face: FaceInput(), liveInput: LiveInputModel(), isPlugin: true)
        let controller = HostingController(rootView: root)
        addChild(controller)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(controller.view)
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            controller.view.topAnchor.constraint(equalTo: view.topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        #if os(iOS)
        controller.didMove(toParent: self)
        #endif
        hosting = controller
    }
}
