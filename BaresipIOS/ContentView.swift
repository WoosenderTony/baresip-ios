import SwiftUI

struct ContentView: View {
    @StateObject private var manager = BaresipManager.shared
    
    @State private var sipAor: String = ""
    @State private var callerId: String = ""
    @State private var loggedId: String = ""
    @State private var destinationUri: String = "+19542185461"
    
    var body: some View {
        ZStack {
            // Background Gradient
            LinearGradient(
                gradient: Gradient(colors: [Color(hex: "0D0E12"), Color(hex: "181B26")]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .onTapGesture {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
            
            ScrollView {
                VStack(spacing: 24) {
                    
                    // --- HEADER ---
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Baresip VoIP")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                            Text("iOS Native Client")
                                .font(.system(size: 14, weight: .medium, design: .rounded))
                                .foregroundColor(Color(hex: "7C8296"))
                        }
                        Spacer()
                        
                        // Stack Status Badge
                        StatusBadge(status: manager.registrationStatus)
                    }
                    .padding(.top, 16)
                    
                    // --- ACTIVE CALL SECTION ---
                    if manager.callState != .idle {
                        VStack(spacing: 16) {
                            HStack {
                                Image(systemName: manager.callState == .incoming ? "phone.arrow.down.left.fill" : "phone.arrow.up.right.fill")
                                    .foregroundColor(.white)
                                    .font(.title2)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(manager.callState.rawValue)
                                        .font(.headline)
                                        .foregroundColor(.white)
                                    Text(manager.activeCallRemoteUri)
                                        .font(.subheadline)
                                        .foregroundColor(Color(hex: "A5ADC6"))
                                        .lineLimit(1)
                                }
                                Spacer()
                                
                                Button(action: {
                                    withAnimation { manager.toggleSpeakerphone() }
                                }) {
                                    Image(systemName: manager.isSpeakerPhone ? "speaker.wave.3.fill" : "speaker.wave.1.fill")
                                        .foregroundColor(.white)
                                        .font(.system(size: 14, weight: .bold))
                                        .padding(10)
                                        .background(manager.isSpeakerPhone ? Color(hex: "3A86F0") : Color(hex: "292D3E"))
                                        .clipShape(Circle())
                                }
                            }
                            
                            HStack(spacing: 20) {
                                if manager.callState == .incoming {
                                    Button(action: {
                                        withAnimation { manager.answerCall() }
                                    }) {
                                        HStack {
                                            Image(systemName: "phone.fill")
                                            Text("Answer")
                                        }
                                        .font(.headline)
                                        .foregroundColor(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(Color(hex: "24C16C"))
                                        .cornerRadius(12)
                                    }
                                }
                                
                                Button(action: {
                                    withAnimation { manager.hangupCall() }
                                }) {
                                    HStack {
                                        Image(systemName: "phone.down.fill")
                                        Text("Hang Up")
                                    }
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color(hex: "E04C4C"))
                                    .cornerRadius(12)
                                }
                            }
                        }
                        .padding()
                        .background(Color(hex: "1F2332"))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(Color(hex: "34394F"), lineWidth: 1)
                        )
                        .cornerRadius(16)
                        .shadow(color: Color(hex: "E04C4C").opacity(0.15), radius: 20, x: 0, y: 10)
                        .transition(.slide.combined(with: .opacity))
                    }
                    
                    // --- ACCOUNT CONFIGURATION CARD ---
                    VStack(alignment: .leading, spacing: 16) {
                        Text("SIP Account Settings")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("SIP Account AOR")
                                .font(.caption)
                                .foregroundColor(Color(hex: "7C8296"))
                            
                            TextField("sip:user:password@domain.com;transport=tls", text: $sipAor)
                                .padding()
                                .background(Color(hex: "13151D"))
                                .foregroundColor(.white)
                                .cornerRadius(10)
                                .font(.system(size: 14, design: .monospaced))
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                        }
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Outbound Caller ID")
                                .font(.caption)
                                .foregroundColor(Color(hex: "7C8296"))
                            
                            TextField("+16143726410", text: $callerId)
                                .padding()
                                .background(Color(hex: "13151D"))
                                .foregroundColor(.white)
                                .cornerRadius(10)
                                .font(.system(size: 14, design: .monospaced))
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                        }
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Plivo Logged ID")
                                .font(.caption)
                                .foregroundColor(Color(hex: "7C8296"))
                            
                            TextField("5e2cdc51-5554-4fa4-bb50-24de57b4c7a4", text: $loggedId)
                                .padding()
                                .background(Color(hex: "13151D"))
                                .foregroundColor(.white)
                                .cornerRadius(10)
                                .font(.system(size: 14, design: .monospaced))
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                        }
                        
                        Button(action: {
                            manager.saveCustomHeaders(callerId: callerId, loggedId: loggedId)
                            manager.registerAccount(aor: sipAor)
                        }) {
                            Text("Save & Register")
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color(hex: "3A86F0"), Color(hex: "8338EC")]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .cornerRadius(12)
                        }
                    }
                    .padding()
                    .background(Color(hex: "161822").opacity(0.8))
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(hex: "292D3E"), lineWidth: 1)
                    )
                    
                    // --- DIALPAD / OUTBOUND CALL CARD ---
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Make a VoIP Call")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Destination SIP URI")
                                .font(.caption)
                                .foregroundColor(Color(hex: "7C8296"))
                            
                            TextField("sip:recipient@domain.com", text: $destinationUri)
                                .padding()
                                .background(Color(hex: "13151D"))
                                .foregroundColor(.white)
                                .cornerRadius(10)
                                .font(.system(size: 14, design: .monospaced))
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                        }
                        
                        Button(action: {
                            manager.makeCall(toUri: destinationUri)
                        }) {
                            HStack {
                                Image(systemName: "phone.fill")
                                Text("Start Call")
                            }
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color(hex: "3A86F0"))
                            .cornerRadius(12)
                        }
                        .disabled(manager.registrationStatus != .ok)
                        .opacity(manager.registrationStatus == .ok ? 1.0 : 0.5)
                    }
                    .padding()
                    .background(Color(hex: "161822").opacity(0.8))
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(hex: "292D3E"), lineWidth: 1)
                    )
                    
                    // --- EVENT LOGS CARD ---
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Baresip Console Logs")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                            Spacer()
                            Image(systemName: "terminal.fill")
                                .foregroundColor(Color(hex: "7C8296"))
                        }
                        
                        Divider().background(Color(hex: "292D3E"))
                        
                        ScrollViewReader { scrollView in
                            ScrollView {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(0..<manager.logMessages.count, id: \.self) { index in
                                        Text(manager.logMessages[index])
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundColor(Color(hex: "39D353"))
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                            .frame(height: 160)
                            .onChange(of: manager.logMessages.count) { _ in
                                if let lastIndex = manager.logMessages.indices.last {
                                    scrollView.scrollTo(lastIndex, anchor: .bottom)
                                }
                            }
                        }
                    }
                    .padding()
                    .background(Color(hex: "0D0E12"))
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(hex: "222530"), lineWidth: 1)
                    )
                    
                }
                .padding()
                .background(
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }
                )
            }
            .onAppear {
                self.sipAor = manager.registeredAor
                self.callerId = manager.callerId
                self.loggedId = manager.loggedId
            }
        }
    }
}

// --- SUBVIEWS & HELPERS ---

struct StatusBadge: View {
    let status: SIPRegistrationStatus
    
    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
                .shadow(color: statusColor, radius: 4)
            
            Text(status.rawValue)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(hex: "1F2332"))
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color(hex: "34394F"), lineWidth: 1)
        )
    }
    
    private var statusColor: Color {
        switch status {
        case .unregistered:
            return Color(hex: "A5ADC6")
        case .registering:
            return Color(hex: "E5A93C")
        case .ok:
            return Color(hex: "24C16C")
        case .fail:
            return Color(hex: "E04C4C")
        }
    }
}

// Extension to support Hex colors in SwiftUI
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
