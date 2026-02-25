import Foundation
import AVFAudio
import Capacitor

/**
 * Please read the Capacitor iOS Plugin Development Guide
 * here: https://capacitorjs.com/docs/plugins/ios
 */
@objc(RestInformationPlugin)
public class RestInformationPlugin: CAPPlugin, CameraViewControllerDelegate {
    // call, settings and httpRequest are all set by the entry point, they have to be there
    // swiftlint:disable implicitly_unwrapped_optional
    private var call: CAPPluginCall!
    private var settings: ScannerSettings!
    private var httpRequest: HttpRequest!
    // swiftlint:enable implicitly_unwrapped_optional
    private var player: AVAudioPlayer?

    @objc func scan(_ call: CAPPluginCall) {
        let options = call.jsObjectRepresentation
        self.call = call

        if options.isEmpty || !options.keys.contains(Keys.REQUEST) {
            call.reject(ErrorMessages.REQUIRED_DATA_MISSING, nil, nil, buildErrorObject(message: ErrorMessages.REQUIRED_DATA_MISSING))
            return
        }

        settings = ScannerSettings(options: options[Keys.SETTINGS] as? [String: Any])

        guard let scanRequest = options[Keys.REQUEST] as? [String: Any]
        else {
            call.reject(ErrorMessages.REQUEST_INVALID, nil, nil, buildErrorObject(message: ErrorMessages.REQUEST_INVALID))
            return
        }
        httpRequest = HttpRequest(request: scanRequest)
        if httpRequest == nil {
            call.reject(ErrorMessages.INVALID_URL, nil, nil, buildErrorObject(message: ErrorMessages.INVALID_URL))
            return
        }

        DispatchQueue.main.async {
            let cameraViewController = CameraViewController(settings: self.settings, request: self.httpRequest)
            cameraViewController.delegate = self
            // both bridge and viewController are required, so a crash is warranted
            // swiftlint:disable:next force_unwrapping
            self.bridge!.viewController!.present(cameraViewController, animated: true)
        }
    }

    func onComplete(_ result: [String: Any]) {
        weak var weakSelf = self
        DispatchQueue.main.sync {
            guard weakSelf != nil else {
                return
            }
            // both bridge and viewController are required, so a crash is warranted
            // swiftlint:disable:next force_unwrapping
            self.bridge!.viewController!.dismiss(animated: true)
        }
        if result.isEmpty {
            self.call.reject(ErrorMessages.EMPTY_RESPONSE, nil, nil, buildErrorObject(message: ErrorMessages.EMPTY_RESPONSE))
            return
        }

        if !result.keys.contains(Keys.ERROR) {
            if settings.vibrateOnSuccess {
                AudioServicesPlayAlertSoundWithCompletion(SystemSoundID(kSystemSoundID_Vibrate)) { }
            }
            if settings.beepOnSuccess {
                if let audioData = NSDataAsset(name: "beep")?.data {
                    do {
                        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                        try AVAudioSession.sharedInstance().setActive(true)

                        player = try AVAudioPlayer(data: audioData)

                        if let unwrappedPlayer = player {
                            unwrappedPlayer.play()
                        }
                    } catch let error {
                        print(error.localizedDescription)
                    }
                }
            }
        }

        if result.keys.contains(Keys.STATUS) && result[Keys.STATUS] as? Int == 200 {
            self.call.resolve(result)
        } else {
            // errors are supposed to be String, so we should be safe here
            // swiftlint:disable force_cast
            self.call.reject(
                result.keys.contains(Keys.ERROR) ? result[Keys.ERROR] as! String : ErrorMessages.UNKNOWN_ERROR,
                result.keys.contains(Keys.STATUS) ? result[Keys.STATUS] as? String : nil,
                nil,
                result
            )
            // swiftlint:enable force_cast
        }
    }

    func onError(_ error: String) {
        // both bridge and viewController are required, so a crash is warranted
        // swiftlint:disable:next force_unwrapping
        self.bridge!.viewController!.dismiss(animated: false)
        self.call.reject(error, nil, nil, buildErrorObject(message: error))
    }
    
    func buildErrorObject(message: String) -> [String: Any] {
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = DateFormatter.Style.medium
        let timestamp = dateFormatter.string(from: Date())
        return ["message": message, "timestamp": timestamp]
    }
}
