import Foundation
import Combine
import AVFoundation

public enum SIPRegistrationStatus: String {
    case unregistered = "Unregistered"
    case registering = "Registering..."
    case ok = "Registered"
    case fail = "Registration Failed"
}

public enum SIPCallState: String {
    case idle = "Idle"
    case incoming = "Incoming Call"
    case ringing = "Ringing..."
    case established = "Connected"
}

private func baresipEventCallback(ev: bevent_ev, event: OpaquePointer?, arg: UnsafeMutableRawPointer?) {
    guard let arg = arg, let event = event else { return }
    let manager = Unmanaged<BaresipManager>.fromOpaque(arg).takeUnretainedValue()
    manager.handleBaresipEvent(ev, event: event)
}

public class BaresipManager: ObservableObject {
    public static let shared = BaresipManager()
    
    @Published public var registrationStatus: SIPRegistrationStatus = .unregistered
    @Published public var callState: SIPCallState = .idle
    @Published public var activeCallRemoteUri: String = ""
    @Published public var logMessages: [String] = []
    @Published public var isSpeakerPhone: Bool = false
    
    @Published public var callerId: String = ""
    @Published public var loggedId: String = ""
    @Published public var registeredAor: String = ""
    
    private var isRunning = false
    private var ua: OpaquePointer? = nil
    private var activeCall: OpaquePointer? = nil
    
    private init() {
        if UserDefaults.standard.string(forKey: "SIP_AOR") == nil {
            // Set default Plivo credentials from Android assets
            let defaultAor = "<sip:qa1441019378148963@phone.plivo.com>;auth_user=qa1441019378148963;auth_pass=71e61a"
            UserDefaults.standard.set(defaultAor, forKey: "SIP_AOR")
            UserDefaults.standard.set("+16143726410", forKey: "SIP_CALLER_ID")
            UserDefaults.standard.set("5e2cdc51-5554-4fa4-bb50-24de57b4c7a4", forKey: "SIP_LOGGED_ID")
        }
        
        self.callerId = UserDefaults.standard.string(forKey: "SIP_CALLER_ID") ?? ""
        self.loggedId = UserDefaults.standard.string(forKey: "SIP_LOGGED_ID") ?? ""
        self.registeredAor = UserDefaults.standard.string(forKey: "SIP_AOR") ?? ""
    }
    
    public func saveCustomHeaders(callerId: String, loggedId: String) {
        DispatchQueue.main.async {
            self.callerId = callerId
            self.loggedId = loggedId
            UserDefaults.standard.set(callerId, forKey: "SIP_CALLER_ID")
            UserDefaults.standard.set(loggedId, forKey: "SIP_LOGGED_ID")
            self.log("Saved custom headers: CallerID=\(callerId), LoggedID=\(loggedId)")
        }
    }
    
    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            log("AVAudioSession successfully configured and activated.")
        } catch {
            log("Failed to configure/activate AVAudioSession: \(error.localizedDescription)")
        }
    }
    
    public func toggleSpeakerphone() {
        let session = AVAudioSession.sharedInstance()
        do {
            if isSpeakerPhone {
                try session.overrideOutputAudioPort(.none)
                DispatchQueue.main.async {
                    self.isSpeakerPhone = false
                }
                log("Audio routed to receiver (earpiece).")
            } else {
                try session.overrideOutputAudioPort(.speaker)
                DispatchQueue.main.async {
                    self.isSpeakerPhone = true
                }
                log("Audio routed to speakerphone.")
            }
        } catch {
            log("Failed to toggle speakerphone: \(error.localizedDescription)")
        }
    }
    
    private func requestMicrophonePermission() {
        let session = AVAudioSession.sharedInstance()
        switch session.recordPermission {
        case .undetermined:
            log("Microphone permission: Undetermined. Requesting...")
            session.requestRecordPermission { granted in
                self.log("Microphone permission request result: \(granted)")
                if granted {
                    self.configureAudioSession()
                }
            }
        case .denied:
            log("Microphone permission: Denied. Please enable it in Settings.")
        case .granted:
            log("Microphone permission: Granted.")
            configureAudioSession()
        @unknown default:
            break
        }
    }
    
    public func start() {
        guard !isRunning else { return }
        isRunning = true
        
        log("Starting Baresip SIP Stack...")
        
        // Setup Audio Session and request microphone permission
        configureAudioSession()
        requestMicrophonePermission()
        
        // 1. Set config path to application support directory
        let fileManager = FileManager.default
        let urls = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        if let appSupportURL = urls.first {
            let configURL = appSupportURL.appendingPathComponent("Baresip")
            try? fileManager.createDirectory(at: configURL, withIntermediateDirectories: true, attributes: nil)
            let configPath = configURL.path
            log("Config path set to: \(configPath)")
            conf_path_set(configPath)
        }
        
        // 2. Initialize Libre (re)
        let err_re = libre_init()
        if err_re != 0 {
            log("Failed to initialize Libre: error \(err_re)")
            return
        }
        
        // 3. Load configurations
        let err_conf = conf_configure()
        if err_conf != 0 {
            log("Warning: conf_configure returned \(err_conf)")
        }
        
        // 3.1 Initialize async thread pool
        re_thread_async_init(4)
        
        // 3.2 Initialize Baresip core
        let err_baresip = baresip_init(conf_config())
        if err_baresip != 0 {
            log("Failed to initialize Baresip core: error \(err_baresip)")
            return
        }
        
        // 4. Initialize User Agent
        let err_ua = ua_init("BaresipIOS", true, true, true)
        if err_ua != 0 {
            log("Failed to initialize User Agent: error \(err_ua)")
            return
        }
        
        // 5. Load statically compiled modules
        conf_modules()
        
        // 6. Register for Baresip events
        let selfPointer = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        bevent_register(baresipEventCallback, selfPointer)
        
        // 7. Start the event loop thread
        Thread.detachNewThread {
            self.log("Baresip event loop thread started.")
            re_main(nil)
            self.log("Baresip event loop thread exited.")
        }
        
        // 8. Auto-register on startup if there is a saved AOR
        if !self.registeredAor.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.log("Auto-registering saved account: \(self.registeredAor)")
                self.registerAccount(aor: self.registeredAor)
            }
        }
    }
    
    public func stop() {
        guard isRunning else { return }
        log("Stopping Baresip SIP Stack...")
        
        bevent_unregister(baresipEventCallback)
        ua_close()
        baresip_close()
        re_thread_async_close()
        libre_close()
        isRunning = false
        
        DispatchQueue.main.async {
            self.registrationStatus = .unregistered
            self.callState = .idle
            self.activeCall = nil
            self.ua = nil
        }
    }
    
    public func registerAccount(aor: String) {
        log("Registering account: \(aor)")
        
        DispatchQueue.main.async {
            self.registeredAor = aor
            UserDefaults.standard.set(aor, forKey: "SIP_AOR")
        }
        
        // If there's an existing UA, release it
        if let existingUA = self.ua {
            ua_unregister(existingUA)
            ua_destroy(existingUA)
            self.ua = nil
        }
        
        // Allocate a new UA with AOR (Address of Record)
        // Format: <sip:username:password@domain.com>;transport=tls;regint=600
        var newUA: OpaquePointer? = nil
        let err = ua_alloc(&newUA, aor)
        if err == 0 && newUA != nil {
            self.ua = newUA
            ua_register(newUA)
        } else {
            log("Failed to allocate User Agent: error \(err)")
            DispatchQueue.main.async {
                self.registrationStatus = .fail
            }
        }
    }
    
    private func addCustomHeader(name: String, value: String) {
        guard let ua = self.ua else { return }
        
        name.withCString { namePtr in
            var namePl = pl(p: namePtr, l: name.utf8.count)
            value.withCString { valuePtr in
                var valuePl = pl(p: valuePtr, l: value.utf8.count)
                ua_add_custom_hdr(ua, &namePl, &valuePl)
            }
        }
    }
    
    private func removeCustomHeader(name: String) {
        guard let ua = self.ua else { return }
        
        name.withCString { namePtr in
            var namePl = pl(p: namePtr, l: name.utf8.count)
            ua_rm_custom_hdr(ua, &namePl)
        }
    }
    
    private func getAorDomain() -> String {
        guard !registeredAor.isEmpty else { return "phone.plivo.com" }
        let parts = registeredAor.components(separatedBy: "@")
        guard parts.count > 1 else { return "phone.plivo.com" }
        let hostPart = parts[1].components(separatedBy: ";")[0]
        let hostClean = hostPart.components(separatedBy: ":")[0]
        let hostBrackets = hostClean.replacingOccurrences(of: ">", with: "").replacingOccurrences(of: "<", with: "")
        return hostBrackets.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    public func makeCall(toUri: String) {
        guard let ua = self.ua else {
            log("Error: No registered account to place a call")
            return
        }
        log("Raw dial input: \(toUri)")
        
        // Clean the destination number
        var cleanDest = toUri
        if cleanDest.hasPrefix("sip:") {
            cleanDest = String(cleanDest.dropFirst(4))
        }
        if let atIndex = cleanDest.firstIndex(of: "@") {
            cleanDest = String(cleanDest[..<atIndex])
        }
        if let semiIndex = cleanDest.firstIndex(of: ";") {
            cleanDest = String(cleanDest[..<semiIndex])
        }
        if let questIndex = cleanDest.firstIndex(of: "?") {
            cleanDest = String(cleanDest[..<questIndex])
        }
        
        // Resolve Plivo dynamic parameters
        let fromPhoneNumber = callerId.isEmpty ? "+16143726410" : callerId
        let activeLoggedId = loggedId.isEmpty ? "5e2cdc51-5554-4fa4-bb50-24de57b4c7a4" : loggedId
        
        // Remove old headers (if any) and inject the actual headers
        removeCustomHeader(name: "X-PH-CallerId")
        removeCustomHeader(name: "X-PH-LoggedId")
        addCustomHeader(name: "X-PH-CallerId", value: fromPhoneNumber)
        addCustomHeader(name: "X-PH-LoggedId", value: activeLoggedId)
        
        // Build the correct standard SIP URI
        let plivoDomain = getAorDomain()
        let sipUri = "sip:\(cleanDest)@\(plivoDomain);user=phone"
        log("Calling routing URI: \(sipUri)")
        
        var call: OpaquePointer? = nil
        // vidmode: 0 = off, 1 = on
        let err = ua_connect(ua, &call, nil, sipUri, VIDMODE_OFF)
        if err == 0 && call != nil {
            self.activeCall = call
        } else {
            log("Failed to place call: error \(err)")
        }
    }
    
    public func answerCall() {
        guard let call = self.activeCall, let ua = self.ua else {
            log("Error: No active call to answer")
            return
        }
        log("Answering incoming call...")
        ua_answer(ua, call, VIDMODE_OFF)
    }
    
    public func hangupCall() {
        guard let call = self.activeCall, let ua = self.ua else {
            log("No active call to hang up")
            return
        }
        log("Hanging up call...")
        ua_hangup(ua, call, 0, nil)
    }
    
    fileprivate func handleBaresipEvent(_ ev: bevent_ev, event: OpaquePointer) {
        let evName = String(cString: bevent_str(ev))
        let text = bevent_get_text(event) != nil ? String(cString: bevent_get_text(event)) : ""
        let callPtr = bevent_get_call(event)
        log("Baresip Event: \(evName) \(text)")
        
        if ev == BEVENT_SIPSESS_CONN {
            if let msgPtr = bevent_get_msg(event) {
                if let uaPtr = uag_find_msg(msgPtr) {
                    log("Accepting incoming SIP session connection...")
                    let err = ua_accept(uaPtr, msgPtr)
                    if err != 0 {
                        log("Failed to accept incoming SIP session: error \(err)")
                    }
                } else {
                    log("Error: User Agent not found for incoming SIP session message.")
                }
            } else {
                log("Error: SIP message pointer is nil for SIPSESS_CONN event.")
            }
            return
        }
        
        DispatchQueue.main.async {
            switch ev {
            // Registration Events
            case BEVENT_REGISTERING:
                self.registrationStatus = .registering
            case BEVENT_REGISTER_OK:
                self.registrationStatus = .ok
            case BEVENT_REGISTER_FAIL:
                self.registrationStatus = .fail
            case BEVENT_UNREGISTERING:
                self.registrationStatus = .unregistered
                
            // Call Events
            case BEVENT_CALL_INCOMING:
                self.activeCall = callPtr
                self.callState = .incoming
                self.activeCallRemoteUri = text
            case BEVENT_CALL_OUTGOING:
                self.activeCall = callPtr
                self.callState = .ringing
                self.activeCallRemoteUri = text
            case BEVENT_CALL_RINGING:
                self.callState = .ringing
            case BEVENT_CALL_ESTABLISHED:
                self.callState = .established
                if self.activeCall == nil {
                    self.activeCall = callPtr
                }
            case BEVENT_CALL_CLOSED:
                self.callState = .idle
                self.activeCall = nil
                self.activeCallRemoteUri = ""
                self.isSpeakerPhone = false
                
            default:
                break
            }
        }
    }
    
    private func log(_ message: String) {
        print("[BaresipManager] \(message)")
        DispatchQueue.main.async {
            self.logMessages.append(message)
            if self.logMessages.count > 100 {
                self.logMessages.removeFirst()
            }
        }
    }
}
