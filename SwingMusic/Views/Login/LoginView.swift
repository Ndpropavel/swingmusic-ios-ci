import SwiftUI
import os
import AVFoundation

private let logger = Logger(subsystem: "com.swingmusic.app", category: "LoginView")

/// Server address + sign-in. The address is checked against GET /onboarding-data before signing in.
struct ServerConfigView: View {
    enum ProbeState: Equatable {
        case unknown
        case checking
        case reachable(ServerProbe)
        case failed(String)
    }

    @Environment(AppState.self) var state
    @State private var server = API.shared.isServerConfigured ? API.shared.base : ""
    @State private var user = ""
    @State private var pass = ""
    @State private var email = ""
    @State private var confirm = ""
    /// Create Account instead of Sign In (e-mail accounts, `POST /api/auth/register`).
    @State private var registering = false
    @State private var loading = false
    @State private var error: String?
    @State private var tlsHint = false
    /// Set when the server answers 403 "banned": the reason to show with the appeal button.
    @State private var banReason: String?
    @State private var probe: ProbeState = .unknown
    @AppStorage(Net.allowInsecureTLSKey) private var allowInsecureTLS = false
    @State private var showScanner = false
    @FocusState private var focus: Field?

    private enum Field { case server, user, pass, email, confirm }

    private var trimmedServer: String { server.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSignIn: Bool {
        guard !loading, !trimmedServer.isEmpty else { return false }
        if registering {
            return !email.trimmingCharacters(in: .whitespaces).isEmpty && !pass.isEmpty
        }
        return !user.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        VStack(spacing: 12) {
                            Image("Logo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 72, height: 72)
                                .accessibilityHidden(true)
                            Text(verbatim: "Swing Music")
                                .font(.title2.weight(.semibold))
                            Text("Sign in to your server")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 16)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                if let banReason {
                    Section {
                        BannedNotice(
                            reason: banReason,
                            login: registering ? email : user
                        ) {
                            withAnimation { self.banReason = nil }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                    .transition(.opacity)
                }

                if let notice = state.authNotice {
                    Section {
                        Label(notice, systemImage: "lock.fill")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    TextField(text: $server, prompt: Text(verbatim: "http://192.168.1.10:1970")) {
                        Text("Server address")
                    }
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .server)
                    .submitLabel(.next)
                    .onSubmit {
                        focus = .user
                        Task { await checkServer() }
                    }
                    .onChange(of: server) { _, _ in
                        if probe != .checking { probe = .unknown }
                    }

                    Button {
                        Task { await checkServer() }
                    } label: {
                        HStack {
                            Text("Check Connection")
                            Spacer()
                            probeBadge
                        }
                    }
                    .disabled(trimmedServer.isEmpty || probe == .checking)

                    if let detail = probeDetail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(probeIsFailure ? Color.red : Color.secondary)
                    }
                } header: {
                    Text("Server")
                } footer: {
                    Text("The address of your Swing Music server. It listens on port 1970 unless you changed it.")
                }

                Section {
                    Picker(selection: $registering) {
                        Text("Sign In").tag(false)
                        Text("Create Account").tag(true)
                    } label: {
                        Text("Account")
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: registering) { _, nowRegistering in
                        error = nil
                        // An e-mail typed on the Sign In tab belongs in the e-mail field.
                        if nowRegistering, email.isEmpty, user.contains("@") {
                            email = user.trimmingCharacters(in: .whitespaces)
                            user = ""
                        }
                    }

                    if registering {
                        TextField(text: $email, prompt: Text(verbatim: "me@example.com")) { Text("E-mail") }
                            .keyboardType(.emailAddress)
                            .textContentType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .email)
                            .submitLabel(.next)
                            .onSubmit { focus = .user }
                        TextField(text: $user, prompt: Text("Username (optional)")) { Text("Username") }
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .user)
                            .submitLabel(.next)
                            .onSubmit { focus = .pass }
                        SecureField(text: $pass, prompt: Text("Password")) { Text("Password") }
                            .textContentType(.newPassword)
                            .focused($focus, equals: .pass)
                            .submitLabel(.next)
                            .onSubmit { focus = .confirm }
                        SecureField(text: $confirm, prompt: Text("Repeat Password")) { Text("Repeat Password") }
                            .textContentType(.newPassword)
                            .focused($focus, equals: .confirm)
                            .submitLabel(.go)
                            .onSubmit { Task { await go() } }
                    } else {
                        TextField(text: $user, prompt: Text("Username or e-mail")) { Text("Username") }
                            .textContentType(.username)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .user)
                            .submitLabel(.next)
                            .onSubmit { focus = .pass }
                        SecureField(text: $pass, prompt: Text("Password")) { Text("Password") }
                            .textContentType(.password)
                            .focused($focus, equals: .pass)
                            .submitLabel(.go)
                            .onSubmit { Task { await go() } }
                    }
                } header: {
                    Text("Account")
                } footer: {
                    if registering {
                        Text("At least 8 characters. The first account on a new server becomes its administrator.")
                    }
                }

                Section {
                    Button {
                        Task { await go() }
                    } label: {
                        HStack {
                            Spacer()
                            if loading {
                                ProgressView().tint(.white)
                            } else {
                                (registering ? Text("Create Account") : Text("Sign In"))
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            Spacer()
                        }
                        .frame(height: 28)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .contentShape(Capsule(style: .continuous))
                        .modifier(PurpleLiquidGlassBackground())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSignIn)
                    .opacity(canSignIn || loading ? 1 : 0.5)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .accessibilityLabel(registering ? Text("Create Account") : Text("Sign In"))

                    if let error {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .accessibilityHidden(true)
                            Text(error)
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
                    }

                    if tlsHint {
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle(isOn: $allowInsecureTLS) {
                                Text("Allow self-signed certificate")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            Text("Your server's certificate isn't trusted by iOS (e.g. mkcert or your own CA). Enabling this trusts it for this server only — then tap Sign In again.")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    }
                }

                Section {
                    Button {
                        showScanner = true
                    } label: {
                        Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                    }
                } footer: {
                    Text("In the web app: Settings → Pair device.")
                }
            }
            .navigationTitle(Text("Sign In"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showScanner) {
                QRScannerSheet { payload in
                    Task { await handleQR(payload) }
                }
            }
        }
    }

    @ViewBuilder
    private var probeBadge: some View {
        switch probe {
        case .unknown:
            EmptyView()
        case .checking:
            ProgressView()
        case .reachable:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityLabel(Text("Server reachable"))
        case .failed:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
                .accessibilityLabel(Text("Server not reachable"))
        }
    }

    private var probeIsFailure: Bool {
        if case .failed = probe { return true }
        return false
    }

    private var probeDetail: String? {
        switch probe {
        case .unknown, .checking:
            return nil
        case .reachable(let info):
            if info.onboardingComplete == false || info.adminExists == false {
                return String(localized: "login.notSetUp", defaultValue: "The server is reachable but not set up yet. Finish the setup in its web interface first.")
            }
            return String(localized: "login.reachable", defaultValue: "Connected to \(API.shared.base).")
        case .failed(let message):
            return message
        }
    }

    /// GET /onboarding-data over https and http; remembers the form that answered.
    @discardableResult
    private func checkServer() async -> Bool {
        guard !trimmedServer.isEmpty else { return false }
        probe = .checking
        do {
            let (base, info) = try await API.shared.probeServer(trimmedServer)
            API.shared.base = base
            server = base
            probe = .reachable(info)
            tlsHint = false
            return true
        } catch {
            probe = .failed(error.localizedDescription)
            if Self.looksLikeTLSFailure(error) { tlsHint = true }
            return false
        }
    }

    private func go() async {
        guard canSignIn else {
            if trimmedServer.isEmpty {
                withAnimation { error = String(localized: "login.enterServer", defaultValue: "Please enter your server address.") }
            }
            return
        }
        if registering, let problem = AccountAuth.validateRegistration(
            email: email, password: pass, confirm: confirm, username: user) {
            withAnimation { error = problem.message }
            return
        }
        loading = true
        error = nil
        defer { loading = false }
        let name = user.trimmingCharacters(in: .whitespaces)
        do {
            if registering {
                try await state.register(server: trimmedServer, email: email.trimmingCharacters(in: .whitespaces),
                                         username: name, pass: pass)
            } else if name.contains("@") {
                // E-mail accounts (server: POST /api/auth/login)
                try await state.loginWithEmail(server: trimmedServer, email: name, pass: pass)
            } else {
                try await state.login(server: trimmedServer, user: name, pass: pass)
            }
            pass = ""
            confirm = ""
        } catch {
            if case APIError.banned(let reason) = error {
                withAnimation {
                    self.banReason = reason ?? String(localized: "account.banned", defaultValue: "This account is banned on this server.")
                    self.error = nil
                }
                return
            }
            withAnimation {
                self.error = error.localizedDescription
                if Self.looksLikeTLSFailure(error) { tlsHint = true }
            }
        }
    }

    private static func looksLikeTLSFailure(_ error: Error) -> Bool {
        var underlying: Error = error
        if case APIError.network(let e) = error { underlying = e }
        let ns = underlying as NSError
        if ns.domain == NSURLErrorDomain {
            switch ns.code {
            case NSURLErrorSecureConnectionFailed,
                 NSURLErrorServerCertificateUntrusted,
                 NSURLErrorServerCertificateHasBadDate,
                 NSURLErrorServerCertificateHasUnknownRoot,
                 NSURLErrorServerCertificateNotYetValid,
                 NSURLErrorClientCertificateRejected:
                return true
            default: break
            }
        }
        return false
    }

    private func handleQR(_ payload: String) async {
        showScanner = false
        loading = true
        error = nil
        defer { loading = false }

        guard let auth = Self.parseQRPayload(payload), !auth.server.isEmpty else {
            error = String(localized: "login.badQR", defaultValue: "This QR code is not a Swing Music pairing code.")
            return
        }
        server = auth.server
        do {
            if let code = auth.code {
                try await state.loginWithPairingCode(server: auth.server, code: code)
            } else if let token = auth.token {
                try await state.loginWithToken(server: auth.server, token: token)
            } else if let user = auth.user, let pass = auth.pass {
                try await state.login(server: auth.server, user: user, pass: pass)
            } else {
                error = String(localized: "login.badQR", defaultValue: "This QR code is not a Swing Music pairing code.")
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// The web client's pairing QR is "<server> <code>"; JSON and URL forms are accepted too.
    static func parseQRPayload(_ payload: String) -> QRAuthPayload? {
        let text = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = text.components(separatedBy: " ")
        if parts.count == 2, parts[0].contains("://") {
            return QRAuthPayload(server: parts[0], token: nil, user: nil, pass: nil, code: parts[1])
        }
        if let data = text.data(using: .utf8), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let server = (json["server"] as? String) ?? (json["base"] as? String)
            return QRAuthPayload(server: server ?? "", token: json["token"] as? String, user: json["username"] as? String, pass: json["password"] as? String, code: json["code"] as? String)
        }
        if let c = URLComponents(string: text), let items = c.queryItems {
            var q: [String: String] = [:]
            for item in items { q[item.name.lowercased()] = item.value ?? "" }
            if let s = q["server"] { return QRAuthPayload(server: s, token: q["token"], user: q["username"], pass: q["password"], code: q["code"]) }
        }
        return nil
    }
}

private struct PurpleLiquidGlassBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(Color.appAccent), in: Capsule(style: .continuous))
        } else {
            content
                .background(Color.blue, in: Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(.white.opacity(0.22), lineWidth: 0.6)
                )
        }
    }
}

struct QRAuthPayload: Equatable {
    let server: String
    let token: String?
    let user: String?
    let pass: String?
    let code: String?
}

private struct QRScannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCode: (String) -> Void
    var body: some View {
        ZStack {
            QRCodeScannerView { value in
                onCode(value)
                dismiss()
            }
            .ignoresSafeArea()
            ScannerOverlay().ignoresSafeArea()
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(10)
                            .background(.black.opacity(0.5), in: Circle())
                    }
                    .padding(20)
                }
                Spacer()
            }
            VStack {
                Spacer()
                Text("Point your camera at the QR code")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.vertical, 12)
                    .padding(.horizontal, 20)
                    .background(.black.opacity(0.5), in: Capsule())
                    .padding(.bottom, 80)
            }
        }
    }
}

private struct ScannerOverlay: View {
    private let cutoutSize: CGFloat = 250
    private let cornerLength: CGFloat = 30
    private let cornerWidth: CGFloat = 4
    var body: some View {
        GeometryReader { geo in
            let rect = CGRect(x: (geo.size.width - cutoutSize) / 2, y: (geo.size.height - cutoutSize) / 2 - 40, width: cutoutSize, height: cutoutSize)
            ZStack {
                Rectangle().fill(.black.opacity(0.55)).reverseMask {
                    RoundedRectangle(cornerRadius: 20, style: .continuous).frame(width: cutoutSize, height: cutoutSize).position(x: rect.midX, y: rect.midY)
                }
                ViewfinderCorners(rect: rect, length: cornerLength, width: cornerWidth, radius: 20).stroke(.white, lineWidth: cornerWidth)
            }
        }
    }
}

private extension View {
    func reverseMask<Mask: View>(@ViewBuilder _ mask: () -> Mask) -> some View {
        self.mask(ZStack { Rectangle(); mask().blendMode(.destinationOut) }.compositingGroup())
    }
}

private struct ViewfinderCorners: Shape {
    let rect: CGRect; let length: CGFloat; let width: CGFloat; let radius: CGFloat
    func path(in _: CGRect) -> Path {
        var p = Path(); let r = radius; let l = length
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + r + l)); p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + r + l, y: rect.minY))
        p.move(to: CGPoint(x: rect.maxX - r - l, y: rect.minY)); p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + r + l))
        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - r - l)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - r - l, y: rect.maxY))
        p.move(to: CGPoint(x: rect.minX + r + l, y: rect.maxY)); p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - r - l))
        return p
    }
}

private struct QRCodeScannerView: UIViewControllerRepresentable {
    let onFound: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerViewController {
        let vc = ScannerViewController(); vc.onFound = onFound; return vc
    }
    func updateUIViewController(_ uiViewController: ScannerViewController, context: Context) {}
}

private final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onFound: ((String) -> Void)?; private let session = AVCaptureSession(); private var previewLayer: AVCaptureVideoPreviewLayer?; private var didEmit = false
    override func viewDidLoad() { super.viewDidLoad(); view.backgroundColor = .black; checkCameraPermissions() }
    private func checkCameraPermissions() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: setupSession()
        case .notDetermined: AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in if granted { DispatchQueue.main.async { self?.setupSession() } } }
        default: break
        }
    }
    private func setupSession() {
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device) else { return }
        if session.canAddInput(input) { session.addInput(input) }
        let output = AVCaptureMetadataOutput()
        if session.canAddOutput(output) { session.addOutput(output); output.setMetadataObjectsDelegate(self, queue: .main); output.metadataObjectTypes = [.qr] }
        previewLayer = AVCaptureVideoPreviewLayer(session: session); previewLayer?.videoGravity = .resizeAspectFill; previewLayer?.frame = view.bounds
        if let pl = previewLayer { view.layer.addSublayer(pl) }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.session.startRunning() }
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); previewLayer?.frame = view.bounds }
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !didEmit, let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject, let value = obj.stringValue else { return }
        didEmit = true; onFound?(value)
    }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); if session.isRunning { session.stopRunning() } }
}
