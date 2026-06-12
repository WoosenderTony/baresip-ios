import Foundation
import Combine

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

public class BaresipManager: ObservableObject {
    public static let shared = BaresipManager()
    
    @Published public var registrationStatus: SIPRegistrationStatus = .unregistered
    @Published public var callState: SIPCallState = .idle
    @Published public var activeCallRemoteUri: String = ""
    @Published public var logMessages: [String] = []
    
    private var isRunning = false
    private var ua: OpaquePointer? = nil
    private var activeCall: OpaquePointer? = nil
    
    private init() {}
    
    public func start() {
        guard !isRunning else { return }
        isRunning = true
        
        log("Starting Baresip SIP Stack...")
        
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
        
        // 3. Load configurations and modules
        let err_conf = conf_configure()
        if err_conf != 0 {
            log("Warning: conf_configure returned \(err_conf)")
        }
        
        // 4. Initialize User Agent
        let err_ua = ua_init("BaresipIOS", true, true, false)
        if err_ua != 0 {
            log("Failed to initialize User Agent: error \(err_ua)")
            return
        }
        
        // 5. Load statically compiled modules
        conf_modules()
        
        // 6. Register for Baresip events
        let selfPointer = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        bevent_register({ (ev, event, arg) in
            guard let arg = arg, let event = event else { return }
            let manager = Unmanaged<BaresipManager>.fromOpaque(arg).takeUnretainedValue()
            manager.handleBaresipEvent(ev, event: event)
        }, selfPointer)
        
        // 7. Start the event loop thread
        Thread.detachNewThread {
            self.log("Baresip event loop thread started.")
            re_main(nil)
            self.log("Baresip event loop thread exited.")
        }
    }
    
    public func stop() {
        guard isRunning else { return }
        log("Stopping Baresip SIP Stack...")
        
        bevent_unregister({ (ev, event, arg) in }) // Dummy C function pointer to match signature if needed
        ua_close()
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
    
    public func makeCall(toUri: String) {
        guard let ua = self.ua else {
            log("Error: No registered account to place a call")
            return
        }
        log("Placing call to: \(toUri)")
        
        var call: OpaquePointer? = nil
        // vidmode: 0 = off, 1 = on
        let err = ua_connect(ua, &call, nil, toUri, VIDMODE_OFF)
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
    
    private func handleBaresipEvent(_ ev: bevent_ev, event: OpaquePointer) {
        let evName = String(cString: bevent_str(ev))
        let text = bevent_get_text(event) != nil ? String(cString: bevent_get_text(event)) : ""
        log("Baresip Event: \(evName) \(text)")
        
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
                self.activeCall = bevent_get_call(event)
                self.callState = .incoming
                self.activeCallRemoteUri = text
            case BEVENT_CALL_OUTGOING:
                self.activeCall = bevent_get_call(event)
                self.callState = .ringing
                self.activeCallRemoteUri = text
            case BEVENT_CALL_RINGING:
                self.callState = .ringing
            case BEVENT_CALL_ESTABLISHED:
                self.callState = .established
            case BEVENT_CALL_CLOSED:
                self.callState = .idle
                self.activeCall = nil
                self.activeCallRemoteUri = ""
                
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
