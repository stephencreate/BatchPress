import Cocoa
import UniformTypeIdentifiers

// MARK: - Constants
let BP_VERSION  = "6.4"
let BP_URL      = "https://batchpress.carrd.co"
// v6.1 Liquid Glass palette — richer orange, deeper glass depth
let BP_ORANGE   = NSColor(red:0.78, green:0.26, blue:0.04, alpha:1)   // primary CTA orange
let BP_ORANGE2  = NSColor(red:0.96, green:0.44, blue:0.09, alpha:1)   // accent/highlight orange
let BP_ORANGE3  = NSColor(red:0.55, green:0.17, blue:0.02, alpha:1)   // deep shadow orange
let BP_TEXT     = NSColor(white:1, alpha:0.95)
let BP_TEXT2    = NSColor(white:1, alpha:0.62)
let BP_TEXT3    = NSColor(white:1, alpha:0.30)
let BP_BORDER   = NSColor(white:1, alpha:0.18)   // glass border
let BP_BORDER2  = NSColor(white:1, alpha:0.09)   // inner/subtle border
let BP_GLOW     = NSColor(red:0.90, green:0.38, blue:0.06, alpha:0.22) // orange inner glow
// Deep glass background — richer indigo-to-plum gradient
let BP_BG_TOP   = NSColor(red:0.055, green:0.055, blue:0.095, alpha:1)
let BP_BG_BOT   = NSColor(red:0.075, green:0.045, blue:0.125, alpha:1)

// MARK: - License System
let BP_SECRET    = "BP5-SU-2025-xK9mQvLzRtWpNjYcBd"
let BP_TRIAL_DAYS = 7
let BP_PRICE_URL  = "https://batchpress.carrd.co"

enum LicenseState {
    case trial(daysLeft: Int)
    case trialExpired
    case activated(bypass: Bool, label: String)
}

class LicenseManager {
    static let shared = LicenseManager()
    private let defaults = UserDefaults.standard

    var state: LicenseState {
        // Check stored key first
        if let key = defaults.string(forKey: "bp_license_key"), !key.isEmpty {
            let result = validate(key)
            if result.valid { return .activated(bypass: result.bypass, label: result.label) }
        }
        // Trial logic
        let firstLaunch = defaults.double(forKey: "bp_first_launch")
        let now = Date().timeIntervalSince1970
        if firstLaunch == 0 {
            defaults.set(now, forKey: "bp_first_launch")
            return .trial(daysLeft: BP_TRIAL_DAYS)
        }
        let elapsed = now - firstLaunch
        let daysLeft = BP_TRIAL_DAYS - Int(elapsed / 86400)
        return daysLeft > 0 ? .trial(daysLeft: daysLeft) : .trialExpired
    }

    func activate(_ key: String) -> Bool {
        let result = validate(key)
        if result.valid {
            defaults.set(key.uppercased().trimmingCharacters(in:.whitespacesAndNewlines), forKey: "bp_license_key")
            return true
        }
        return false
    }

    struct ValidationResult { var valid: Bool; var bypass: Bool; var label: String }

    func validate(_ key: String) -> ValidationResult {
        let k = String(key.uppercased().unicodeScalars.filter { "0123456789ABCDEF".unicodeScalars.contains($0) })  // ignores dashes, spaces, newlines, odd dash characters
        guard k.count == 32 else { return ValidationResult(valid: false, bypass: false, label: "") }
        guard let raw = hexToBytes(k), raw.count == 16 else { return ValidationResult(valid: false, bypass: false, label: "") }
        guard raw[0] == 0x42, raw[1] == 0x50 else { return ValidationResult(valid: false, bypass: false, label: "") }

        let payload  = Array(raw[0..<12])
        let macIn    = Array(raw[12..<16])
        let macExp   = hmacSHA256(key: Array(BP_SECRET.utf8), data: payload).prefix(4)

        guard Array(macExp) == macIn else { return ValidationResult(valid: false, bypass: false, label: "") }


        let flag = raw[2]
        let keyLabel: String
        switch flag {
        case 0xFF: keyLabel = "Owner Key"
        case 0xFE: keyLabel = "Friend Key"
        case 0xFD: keyLabel = "Colleague Key"
        default:   keyLabel = "Licensed"
        }
        return ValidationResult(valid: true, bypass: isBypass(raw), label: keyLabel)
    }

    private func isBypass(_ raw: [UInt8]) -> Bool { raw[2] == 0xFF || raw[2] == 0xFE || raw[2] == 0xFD }

    private func hexToBytes(_ hex: String) -> [UInt8]? {
        var bytes = [UInt8]()
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2)
            guard let byte = UInt8(hex[idx..<next], radix: 16) else { return nil }
            bytes.append(byte)
            idx = next
        }
        return bytes
    }

    private func hmacSHA256(key: [UInt8], data: [UInt8]) -> [UInt8] {
        let blockSize = 64
        var k = key.count > blockSize ? sha256(key) : key
        while k.count < blockSize { k.append(0) }
        var ipad = k.map { $0 ^ 0x36 }
        var opad = k.map { $0 ^ 0x5C }
        ipad += data
        opad += sha256(ipad)
        return sha256(opad)
    }

    private func sha256(_ data: [UInt8]) -> [UInt8] {
        var digest = [UInt8](repeating: 0, count: 32)
        var k = [UInt32](repeating: 0, count: 8)
        // Standard SHA-256 constants
        let h0: [UInt32] = [0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,
                             0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19]
        let K: [UInt32] = [
            0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
            0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
            0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
            0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
            0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
            0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
            0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
            0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2]

        var msg = data
        let origBits = UInt64(msg.count) * 8
        msg.append(0x80)
        while msg.count % 64 != 56 { msg.append(0) }
        for i in (0..<8).reversed() { msg.append(UInt8((origBits >> (i*8)) & 0xFF)) }

        k = h0
        for chunk in stride(from: 0, to: msg.count, by: 64) {
            var w = [UInt32](repeating: 0, count: 64)
            for i in 0..<16 {
                let j = chunk + i*4
                w[i] = UInt32(msg[j])<<24 | UInt32(msg[j+1])<<16 | UInt32(msg[j+2])<<8 | UInt32(msg[j+3])
            }
            for i in 16..<64 {
                let s0 = w[i-15].rotateRight(7)  ^ w[i-15].rotateRight(18) ^ (w[i-15] >> 3)
                let s1 = w[i-2].rotateRight(17)  ^ w[i-2].rotateRight(19)  ^ (w[i-2]  >> 10)
                w[i] = w[i-16] &+ s0 &+ w[i-7] &+ s1
            }
            var (a,b,c,d,e,f,g,h) = (k[0],k[1],k[2],k[3],k[4],k[5],k[6],k[7])
            for i in 0..<64 {
                let S1   = e.rotateRight(6) ^ e.rotateRight(11) ^ e.rotateRight(25)
                let ch   = (e & f) ^ (~e & g)
                let temp1 = h &+ S1 &+ ch &+ K[i] &+ w[i]
                let S0   = a.rotateRight(2) ^ a.rotateRight(13) ^ a.rotateRight(22)
                let maj  = (a & b) ^ (a & c) ^ (b & c)
                let temp2 = S0 &+ maj
                h=g; g=f; f=e; e=d &+ temp1; d=c; c=b; b=a; a=temp1 &+ temp2
            }
            k[0] = k[0] &+ a; k[1] = k[1] &+ b; k[2] = k[2] &+ c; k[3] = k[3] &+ d
            k[4] = k[4] &+ e; k[5] = k[5] &+ f; k[6] = k[6] &+ g; k[7] = k[7] &+ h
        }
        for i in 0..<8 { for j in (0..<4).reversed() { digest[i*4+(3-j)] = UInt8((k[i] >> (j*8)) & 0xFF) } }
        return digest
    }
}

extension UInt32 {
    func rotateRight(_ n: Int) -> UInt32 { (self >> n) | (self << (32 - n)) }
}

// MARK: - Activation Window
class ActivationWindowController: NSWindowController {
    var onActivated: (() -> Void)?
    var keyField:    NSTextField!
    var statusLbl:   NSTextField!
    var activateBtn: NSButton!
    static var shared: ActivationWindowController?

    convenience init(onActivated: @escaping () -> Void) {
        let win = NSWindow(
            contentRect: NSRect(x:0, y:0, width:500, height:340),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        win.title = "BatchPress - Licence"
        win.isReleasedWhenClosed = false
        win.isOpaque = false
        win.backgroundColor = .clear
        win.level = .floating
        self.init(window: win)
        self.onActivated = onActivated
        buildUI()
    }

    func buildUI() {
        guard let win = window else { return }

        // Root vibrancy - matches main window
        let rootVFX = NSVisualEffectView(frame: NSRect(x:0,y:0,width:500,height:340))
        rootVFX.material = .hudWindow; rootVFX.blendingMode = .behindWindow
        rootVFX.state = .active; rootVFX.autoresizingMask = [.width,.height]
        win.contentView = rootVFX

        // Dark tint overlay
        let tint = NSView(frame: rootVFX.bounds); tint.wantsLayer = true
        tint.layer?.backgroundColor = NSColor(red:0.08,green:0.07,blue:0.09,alpha:0.60).cgColor
        tint.autoresizingMask = [.width,.height]; rootVFX.addSubview(tint)

        let cv = rootVFX

        // Orange header - PressCheck gradient style matching main window
        let headerVFX = NSVisualEffectView()
        headerVFX.material = .headerView; headerVFX.blendingMode = .behindWindow
        headerVFX.state = .active; headerVFX.wantsLayer = true
        headerVFX.layer?.borderWidth = 0
        headerVFX.translatesAutoresizingMaskIntoConstraints = false; cv.addSubview(headerVFX)

        let headerOrange = NSView(); headerOrange.wantsLayer = true
        let licHdrGrad = CAGradientLayer()
        licHdrGrad.colors = [
            NSColor(red:0.52,green:0.17,blue:0.02,alpha:0.85).cgColor,
            NSColor(red:0.65,green:0.24,blue:0.04,alpha:0.75).cgColor
        ]
        licHdrGrad.startPoint = CGPoint(x:0.5,y:1); licHdrGrad.endPoint = CGPoint(x:0.5,y:0)
        licHdrGrad.frame = CGRect(x:0,y:0,width:2000,height:2000)
        headerOrange.layer?.addSublayer(licHdrGrad)
        let licHdrBorder = CALayer()
        licHdrBorder.backgroundColor = NSColor(white:0,alpha:0.25).cgColor
        licHdrBorder.frame = CGRect(x:0,y:0,width:2000,height:0.5)
        headerOrange.layer?.addSublayer(licHdrBorder)
        headerOrange.translatesAutoresizingMaskIntoConstraints = false
        headerVFX.addSubview(headerOrange)

        // v6.1 Logo in activation window header
        let licIconView = NSView()
        licIconView.wantsLayer = true
        licIconView.translatesAutoresizingMaskIntoConstraints = false
        cv.addSubview(licIconView)
        let licDisc = CALayer()
        licDisc.frame = CGRect(x:0, y:0, width:28, height:28)
        licDisc.cornerRadius = 8; licDisc.masksToBounds = true
        let licDiscGrad = CAGradientLayer()
        licDiscGrad.colors = [
            NSColor(red:0.20,green:0.08,blue:0.04,alpha:0.92).cgColor,
            NSColor(red:0.10,green:0.05,blue:0.08,alpha:0.98).cgColor
        ]
        licDiscGrad.startPoint = CGPoint(x:0.3,y:1); licDiscGrad.endPoint = CGPoint(x:0.8,y:0)
        licDiscGrad.frame = licDisc.bounds; licDisc.addSublayer(licDiscGrad)
        let licRing = CALayer()
        licRing.frame = licDisc.bounds; licRing.cornerRadius = 8
        licRing.borderWidth = 1.5
        licRing.borderColor = NSColor(red:0.90,green:0.38,blue:0.06,alpha:0.80).cgColor
        licDisc.addSublayer(licRing)
        let licBP = CATextLayer()
        licBP.string = "BP"; licBP.fontSize = 10
        licBP.font   = CTFontCreateWithName("Helvetica Neue Bold" as CFString, 0, nil)
        licBP.foregroundColor = NSColor.white.cgColor
        licBP.alignmentMode = .center; licBP.contentsScale = 2
        licBP.frame = CGRect(x:0, y:7, width:28, height:14)
        licDisc.addSublayer(licBP)
        licIconView.layer?.addSublayer(licDisc)

        let logoBatch = NSTextField(labelWithString:"BATCH")
        logoBatch.font = .boldSystemFont(ofSize:13); logoBatch.textColor = .white
        logoBatch.translatesAutoresizingMaskIntoConstraints = false; cv.addSubview(logoBatch)
        let logoPress = NSTextField(labelWithString:"PRESS")
        logoPress.font = .systemFont(ofSize:9); logoPress.textColor = NSColor(white:1,alpha:0.50)
        logoPress.translatesAutoresizingMaskIntoConstraints = false; cv.addSubview(logoPress)

        // Licence status badge in header
        let licState = LicenseManager.shared.state
        let badgeText: String
        let badgeColor: NSColor
        switch licState {
        case .trial(let d): badgeText = "\(d) days left"; badgeColor = NSColor(red:0.85,green:0.55,blue:0.10,alpha:1)
        case .trialExpired: badgeText = "Trial expired";  badgeColor = NSColor(red:0.85,green:0.25,blue:0.15,alpha:1)
        case .activated(_, let label): badgeText = label; badgeColor = NSColor(red:0.20,green:0.75,blue:0.35,alpha:1)
        }
        let badgeLbl = NSTextField(labelWithString: badgeText)
        badgeLbl.font = .boldSystemFont(ofSize:10); badgeLbl.textColor = .white
        badgeLbl.wantsLayer = true
        badgeLbl.layer?.backgroundColor = badgeColor.cgColor
        badgeLbl.layer?.cornerRadius = 5
        badgeLbl.translatesAutoresizingMaskIntoConstraints = false; cv.addSubview(badgeLbl)

        // Main card
        let card = glassCard(radius:16, tint:0.06, border:0.14); cv.addSubview(card)

        // Headline
        let (headline, subtext): (String, String)
        switch licState {
        case .trial(let d):
            headline = "Activate BatchPress"
            subtext  = "You have \(d) day\(d==1 ? "" : "s") left in your trial. Enter your licence key below to unlock permanently."
        case .trialExpired:
            headline = "Trial Expired"
            subtext  = "Your 7-day trial has ended. Purchase a licence key from batchpress.carrd.co to continue."
        case .activated(_, let label):
            headline = "BatchPress - \(label)"
            subtext  = "Thank you for purchasing BatchPress."
        }

        let headLbl = NSTextField(labelWithString: headline)
        headLbl.font = .boldSystemFont(ofSize:15); headLbl.textColor = BP_TEXT
        headLbl.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(headLbl)

        let subLbl = NSTextField(wrappingLabelWithString: subtext)
        subLbl.font = .systemFont(ofSize:12); subLbl.textColor = BP_TEXT2
        subLbl.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(subLbl)

        let P: CGFloat = 16
        let licState2 = LicenseManager.shared.state
        let isActivated: Bool
        if case .activated = licState2 { isActivated = true } else { isActivated = false }
        let isTrial: Bool
        if case .trial = licState2 { isTrial = true } else { isTrial = false }
        let isExpired: Bool
        if case .trialExpired = licState2 { isExpired = true } else { isExpired = false }

        // -- ACTIVATED: show stored key as read-only display --
        if isActivated {
            let storedKey = UserDefaults.standard.string(forKey:"bp_license_key") ?? ""

            let keyDisplayCard = NSView()
            keyDisplayCard.wantsLayer = true
            keyDisplayCard.layer?.backgroundColor = NSColor(white:1,alpha:0.07).cgColor
            keyDisplayCard.layer?.cornerRadius = 12
            keyDisplayCard.layer?.borderWidth = 1.0
            keyDisplayCard.layer?.borderColor = NSColor(white:1,alpha:0.14).cgColor
            keyDisplayCard.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(keyDisplayCard)

            let keyTitleLbl = NSTextField(labelWithString:"LICENCE KEY")
            keyTitleLbl.font = .boldSystemFont(ofSize:9)
            keyTitleLbl.textColor = BP_TEXT3
            keyTitleLbl.translatesAutoresizingMaskIntoConstraints = false
            keyDisplayCard.addSubview(keyTitleLbl)

            let keyValueLbl = NSTextField(labelWithString: storedKey)
            keyValueLbl.font = .monospacedSystemFont(ofSize:11, weight:.regular)
            keyValueLbl.textColor = BP_ORANGE2
            keyValueLbl.isSelectable = true
            keyValueLbl.translatesAutoresizingMaskIntoConstraints = false
            keyDisplayCard.addSubview(keyValueLbl)

            let copyrightLbl = NSTextField(labelWithString:"BatchPress v\(BP_VERSION)  |  Copyright 2026 Stephen Underwood  |  All rights reserved.")
            copyrightLbl.font = .systemFont(ofSize:10)
            copyrightLbl.textColor = BP_TEXT3
            copyrightLbl.alignment = .center
            copyrightLbl.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(copyrightLbl)

            let closeBtn = hoverPill("Done", orange:true)
            closeBtn.target = self; closeBtn.action = #selector(continueTrial)
            closeBtn.heightAnchor.constraint(equalToConstant:32).isActive = true
            closeBtn.widthAnchor.constraint(equalToConstant:100).isActive = true
            card.addSubview(closeBtn)

            NSLayoutConstraint.activate([
                headerVFX.topAnchor.constraint(equalTo:cv.topAnchor),
                headerVFX.leadingAnchor.constraint(equalTo:cv.leadingAnchor),
                headerVFX.trailingAnchor.constraint(equalTo:cv.trailingAnchor),
                headerVFX.heightAnchor.constraint(equalToConstant:50),
                headerOrange.topAnchor.constraint(equalTo:headerVFX.topAnchor),
                headerOrange.bottomAnchor.constraint(equalTo:headerVFX.bottomAnchor),
                headerOrange.leadingAnchor.constraint(equalTo:headerVFX.leadingAnchor),
                headerOrange.trailingAnchor.constraint(equalTo:headerVFX.trailingAnchor),
                licIconView.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
                licIconView.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:12),
                licIconView.widthAnchor.constraint(equalToConstant:28),
                licIconView.heightAnchor.constraint(equalToConstant:28),
                logoBatch.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor, constant:-6),
                logoBatch.leadingAnchor.constraint(equalTo:licIconView.trailingAnchor, constant:8),
                logoPress.topAnchor.constraint(equalTo:logoBatch.bottomAnchor, constant:-1),
                logoPress.leadingAnchor.constraint(equalTo:logoBatch.leadingAnchor),
                badgeLbl.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
                badgeLbl.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-14),
                card.topAnchor.constraint(equalTo:headerVFX.bottomAnchor, constant:P),
                card.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:P),
                card.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-P),
                card.bottomAnchor.constraint(equalTo:cv.bottomAnchor, constant:-P),
                headLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:16),
                headLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:16),
                headLbl.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-16),
                subLbl.topAnchor.constraint(equalTo:headLbl.bottomAnchor, constant:6),
                subLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:16),
                subLbl.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-16),
                keyDisplayCard.topAnchor.constraint(equalTo:subLbl.bottomAnchor, constant:14),
                keyDisplayCard.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:16),
                keyDisplayCard.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-16),
                keyTitleLbl.topAnchor.constraint(equalTo:keyDisplayCard.topAnchor, constant:10),
                keyTitleLbl.leadingAnchor.constraint(equalTo:keyDisplayCard.leadingAnchor, constant:12),
                keyValueLbl.topAnchor.constraint(equalTo:keyTitleLbl.bottomAnchor, constant:4),
                keyValueLbl.leadingAnchor.constraint(equalTo:keyDisplayCard.leadingAnchor, constant:12),
                keyValueLbl.trailingAnchor.constraint(equalTo:keyDisplayCard.trailingAnchor, constant:-12),
                keyValueLbl.bottomAnchor.constraint(equalTo:keyDisplayCard.bottomAnchor, constant:-10),
                copyrightLbl.topAnchor.constraint(equalTo:keyDisplayCard.bottomAnchor, constant:12),
                copyrightLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:16),
                copyrightLbl.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-16),
                closeBtn.topAnchor.constraint(equalTo:copyrightLbl.bottomAnchor, constant:12),
                closeBtn.centerXAnchor.constraint(equalTo:card.centerXAnchor),
                closeBtn.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-16),
            ])
            return  // skip input field UI
        }

        // -- NOT ACTIVATED: show input field --
        keyField = NSTextField()
        keyField.placeholderString = "XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX"
        keyField.bezelStyle = .roundedBezel
        keyField.font = .monospacedSystemFont(ofSize:11, weight:.regular)
        keyField.wantsLayer = true
        keyField.layer?.backgroundColor = NSColor(white:1,alpha:0.07).cgColor
        keyField.layer?.cornerRadius = 8
        keyField.layer?.borderWidth = 0.5
        keyField.layer?.borderColor = NSColor(white:1,alpha:0.14).cgColor
        keyField.textColor = BP_TEXT; keyField.drawsBackground = false
        keyField.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(keyField)

        statusLbl = NSTextField(labelWithString:"")
        statusLbl.font = .systemFont(ofSize:11)
        statusLbl.textColor = NSColor(red:1,green:0.35,blue:0.25,alpha:1)
        statusLbl.alignment = .center
        statusLbl.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(statusLbl)

        activateBtn = hoverPill("Activate Licence", orange:true, size:13)
        activateBtn.target = self; activateBtn.action = #selector(activate)
        activateBtn.heightAnchor.constraint(equalToConstant:34).isActive = true
        card.addSubview(activateBtn)

        let continueBtn = hoverPill("Continue Trial")
        continueBtn.target = self; continueBtn.action = #selector(continueTrial)
        continueBtn.heightAnchor.constraint(equalToConstant:30).isActive = true
        continueBtn.isHidden = !isTrial
        card.addSubview(continueBtn)

        let buyBtn = hoverPill("Buy Licence...")
        buyBtn.target = self; buyBtn.action = #selector(buyLicence)
        buyBtn.heightAnchor.constraint(equalToConstant:30).isActive = true
        buyBtn.isHidden = !isExpired
        card.addSubview(buyBtn)

        NSLayoutConstraint.activate([
            headerVFX.topAnchor.constraint(equalTo:cv.topAnchor),
            headerVFX.leadingAnchor.constraint(equalTo:cv.leadingAnchor),
            headerVFX.trailingAnchor.constraint(equalTo:cv.trailingAnchor),
            headerVFX.heightAnchor.constraint(equalToConstant:50),
            headerOrange.topAnchor.constraint(equalTo:headerVFX.topAnchor),
            headerOrange.bottomAnchor.constraint(equalTo:headerVFX.bottomAnchor),
            headerOrange.leadingAnchor.constraint(equalTo:headerVFX.leadingAnchor),
            headerOrange.trailingAnchor.constraint(equalTo:headerVFX.trailingAnchor),
            licIconView.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
            licIconView.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:12),
            licIconView.widthAnchor.constraint(equalToConstant:28),
            licIconView.heightAnchor.constraint(equalToConstant:28),
            logoBatch.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor, constant:-6),
            logoBatch.leadingAnchor.constraint(equalTo:licIconView.trailingAnchor, constant:8),
            logoPress.topAnchor.constraint(equalTo:logoBatch.bottomAnchor, constant:-1),
            logoPress.leadingAnchor.constraint(equalTo:logoBatch.leadingAnchor),
            badgeLbl.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
            badgeLbl.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-14),
            card.topAnchor.constraint(equalTo:headerVFX.bottomAnchor, constant:P),
            card.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:P),
            card.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-P),
            card.bottomAnchor.constraint(equalTo:cv.bottomAnchor, constant:-P),
            headLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:16),
            headLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:16),
            headLbl.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-16),
            subLbl.topAnchor.constraint(equalTo:headLbl.bottomAnchor, constant:6),
            subLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:16),
            subLbl.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-16),
            keyField.topAnchor.constraint(equalTo:subLbl.bottomAnchor, constant:16),
            keyField.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:16),
            keyField.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-16),
            keyField.heightAnchor.constraint(equalToConstant:34),
            statusLbl.topAnchor.constraint(equalTo:keyField.bottomAnchor, constant:6),
            statusLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:16),
            statusLbl.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-16),
            activateBtn.topAnchor.constraint(equalTo:statusLbl.bottomAnchor, constant:12),
            activateBtn.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:16),
            activateBtn.widthAnchor.constraint(equalToConstant:160),
            continueBtn.centerYAnchor.constraint(equalTo:activateBtn.centerYAnchor),
            continueBtn.leadingAnchor.constraint(equalTo:activateBtn.trailingAnchor, constant:8),
            continueBtn.widthAnchor.constraint(equalToConstant:130),
            continueBtn.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-16),
            buyBtn.centerYAnchor.constraint(equalTo:activateBtn.centerYAnchor),
            buyBtn.leadingAnchor.constraint(equalTo:activateBtn.trailingAnchor, constant:8),
            buyBtn.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-16),
            buyBtn.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-16),
            activateBtn.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-16),
        ])
    }

    @objc func activate() {
        let key = keyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty { statusLbl.stringValue = "Please enter a licence key."; return }
        if LicenseManager.shared.activate(key) {
            statusLbl.textColor = NSColor(red:0.3,green:0.9,blue:0.4,alpha:1)
            statusLbl.stringValue = "Activated successfully! Thank you."
            // Update menu bar status via dedicated handler
            BPMenuHandler.shared.updateStatus()
            DispatchQueue.main.asyncAfter(deadline:.now() + 1.4) {
                self.window?.close()
                self.onActivated?()
            }
        } else {
            statusLbl.textColor = NSColor(red:1,green:0.35,blue:0.25,alpha:1)
            statusLbl.stringValue = "Invalid key. Please check and try again."
        }
    }

    @objc func continueTrial() {
        // If trial has expired, don't allow dismissing without a valid key
        if case .trialExpired = LicenseManager.shared.state { return }
        window?.close(); onActivated?()
    }
    @objc func buyLicence()    { if let u = URL(string: BP_PRICE_URL) { NSWorkspace.shared.open(u) } }
}

// MARK: - Global state
var fileQueue: [URL] = []
var inputFmt  = "indd"
var outputFmt = "PDF"

let fmtOutputs: [String:[String]] = [
    "indd": ["PDF","JPEG","PNG"],
    "psd":  ["JPEG","PNG","TIFF","PDF"],
    "ai":   ["JPEG","PNG"],
    "eps":  ["JPEG","PNG"],
]
let fmtExts: [String:[String]] = [
    "indd": ["indd"],
    "psd":  ["psd","psb"],
    "ai":   ["ai"],
    "eps":  ["eps"],
]
let fmtApp: [String:String]    = ["indd":"InDesign","psd":"Photoshop","ai":"Illustrator","eps":"Illustrator"]
let fmtScript: [String:String] = ["indd":"BatchExportPDF","psd":"BatchExportPS","ai":"BatchExportAI","eps":"BatchExportAI"]
let adobeVersions = ["2027","2026","2025","2024","2023","2022","2021"]

// MARK: - Helpers
// Escapes a string for embedding as a JS string literal inside a generated
// .jsx source file. Non-ASCII characters (accents, bullets, emoji, etc.) are
// escaped as \uXXXX rather than written as raw UTF-8 bytes - this matters
// because Illustrator's ExtendScript engine has been observed reading
// externally-run .jsx source text with a different default encoding than
// InDesign/Photoshop's, which can silently corrupt any non-ASCII characters
// embedded directly and break file path resolution ("file not found") even
// though the file genuinely exists.
// Illustrator's own file-resolution API has a confirmed limitation with
// literal colons in folder/file names (macOS silently stores a "/" typed
// into a Finder name as ":" on disk) - rather than continuing to fight this
// inside ExtendScript, sidestep it entirely: if the path contains a colon
// anywhere, copy the file to a safe temp location first and hand Illustrator
// that path instead, since Swift/FileManager have no trouble with colons.
func sanitizedInputPath(_ originalPath: String) -> String {
    guard originalPath.contains(":") else { return originalPath }
    let ext = (originalPath as NSString).pathExtension
    let safeName = "bp_input_\(UUID().uuidString).\(ext)"
    let dest = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(safeName)
    do {
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.copyItem(atPath: originalPath, toPath: dest.path)
        return dest.path
    } catch {
        return originalPath  // fall back to the original if copying fails for any reason
    }
}

func jsEscape(_ s: String) -> String {
    var out = ""
    for scalar in s.unicodeScalars {
        switch scalar {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        default:
            if scalar.value < 0x20 || scalar.value > 0x7E {
                out += String(format:"\\u%04x", scalar.value)
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
    }
    return out
}

// ExtendScript's File/Folder objects treat BOTH "/" and ":" as valid path
// separators on macOS (this is documented Adobe behavior, a holdover from
// classic Mac OS HFS paths). A folder/file name containing a literal colon
// - which Finder actually displays as a slash, since macOS silently swaps
// the two for legacy reasons - gets misparsed as an extra path boundary,
// splitting the path wrong and causing a false "file not found" even though
// the file exists exactly where expected.
//
// The fix: percent-encode each path *component* individually (leaving the
// real "/" separators alone), so any literal colon - or any other special
// character - survives as a literal character instead of being misread as
// a separator. ExtendScript's File/Folder constructors natively understand
// this percent-encoding scheme (the same one used by encodeURI/decodeURI),
// so this doesn't require any extra decoding step in the script itself.
func extendScriptPathEscape(_ posixPath: String) -> String {
    var allowed = CharacterSet.alphanumerics
    allowed.insert(charactersIn: "-_.~ ")
    return posixPath
        .components(separatedBy: "/")
        .map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0 }
        .joined(separator: "/")
}

func mkLabel(_ t:String,_ sz:CGFloat,_ w:Bool,_ c:NSColor) -> NSTextField {
    let f = NSTextField(labelWithString:t)
    f.font = w ? .boldSystemFont(ofSize:sz) : .systemFont(ofSize:sz)
    f.textColor = c
    f.translatesAutoresizingMaskIntoConstraints = false
    return f
}

func glassCard(radius:CGFloat=16, tint:CGFloat=0.07, border:CGFloat=0.18, glow:Bool=false, colorTint:NSColor?=nil) -> NSView {
    // v6.1 Liquid Glass card — deeper glass depth, per-section colour tinting, inner glow option
    let v = NSVisualEffectView()
    v.material     = .underWindowBackground
    v.blendingMode = .behindWindow
    v.state        = .active
    v.wantsLayer   = true
    v.layer?.cornerRadius  = radius
    v.layer?.masksToBounds = true
    v.translatesAutoresizingMaskIntoConstraints = false
    // White base tint (if tint > 0)
    if tint > 0 {
        let overlay = CALayer()
        overlay.backgroundColor = NSColor(white:1, alpha:tint).cgColor
        overlay.cornerRadius    = radius
        overlay.frame           = CGRect(x:0,y:0,width:2000,height:2000)
        v.layer?.addSublayer(overlay)
    }
    // Per-section colour tint (orange for format, purple for settings, blue for files)
    if let ct = colorTint {
        let ctLayer = CALayer()
        ctLayer.backgroundColor = ct.cgColor
        ctLayer.cornerRadius    = radius
        ctLayer.frame           = CGRect(x:0,y:0,width:2000,height:2000)
        v.layer?.addSublayer(ctLayer)
    }
    // Top-edge highlight — lighter at top for glass depth illusion
    let topHighlight = CAGradientLayer()
    topHighlight.colors = [
        NSColor(white:1, alpha:0.10).cgColor,
        NSColor(white:1, alpha:0.0).cgColor
    ]
    topHighlight.startPoint = CGPoint(x:0.5, y:1)
    topHighlight.endPoint   = CGPoint(x:0.5, y:0.6)
    topHighlight.cornerRadius = radius
    topHighlight.frame = CGRect(x:0,y:0,width:2000,height:2000)
    v.layer?.addSublayer(topHighlight)
    // Outer border
    let borderLayer = CALayer()
    borderLayer.borderColor = NSColor(white:1, alpha:border).cgColor
    borderLayer.borderWidth = 1.0
    borderLayer.cornerRadius = radius
    borderLayer.frame        = CGRect(x:0,y:0,width:2000,height:2000)
    v.layer?.addSublayer(borderLayer)
    // Optional orange inner glow (for active/accent cards)
    if glow {
        let glowLayer = CALayer()
        glowLayer.borderColor = BP_GLOW.cgColor
        glowLayer.borderWidth = 1.5
        glowLayer.cornerRadius = radius - 1
        glowLayer.frame = CGRect(x:1,y:1,width:1998,height:1998)
        v.layer?.addSublayer(glowLayer)
    }
    return v
}

func pillButton(_ title:String, orange:Bool=false, size:CGFloat=12) -> NSButton {
    let b = NSButton(title:title, target:nil, action:nil)
    b.bezelStyle = .rounded
    b.isBordered = false
    b.wantsLayer = true
    b.layer?.cornerRadius = 9
    b.layer?.backgroundColor = orange
        ? BP_ORANGE.cgColor
        : NSColor(white:1, alpha:0.11).cgColor
    b.layer?.borderWidth  = 0.5
    b.layer?.borderColor  = orange
        ? NSColor(white:1,alpha:0.25).cgColor
        : NSColor(white:1,alpha:0.18).cgColor
    b.font = .systemFont(ofSize:size, weight: orange ? .semibold : .medium)
    b.contentTintColor = orange ? .white : BP_TEXT
    b.translatesAutoresizingMaskIntoConstraints = false

    // Hover tracking
    let area = NSTrackingArea(rect:.zero, options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect], owner:b, userInfo:nil)
    b.addTrackingArea(area)
    return b
}

func glassField(_ value:String="", placeholder:String="", width:CGFloat=0, pill:Bool=false) -> NSTextField {
    let f = NSTextField()
    f.stringValue = value
    f.placeholderString = placeholder
    f.bezelStyle = .roundedBezel
    f.isBordered = false
    f.wantsLayer = true
    f.layer?.backgroundColor = NSColor(white:1, alpha:0.10).cgColor
    // pill:true = fully rounded capsule shape; default = rounded rect
    f.layer?.cornerRadius    = pill ? 15 : 10
    f.layer?.borderWidth     = 1.0
    f.layer?.borderColor     = NSColor(white:1, alpha:0.16).cgColor
    f.textColor  = BP_TEXT
    f.font       = .systemFont(ofSize:12)
    f.drawsBackground = false
    f.translatesAutoresizingMaskIntoConstraints = false
    if width > 0 { f.widthAnchor.constraint(equalToConstant:width).isActive = true }
    return f
}

func stylePopup(_ pp:NSPopUpButton, size:CGFloat=13, bold:Bool=true, height:CGFloat=28) {
    pp.font = bold ? .boldSystemFont(ofSize:size) : .systemFont(ofSize:size)
    pp.translatesAutoresizingMaskIntoConstraints = false

    if #available(macOS 26, *) {
        pp.bezelStyle  = .glass
        pp.isBordered  = true
        pp.borderShape = .roundedRectangle
        pp.contentTintColor = BP_TEXT
    } else {
        // Flat glass-pill look matching glassField, rather than the
        // default clunky native .rounded popup chrome.
        pp.bezelStyle = .shadowlessSquare
        pp.isBordered = false
        pp.wantsLayer = true
        pp.layer?.cornerRadius = 10
        pp.layer?.backgroundColor = NSColor(white:1, alpha:0.10).cgColor
        pp.layer?.borderWidth  = 1.0
        pp.layer?.borderColor  = NSColor(white:1, alpha:0.16).cgColor
        pp.contentTintColor = BP_TEXT
    }
    // Explicit height in both paths: unlike the native .rounded bezel (which
    // silently ignores over-constrained frames and always paints a small
    // fixed-height control), a custom or system-glass layer paints its full
    // frame - so an ambiguous or over-constrained height would visibly
    // balloon instead of staying hidden.
    pp.heightAnchor.constraint(equalToConstant:height).isActive = true
}

func divLine() -> NSView {
    let v = NSView()
    v.wantsLayer = true
    v.layer?.backgroundColor = NSColor(white:1, alpha:0.09).cgColor
    v.translatesAutoresizingMaskIntoConstraints = false
    v.heightAnchor.constraint(equalToConstant:0.5).isActive = true
    return v
}

// Adobe bundle identifiers
let adobeBundleIDs: [String:[String]] = [
    "InDesign":  ["com.adobe.InDesign"],
    "Photoshop": ["com.adobe.Photoshop"],
    "Illustrator": ["com.adobe.illustrator"],
]

func findAdobeApp(_ label:String) -> String {
    // 1. Check running apps first
    for app in NSWorkspace.shared.runningApplications {
        let bid = (app.bundleIdentifier ?? "").lowercased()
        let nm  = (app.localizedName   ?? "").lowercased()
        if bid.contains(label.lowercased()) || nm.contains(label.lowercased()) {
            return app.localizedName ?? "Adobe \(label)"
        }
    }
    // 2. Check known install paths
    let fm = FileManager.default
    for ver in adobeVersions {
        let name = "Adobe \(label) \(ver)"
        for p in [
            "/Applications/\(name).app",
            "/Applications/Adobe \(label)/\(name).app",
            "/Applications/Adobe \(label) \(ver)/Adobe \(label) \(ver).app"
        ] {
            if fm.fileExists(atPath:p) { return name }
        }
    }
    // 3. mdfind fallback
    let task = Process()
    task.executableURL = URL(fileURLWithPath:"/usr/bin/mdfind")
    task.arguments = ["kMDItemKind == 'Application' && kMDItemDisplayName == 'Adobe \(label)*'cd"]
    let pipe = Pipe()
    task.standardOutput = pipe
    try? task.run(); task.waitUntilExit()
    let out = String(data:pipe.fileHandleForReading.readDataToEndOfFile(), encoding:.utf8) ?? ""
    if let first = out.components(separatedBy:"\n").first(where:{ !$0.isEmpty }) {
        return URL(fileURLWithPath:first).deletingPathExtension().lastPathComponent
    }
    return ""
}

/// Returns the full .app path for a running (or installed) Adobe app,
/// suitable for passing to /usr/bin/open -a or NSWorkspace.open(withApplicationAt:).
func findAdobeAppURL(_ label:String) -> URL? {
    let lc = label.lowercased()
    // 1. Running foreground apps only (.regular policy excludes helpers/.appex/services)
    for app in NSWorkspace.shared.runningApplications {
        guard app.activationPolicy == .regular else { continue }
        let bid = (app.bundleIdentifier ?? "").lowercased()
        let nm  = (app.localizedName   ?? "").lowercased()
        guard bid.contains(lc) || nm.contains(lc) else { continue }
        // bundleURL can point to a sub-bundle — walk up to the .app root
        if let url = app.bundleURL {
            var candidate = url
            while candidate.pathExtension != "app" && candidate.path != "/" {
                candidate = candidate.deletingLastPathComponent()
            }
            if candidate.pathExtension == "app" { return candidate }
        }
    }
    // 2. Known install paths
    let fm = FileManager.default
    for ver in adobeVersions {
        let name = "Adobe \(label) \(ver)"
        for p in ["/Applications/\(name).app",
                  "/Applications/Adobe \(label)/\(name).app"] {
            if fm.fileExists(atPath:p) { return URL(fileURLWithPath:p) }
        }
    }
    // 3. mdfind fallback — filter to actual .app bundles
    let task = Process()
    task.executableURL = URL(fileURLWithPath:"/usr/bin/mdfind")
    task.arguments = ["kMDItemKind == 'Application' && kMDItemDisplayName == 'Adobe \(label)*'cd"]
    let pipe = Pipe()
    task.standardOutput = pipe
    try? task.run(); task.waitUntilExit()
    let out = String(data:pipe.fileHandleForReading.readDataToEndOfFile(), encoding:.utf8) ?? ""
    if let first = out.components(separatedBy:"\n").first(where:{ !$0.isEmpty && $0.hasSuffix(".app") }) {
        return URL(fileURLWithPath:first)
    }
    return nil
}

/// Run a JSX file in InDesign via a raw Apple Event sent directly to InDesign's
/// process — no AppleScript parsing involved at all.
///
/// The -2741 "do script" parse error happens because NSAppleScript / osascript
/// parse source text BEFORE connecting to InDesign, so they never see InDesign's
/// dictionary where "do script" is defined.
///
/// Fix: use NSAppleScript with `tell application id "com.adobe.InDesign"` (bundle ID).
/// Targeting by bundle ID causes the runtime to resolve the already-running InDesign
/// process and load its dictionary BEFORE parsing the tell block — making "do script"
/// legal. This is version-agnostic: the bundle ID is the same across all InDesign versions.
@discardableResult
func runJSXInInDesign(jsxPath: String, appName: String) -> String? {
    // Escape the path for embedding in an AppleScript string literal.
    let escaped = jsxPath
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")

    // Target InDesign by bundle ID, not display name.
    // Bundle ID is constant across all InDesign versions (2019–2026+).
    // This is what forces the runtime to load InDesign's dictionary before
    // parsing the tell block, making "do script" a known command.
    let src = """
with timeout of 600 seconds
    tell application id "com.adobe.InDesign"
        activate
        do script "\(escaped)" language javascript
    end tell
end timeout
"""
    let script = NSAppleScript(source: src)
    var err: NSDictionary?
    script?.executeAndReturnError(&err)

    if let e = err {
        return e["NSAppleScriptErrorMessage"] as? String
            ?? e[NSAppleScript.errorMessage] as? String
            ?? "InDesign script error"
    }
    return nil
}

func launchAdobeApp(_ label:String) {
    // Method 1: open by bundle identifier (works regardless of install location)
    let bundleIDs = adobeBundleIDs[label] ?? ["com.adobe.\(label)"]
    for bid in bundleIDs {
        if NSWorkspace.shared.launchApplication(withBundleIdentifier: bid,
            options: [], additionalEventParamDescriptor: nil, launchIdentifier: nil) {
            return
        }
    }
    // Method 2: known paths
    let fm = FileManager.default
    for ver in adobeVersions {
        let name = "Adobe \(label) \(ver)"
        for p in ["/Applications/\(name).app",
                  "/Applications/Adobe \(label)/\(name).app"] {
            if fm.fileExists(atPath:p) {
                NSWorkspace.shared.open(URL(fileURLWithPath:p))
                return
            }
        }
    }
    // Method 3: mdfind
    let task = Process()
    task.executableURL = URL(fileURLWithPath:"/usr/bin/mdfind")
    task.arguments = ["kMDItemKind == 'Application' && kMDItemDisplayName == 'Adobe \(label)*'cd"]
    let pipe = Pipe()
    task.standardOutput = pipe
    try? task.run(); task.waitUntilExit()
    let out = String(data:pipe.fileHandleForReading.readDataToEndOfFile(), encoding:.utf8) ?? ""
    if let first = out.components(separatedBy:"\n").first(where:{ !$0.isEmpty }) {
        NSWorkspace.shared.open(URL(fileURLWithPath:first))
    }
}
func isAdobeRunning(_ label:String) -> Bool {
    // Prefer exact bundle ID matching when we know the real bundle ID - a
    // loose "contains" match on name/ID can pick up an unrelated Adobe
    // background helper (Creative Cloud service, crash reporter, render/GPU
    // helper processes, etc.) whose name or identifier happens to contain
    // the app label, making the status light appear stuck on even after the
    // actual app has quit. Also require .regular activation policy - actual
    // foreground apps have this, background helpers/services don't, which
    // catches helpers regardless of how their bundle ID happens to be named.
    if let knownIDs = adobeBundleIDs[label] {
        return NSWorkspace.shared.runningApplications.contains { app in
            guard app.activationPolicy == .regular, let bid = app.bundleIdentifier?.lowercased() else { return false }
            return knownIDs.contains { bid == $0.lowercased() }
        }
    }
    return NSWorkspace.shared.runningApplications.contains {
        $0.activationPolicy == .regular &&
        (($0.bundleIdentifier ?? "").lowercased().contains(label.lowercased()) ||
         ($0.localizedName   ?? "").lowercased().contains(label.lowercased()))
    }
}

// MARK: - Hover button subclass
class HoverButton: NSButton {
    var normalColor: NSColor  = NSColor(white:1, alpha:0.11)
    var hoverColor:  NSColor  = NSColor(white:1, alpha:0.20)
    var isOrange = false
    var usesSystemGlass = false

    override func mouseEntered(with event:NSEvent) {
        guard !usesSystemGlass else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            self.layer?.backgroundColor = isOrange
                ? BP_ORANGE2.cgColor
                : NSColor(white:1, alpha:0.22).cgColor
        }
    }
    override func mouseExited(with event:NSEvent) {
        guard !usesSystemGlass else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            self.layer?.backgroundColor = isOrange
                ? BP_ORANGE.cgColor
                : NSColor(white:1, alpha:0.13).cgColor
        }
    }
}

func hoverPill(_ title:String, orange:Bool=false, size:CGFloat=12) -> HoverButton {
    let b = HoverButton(title:title, target:nil, action:nil)
    b.isOrange    = orange
    b.font        = .systemFont(ofSize:size, weight: orange ? .semibold : .medium)
    b.alignment   = .center
    b.translatesAutoresizingMaskIntoConstraints = false

    if #available(macOS 26, *) {
        // Real system Liquid Glass - AppKit handles legibility/vibrancy itself
        b.usesSystemGlass = true
        b.bezelStyle  = .glass
        b.isBordered  = true
        b.borderShape = .capsule
        b.contentTintColor = orange ? .white : BP_TEXT
        if orange {
            b.bezelColor = BP_ORANGE
        }
    } else {
        // Fallback for older macOS: custom-drawn pill.
        // .shadowlessSquare draws no bezel of its own, so the title centers
        // correctly within the layer we draw below (unlike .rounded, which
        // reserves its own asymmetric Aqua bezel padding).
        b.bezelStyle  = .shadowlessSquare
        b.isBordered  = false
        b.wantsLayer  = true
        b.layer?.cornerRadius = 11
        b.layer?.backgroundColor = orange
            ? BP_ORANGE.cgColor
            : NSColor(white:1, alpha:0.13).cgColor
        b.layer?.borderWidth  = 1.0
        b.layer?.borderColor  = orange
            ? NSColor(white:1, alpha:0.30).cgColor
            : NSColor(white:1, alpha:0.18).cgColor
        b.contentTintColor = orange ? .white : BP_TEXT
        let area = NSTrackingArea(rect:.zero, options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect], owner:b, userInfo:nil)
        b.addTrackingArea(area)
    }
    return b
}


// MARK: - Custom row view - no system highlight, we handle it ourselves
class BPTableRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        // Suppress system highlight - handled by layout() tinting rowCard
    }
    override var isEmphasized: Bool { get { return false } set {} }
}

// MARK: - Table delegate
class BPTableDelegate: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    weak var table:    NSTableView?
    weak var countLbl: NSTextField?
    weak var dropView: NSView?
    var allowedExts: [String] = ["indd"]

    func numberOfRows(in t:NSTableView) -> Int { fileQueue.count }

    func registerDrop() {
        table?.registerForDraggedTypes([
            NSPasteboard.PasteboardType("public.file-url"),
            NSPasteboard.PasteboardType("NSFilenamesPboardType"),
            .fileURL
        ])
        table?.draggingDestinationFeedbackStyle = .regular
    }

    func tableView(_ t:NSTableView, validateDrop info:NSDraggingInfo, proposedRow r:Int, proposedDropOperation o:NSTableView.DropOperation) -> NSDragOperation {
        t.setDropRow(-1, dropOperation:.on)
        return droppedURLs(info).contains { allowedExts.contains($0.pathExtension.lowercased()) } ? .copy : []
    }

    func tableView(_ t:NSTableView, acceptDrop info:NSDraggingInfo, row:Int, dropOperation:NSTableView.DropOperation) -> Bool {
        var added = false
        for u in droppedURLs(info) {
            if allowedExts.contains(u.pathExtension.lowercased()), !fileQueue.contains(u) { fileQueue.append(u); added = true }
        }
        if added { t.reloadData(); updateCount() }
        return added
    }

    func droppedURLs(_ info:NSDraggingInfo) -> [URL] {
        var urls:[URL] = []
        if let items = info.draggingPasteboard.readObjects(forClasses:[NSURL.self], options:[.urlReadingFileURLsOnly:true]) as? [URL] { urls = items }
        if urls.isEmpty, let names = info.draggingPasteboard.propertyList(forType:NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] {
            urls = names.map { URL(fileURLWithPath:$0) }
        }
        return urls
    }

    func tableView(_ t:NSTableView, viewFor c:NSTableColumn?, row:Int) -> NSView? {
        guard row < fileQueue.count else { return nil }
        let url = fileQueue[row]
        let ext = url.pathExtension.uppercased()

        // Each file gets its own glass card row
        let cell = NSView()

        let rowCard = BPRowCard()
        rowCard.tag = 99  // used by BPTableRowView to find and tint on selection
        rowCard.wantsLayer = true
        // v6.1 glass row card — richer depth
        rowCard.layer?.backgroundColor = NSColor(white:1, alpha:0.08).cgColor
        rowCard.layer?.cornerRadius    = 11
        rowCard.layer?.borderWidth     = 1.0
        rowCard.layer?.borderColor     = NSColor(white:1, alpha:0.16).cgColor
        rowCard.layer?.masksToBounds   = false
        rowCard.layer?.shadowColor     = NSColor.black.cgColor
        rowCard.layer?.shadowOpacity   = 0.30
        rowCard.layer?.shadowOffset    = NSSize(width:0, height:-2)
        rowCard.layer?.shadowRadius    = 8
        rowCard.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(rowCard)



        // v6.1 Badge — solid glass pill with orange accent
        let badge = NSView(); badge.wantsLayer = true
        badge.layer?.backgroundColor = NSColor(red:0.78, green:0.26, blue:0.04, alpha:0.22).cgColor
        badge.layer?.cornerRadius = 8
        badge.layer?.borderWidth = 0.75
        badge.layer?.borderColor = NSColor(red:0.90, green:0.38, blue:0.06, alpha:0.50).cgColor
        badge.translatesAutoresizingMaskIntoConstraints = false
        rowCard.addSubview(badge)

        let badgeTxt = NSTextField(labelWithString:ext)
        badgeTxt.font = .boldSystemFont(ofSize:9)
        badgeTxt.textColor = BP_ORANGE2
        badgeTxt.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(badgeTxt)

        let nameTxt = NSTextField(labelWithString:url.lastPathComponent)
        nameTxt.font = .systemFont(ofSize:12, weight:.medium)
        nameTxt.textColor = BP_TEXT
        nameTxt.translatesAutoresizingMaskIntoConstraints = false
        rowCard.addSubview(nameTxt)

        let pathTxt = NSTextField(labelWithString:url.deletingLastPathComponent().lastPathComponent)
        pathTxt.font = .systemFont(ofSize:10)
        pathTxt.textColor = BP_TEXT3
        pathTxt.translatesAutoresizingMaskIntoConstraints = false
        rowCard.addSubview(pathTxt)

        let rmBtn = HoverButton(title:"X", target:self, action:#selector(removeRow(_:)))
        rmBtn.bezelStyle = .inline; rmBtn.isBordered = false
        rmBtn.font = .boldSystemFont(ofSize:9)
        rmBtn.contentTintColor = NSColor(white:1, alpha:0.0)  // invisible by default
        rmBtn.wantsLayer = true; rmBtn.layer?.cornerRadius = 5
        rmBtn.alphaValue = 0  // hidden until row is hovered
        rmBtn.tag = row; rmBtn.translatesAutoresizingMaskIntoConstraints = false
        rmBtn.widthAnchor.constraint(equalToConstant:20).isActive = true
        rmBtn.heightAnchor.constraint(equalToConstant:20).isActive = true
        rowCard.addSubview(rmBtn)
        // Track the whole rowCard for hover - show/hide X button
        let area = NSTrackingArea(rect:.zero, options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect], owner:rowCard, userInfo:["btn": rmBtn])
        rowCard.addTrackingArea(area)

        NSLayoutConstraint.activate([
            rowCard.topAnchor.constraint(equalTo:cell.topAnchor, constant:2),
            rowCard.leadingAnchor.constraint(equalTo:cell.leadingAnchor, constant:4),
            rowCard.trailingAnchor.constraint(equalTo:cell.trailingAnchor, constant:-4),
            rowCard.bottomAnchor.constraint(equalTo:cell.bottomAnchor, constant:-2),

            badge.leadingAnchor.constraint(equalTo:rowCard.leadingAnchor, constant:8),
            badge.centerYAnchor.constraint(equalTo:rowCard.centerYAnchor),
            badge.widthAnchor.constraint(equalToConstant:32),
            badge.heightAnchor.constraint(equalToConstant:20),
            badgeTxt.centerXAnchor.constraint(equalTo:badge.centerXAnchor),
            badgeTxt.centerYAnchor.constraint(equalTo:badge.centerYAnchor),

            nameTxt.leadingAnchor.constraint(equalTo:badge.trailingAnchor, constant:8),
            nameTxt.topAnchor.constraint(equalTo:rowCard.topAnchor, constant:6),
            nameTxt.trailingAnchor.constraint(equalTo:rmBtn.leadingAnchor, constant:-6),

            pathTxt.leadingAnchor.constraint(equalTo:nameTxt.leadingAnchor),
            pathTxt.topAnchor.constraint(equalTo:nameTxt.bottomAnchor, constant:1),

            rmBtn.centerYAnchor.constraint(equalTo:rowCard.centerYAnchor),
            rmBtn.trailingAnchor.constraint(equalTo:rowCard.trailingAnchor, constant:-8),
        ])
        return cell
    }

    func tableView(_ t:NSTableView, rowViewForRow row:Int) -> NSTableRowView? {
        return BPTableRowView()
    }

    // Called whenever selection changes - tint rowCards orange/grey directly
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let tv = table else { return }
        for row in 0..<fileQueue.count {
            guard let rowView = tv.rowView(atRow: row, makeIfNecessary: false) else { continue }
            // The cell view is the first subview of the row view
            // rowCard is the first subview of the cell (tag 99)
            for cellView in rowView.subviews {
                if let rowCard = cellView.viewWithTag(99) {
                    let selected = tv.selectedRowIndexes.contains(row)
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.12
                        rowCard.layer?.backgroundColor = selected
                            ? BP_ORANGE.withAlphaComponent(0.25).cgColor
                            : NSColor(white:0.22, alpha:1.0).cgColor
                        rowCard.layer?.borderColor = selected
                            ? BP_ORANGE.withAlphaComponent(0.50).cgColor
                            : NSColor.clear.cgColor
                        rowCard.layer?.borderWidth = selected ? 0.8 : 0
                    }
                }
            }
        }
    }

    @objc func removeRow(_ sender:NSButton) {
        let r = sender.tag; guard r < fileQueue.count else { return }
        fileQueue.remove(at:r); table?.reloadData(); updateCount()
    }

    func updateCount() {
        let n = fileQueue.count
        countLbl?.stringValue = n == 0 ? "No files loaded" : "\(n) file\(n==1 ? "" : "s") loaded"
        dropView?.isHidden = n > 0
    }
}


// MARK: - Watched Folder System

struct WatchedFolder: Codable {
    var id:         String
    var name:       String
    var inputPath:  String
    var outputPath: String
    var inputFmt:   String   // "indd" or "psd"
    var outputFmt:  String   // "PDF", "JPEG" etc
    var isActive:   Bool
    var isHotFolder: Bool    // InDesign hot folder mode
    var isPackageMode: Bool = false  // InDesign only: package instead of export

    init(id: String, name: String, inputPath: String, outputPath: String,
         inputFmt: String, outputFmt: String, isActive: Bool, isHotFolder: Bool,
         isPackageMode: Bool = false) {
        self.id = id; self.name = name
        self.inputPath = inputPath; self.outputPath = outputPath
        self.inputFmt = inputFmt; self.outputFmt = outputFmt
        self.isActive = isActive; self.isHotFolder = isHotFolder
        self.isPackageMode = isPackageMode
    }

    // Custom decoder so folders saved before isPackageMode existed still load
    // safely (defaults to false) instead of failing to decode entirely.
    enum CodingKeys: String, CodingKey {
        case id, name, inputPath, outputPath, inputFmt, outputFmt, isActive, isHotFolder, isPackageMode
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id          = try c.decode(String.self, forKey:.id)
        name        = try c.decode(String.self, forKey:.name)
        inputPath   = try c.decode(String.self, forKey:.inputPath)
        outputPath  = try c.decode(String.self, forKey:.outputPath)
        inputFmt    = try c.decode(String.self, forKey:.inputFmt)
        outputFmt   = try c.decode(String.self, forKey:.outputFmt)
        isActive    = try c.decode(Bool.self, forKey:.isActive)
        isHotFolder = try c.decode(Bool.self, forKey:.isHotFolder)
        isPackageMode = try c.decodeIfPresent(Bool.self, forKey:.isPackageMode) ?? false
    }
}

class WatchManager: NSObject {
    static let shared = WatchManager()
    var folders: [WatchedFolder] = []
    var log: [String] = []
    var sources: [String: DispatchSourceFileSystemObject] = [:]
    weak var logLabel: NSTextField?
    weak var panelTable: NSTableView?

    override init() {
        super.init()
        load()
    }

    func load() {
        if let data = UserDefaults.standard.data(forKey: "bp_watched_folders"),
           let decoded = try? JSONDecoder().decode([WatchedFolder].self, from: data) {
            folders = decoded
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(folders) {
            UserDefaults.standard.set(data, forKey: "bp_watched_folders")
        }
    }

    func add(_ folder: WatchedFolder) {
        folders.append(folder)
        save()
        if folder.isActive { startWatching(folder) }
        panelTable?.reloadData()
    }

    func remove(at index: Int) {
        let folder = folders[index]
        stopWatching(folder)
        folders.remove(at: index)
        save()
        panelTable?.reloadData()
    }

    func toggle(at index: Int) {
        folders[index].isActive.toggle()
        save()
        if folders[index].isActive { startWatching(folders[index]) }
        else { stopWatching(folders[index]) }
        panelTable?.reloadData()
    }

    func togglePackageMode(at index: Int) {
        folders[index].isPackageMode.toggle()
        save()
        panelTable?.reloadData()
    }

    func startAll() {
        for folder in folders where folder.isActive { startWatching(folder) }
    }

    func startWatching(_ folder: WatchedFolder) {
        guard sources[folder.id] == nil else { return }
        let fd = open(folder.inputPath, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: .write,
            queue: DispatchQueue.global(qos: .background)
        )
        src.setEventHandler { [weak self] in
            self?.scanAndExport(folder)
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        sources[folder.id] = src
        addLog("Watching: \(folder.name)")
    }

    func stopWatching(_ folder: WatchedFolder) {
        sources[folder.id]?.cancel()
        sources.removeValue(forKey: folder.id)
    }

    func scanAndExport(_ folder: WatchedFolder) {
        let fm = FileManager.default
        let exts = fmtExts[folder.inputFmt] ?? ["indd"]
        guard let items = try? fm.contentsOfDirectory(atPath: folder.inputPath) else { return }
        let processedDir = folder.inputPath + "/_Processed"
        try? fm.createDirectory(atPath: processedDir, withIntermediateDirectories: true)

        for item in items {
            let ext = URL(fileURLWithPath: item).pathExtension.lowercased()
            guard exts.contains(ext) else { continue }
            let srcPath = folder.inputPath + "/" + item
            // Skip already-being-processed files
            guard fm.fileExists(atPath: srcPath) else { continue }

            // Move to processed so we don't re-process
            let dstPath = processedDir + "/" + item
            try? fm.moveItem(atPath: srcPath, toPath: dstPath)

            DispatchQueue.main.async {
                self.addLog("Processing: \(item)")
            }

            // Trigger export via BatchPress export engine
            let fileURL = URL(fileURLWithPath: dstPath)
            DispatchQueue.main.async {
                self.triggerExport(file: fileURL, folder: folder)
            }
        }
    }

    func triggerExport(file: URL, folder: WatchedFolder) {
        let usePackage = folder.isPackageMode && folder.inputFmt == "indd"
        let scriptFile = usePackage ? "BatchPackageINDD" : (fmtScript[folder.inputFmt] ?? "")
        guard !scriptFile.isEmpty,
              let scriptURL = Bundle.main.url(forResource: scriptFile, withExtension: "jsx", subdirectory: "Scripts"),
              let jsxBase = try? String(contentsOf: scriptURL, encoding: .utf8) else {
            addLog("ERROR: Script not found for \(folder.inputFmt)")
            return
        }
        let appLabel = fmtApp[folder.inputFmt] ?? "InDesign"
        let appName  = findAdobeApp(appLabel)
        guard !appName.isEmpty else { addLog("ERROR: \(appLabel) not found"); return }

        var lines = [String]()
        let usesIllustratorApp = (folder.inputFmt == "ai" || folder.inputFmt == "eps")
        let rawInputPath = usesIllustratorApp ? sanitizedInputPath(file.path) : file.path
        let path = jsEscape(extendScriptPathEscape(rawInputPath))
        let out  = jsEscape(extendScriptPathEscape(folder.outputPath))
        lines.append("var BATCHPRESS_FILES=[\"\(path)\"];")
        lines.append("var BATCHPRESS_ORIGINAL_NAMES=[\"\(jsEscape(file.lastPathComponent))\"];")
        lines.append("var BATCHPRESS_OUTPUT=\"\(out)\";")
        let runID = UUID().uuidString
        let resultName = "batchpress_result_\(runID).txt"
        if !usePackage {
            lines.append("var BATCHPRESS_PREVIEW=false;")
            lines.append("var BATCHPRESS_SETTINGS={\"format\":\"\(folder.outputFmt)\",\"preset\":\"\",\"updateLinks\":\"true\"};")
            lines.append("var BATCHPRESS_RESULT_FILE=\"\(resultName)\";")
        }
        lines.append(jsxBase)

        let tmp = URL(fileURLWithPath: "/tmp/bp_watch_\(folder.id)_\(runID).jsx")
        guard (try? lines.joined(separator: "\n").write(to: tmp, atomically: true, encoding: .utf8)) != nil else { return }

        let isIllustrator = appName.contains("Illustrator")
        let isInDesign    = !isIllustrator && !appName.contains("Photoshop")
        let resultURL = URL(fileURLWithPath:"/tmp/\(resultName)")

        DispatchQueue.global(qos:.utility).async {
            var err: NSDictionary?

            if isIllustrator {
                if let appURL = findAdobeAppURL("Illustrator") {
                    let cfg = NSWorkspace.OpenConfiguration()
                    cfg.activates = true
                    NSWorkspace.shared.open([tmp], withApplicationAt: appURL, configuration: cfg)
                } else {
                    let d: NSDictionary = ["NSAppleScriptErrorMessage": "Could not locate \(appName).app"]
                    err = d
                }
            } else if isInDesign {
                if let errMsg = runJSXInInDesign(jsxPath: tmp.path, appName: appName) {
                    err = ["NSAppleScriptErrorMessage": errMsg]
                }
            } else {
                // Photoshop: AppleScript "do javascript file" works fine.
                let asSrc = "with timeout of 600 seconds\ntell application \"\(appName)\"\nactivate\ndo javascript file \"\(tmp.path)\"\nend tell\nend timeout"
                if let as_ = NSAppleScript(source: asSrc) { as_.executeAndReturnError(&err) }
            }

            // Illustrator and InDesign both run JSX non-blocking — poll for result.
            let usesOpen = isIllustrator || isInDesign
            var sawFreshResult = true
            if usesOpen && err == nil {
                var waited: TimeInterval = 0
                sawFreshResult = false
                while waited < 200 {
                    if FileManager.default.fileExists(atPath:resultURL.path) { sawFreshResult = true; break }
                    Thread.sleep(forTimeInterval:0.5); waited += 0.5
                }
            }

            DispatchQueue.main.async {
                if err == nil && sawFreshResult {
                    self.addLog((usePackage ? "Packaged: " : "Exported: ") + file.lastPathComponent)
                } else if err == nil {
                    self.addLog("ERROR: \(file.lastPathComponent) - App did not respond in time")
                } else {
                    self.addLog("ERROR: \(file.lastPathComponent)")
                }
            }
        }
    }

    func addLog(_ msg: String) {
        let ts = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short)
        log.insert("[\(ts)] \(msg)", at: 0)
        if log.count > 50 { log = Array(log.prefix(50)) }
        DispatchQueue.main.async {
            self.logLabel?.stringValue = self.log.prefix(8).joined(separator: "\n")
        }
    }

    func scanHotFolders() -> [String] {
        // InDesign hot folders are typically stored in user's Library
        let base = NSHomeDirectory() + "/Library/Preferences/Adobe InDesign"
        let fm = FileManager.default
        var found: [String] = []
        if let enumerator = fm.enumerator(atPath: base) {
            for case let path as String in enumerator {
                if path.contains("HotFolder") || path.lowercased().contains("hotfolder") {
                    found.append(base + "/" + path)
                }
            }
        }
        return found
    }
}

// MARK: - Row card hover handler (shows/hides X button)
class BPRowCard: NSView {
    private var _tag: Int = 0
    override var tag: Int { get { return _tag } set { _tag = newValue } }

    override func mouseEntered(with event: NSEvent) {
        if let btn = event.trackingArea?.userInfo?["btn"] as? NSButton {
            NSAnimationContext.runAnimationGroup { ctx in ctx.duration = 0.1; btn.alphaValue = 1 }
        }
    }
    override func mouseExited(with event: NSEvent) {
        if let btn = event.trackingArea?.userInfo?["btn"] as? NSButton {
            NSAnimationContext.runAnimationGroup { ctx in ctx.duration = 0.15; btn.alphaValue = 0 }
        }
    }
}

// MARK: - Controller
class BPController: NSResponder {
    weak var window:       NSWindow?
    weak var inputPopup:   NSPopUpButton?
    weak var outputPopup:  NSPopUpButton?
    weak var suffixFld:    NSTextField?
    weak var presetPopup:  NSPopUpButton?
    weak var qualitySlider:NSSlider?
    weak var qualityVal:   NSTextField?
    weak var dpiField:     NSTextField?
    weak var colorSeg:     NSSegmentedControl?
    weak var resampleChk:  NSButton?
    weak var sharpenChk:   NSButton?
    weak var metaChk:      NSButton?
    weak var resizeChk:    NSButton?
    weak var resizePxFld:  NSTextField?
    weak var updateLinksChk: NSButton?
    weak var spreadsChk:   NSButton?
    weak var transparentChk: NSButton?
    weak var outFolderFld: NSTextField?
    weak var progressBar:  NSProgressIndicator?
    weak var statusLbl:    NSTextField?
    weak var etaLbl:       NSTextField?
    weak var fileTable:    NSTableView?
    weak var tableDelegate:BPTableDelegate?
    weak var exportBtn:    NSButton?
    weak var previewBtn:   NSButton?
    // Tour anchors
    weak var fmtCard:      NSView?
    weak var fileCard:     NSView?
    weak var packageBtn:   NSButton?
    weak var watchPanel:   NSView?
    weak var watchBtn:     NSButton?
    weak var watchTable:   NSTableView?
    weak var watchLogLbl:  NSTextField?
    var watchPanelVisible  = false
    var exportToken = 0  // bumped whenever an in-flight export should be treated as stale
    var watchWindow:       NSWindow?
    var exportLogWindow:   NSWindow?
    weak var exportLogSummaryLbl: NSTextField?
    weak var exportLogTextView:   NSTextView?
    var exportLogVisible = false
    weak var settingsCard: NSView?
    weak var idDot:        NSView?
    weak var psDot:        NSView?
    weak var aiDot:        NSView?
    weak var licStatusMenuItem: NSMenuItem?

    @objc func inputChanged(_ sender:NSPopUpButton) {
        cancelInFlightExportUIIfNeeded()
        let fmts = ["indd","psd","ai","eps"]
        inputFmt = fmts[min(sender.indexOfSelectedItem, fmts.count-1)]
        outputFmt = fmtOutputs[inputFmt]?.first ?? "PDF"
        refreshOutputPopup()
        rebuildSettings()
        fileQueue = []; fileTable?.reloadData(); tableDelegate?.updateCount()
        tableDelegate?.allowedExts = fmtExts[inputFmt] ?? ["indd"]
        if inputFmt == "indd" { loadPresets() }
        packageBtn?.isHidden = (inputFmt != "indd")
    }

    @objc func outputChanged(_ sender:NSPopUpButton) {
        outputFmt = sender.titleOfSelectedItem ?? "PDF"
        rebuildSettings()
    }

    func refreshOutputPopup() {
        outputPopup?.removeAllItems()
        for f in fmtOutputs[inputFmt] ?? [] { outputPopup?.addItem(withTitle:f) }
        // Sync outputFmt to whatever is now first in the list
        outputFmt = fmtOutputs[inputFmt]?.first ?? "PDF"
        outputPopup?.selectItem(at:0)
    }

    @objc func browseOutput() {
        let p = NSOpenPanel(); p.canChooseFiles = false; p.canChooseDirectories = true; p.prompt = "Select"
        if p.runModal() == .OK, let u = p.url {
            outFolderFld?.stringValue = u.path
            UserDefaults.standard.set(u.path, forKey:"bp_outFolder")
        }
    }

    @objc func takeTour() {
        // Reset and replay the tour from the Help menu
        BPTour.shared.start()
    }

    @objc func addFiles() {
        let p = NSOpenPanel(); p.allowsMultipleSelection = true; p.canChooseDirectories = false
        if #available(macOS 12,*) {
            p.allowedContentTypes = (fmtExts[inputFmt] ?? []).compactMap { UTType(filenameExtension:$0) }
        } else { p.allowedFileTypes = fmtExts[inputFmt] }
        if p.runModal() == .OK {
            for u in p.urls { if !fileQueue.contains(u) { fileQueue.append(u) } }
            fileTable?.reloadData(); tableDelegate?.updateCount()
        }
    }

    @objc func collateFolder() {
        let p = NSOpenPanel(); p.canChooseFiles = false; p.canChooseDirectories = true; p.prompt = "Scan"
        if p.runModal() == .OK, let root = p.url {
            let exts = fmtExts[inputFmt] ?? []
            if let e = FileManager.default.enumerator(at:root, includingPropertiesForKeys:[.isRegularFileKey], options:[.skipsHiddenFiles]) {
                for case let u as URL in e {
                    if exts.contains(u.pathExtension.lowercased()), !fileQueue.contains(u) { fileQueue.append(u) }
                }
            }
            fileTable?.reloadData(); tableDelegate?.updateCount()
        }
    }

    @objc func removeSelected() {
        guard let t = fileTable else { return }
        for i in t.selectedRowIndexes.sorted().reversed() { fileQueue.remove(at:i) }
        t.reloadData(); tableDelegate?.updateCount()
    }

    @objc func clearAll() {
        cancelInFlightExportUIIfNeeded()
        fileQueue = []; fileTable?.reloadData(); tableDelegate?.updateCount()
        progressBar?.doubleValue = 0; etaLbl?.stringValue = ""
        updateIdleStatus()
    }

    // Stops the visual progress bar/status immediately and bumps exportToken
    // so that if an export is still running in the background (we can't
    // cleanly cancel an in-flight AppleScript/Illustrator call), its eventual
    // completion is silently discarded instead of overwriting whatever the
    // user has moved on to since.
    func cancelInFlightExportUIIfNeeded() {
        guard exportBtn?.isEnabled == false else { return }  // no export in progress
        exportToken += 1
        progressBar?.stopAnimation(nil); progressBar?.doubleValue = 0
        etaLbl?.stringValue = ""
        exportBtn?.isEnabled = true; previewBtn?.isEnabled = true
        window?.level = .normal
        updateIdleStatus()
    }

    @objc func qualityChanged(_ sender:NSSlider) { qualityVal?.stringValue = String(sender.intValue) }
    @objc func resizeToggled(_ sender:NSButton) { resizePxFld?.isEnabled = sender.state == .on }
    @objc func openWebsite() { if let u = URL(string:BP_URL) { NSWorkspace.shared.open(u) } }

    func startWindowTracking() {
        NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: window, queue: .main
        ) { [weak self] _ in
            if self?.watchPanelVisible == true { self?.positionWatchWindow() }
            if self?.exportLogVisible  == true { self?.positionExportLogWindow() }
        }
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: window, queue: .main
        ) { [weak self] _ in
            if self?.watchPanelVisible == true { self?.positionWatchWindow() }
            if self?.exportLogVisible  == true { self?.positionExportLogWindow() }
        }
        // The export log and watch panels use an elevated window level so
        // they stay above BatchPress's own main window - but window levels
        // are system-wide, not scoped to one app, so without this they'd
        // also float above whatever other app the person switches to. Drop
        // to normal level while BatchPress isn't active, restore it when it
        // is, so the panels behave like ordinary windows once you look away.
        let elevated = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue + 1)
        NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.exportLogWindow?.level = .normal
            self?.watchWindow?.level = .normal
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.exportLogWindow?.level = elevated
            self?.watchWindow?.level = elevated
        }
    }

    func updateIdleStatus() {
        let idRunning = isAdobeRunning("InDesign")
        let psRunning = isAdobeRunning("Photoshop")
        let aiRunning = isAdobeRunning("Illustrator")
        // Only update if not mid-export
        guard exportBtn?.isEnabled == true else { return }
        if !idRunning && !psRunning && !aiRunning {
            statusLbl?.stringValue = "Click a status light to open your Adobe app."
        } else if statusLbl?.stringValue == "Click a status light to open your Adobe app." {
            statusLbl?.stringValue = "Ready"
        }
    }

    @objc func packageFiles() {
        guard validate() else { return }
        let outPath = outFolderFld?.stringValue ?? ""
        guard let scriptURL = Bundle.main.url(forResource:"BatchPackageINDD", withExtension:"jsx", subdirectory:"Scripts"),
              let jsxBase = try? String(contentsOf:scriptURL, encoding:.utf8) else {
            alert("Script Missing", "BatchPackageINDD.jsx not found in app bundle."); return
        }
        let appRunning = isAdobeRunning("InDesign")
        if !appRunning {
            window?.level = .floating
            launchAdobeApp("InDesign")
            statusLbl?.stringValue = "InDesign is launching - press Package again when ready."
            exportBtn?.isEnabled = true; previewBtn?.isEnabled = true; packageBtn?.isEnabled = true
            progressBar?.stopAnimation(nil)
            var attempts = 0
            Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { timer in
                if isAdobeRunning("InDesign") {
                    self.loadPresets(); self.statusLbl?.stringValue = "InDesign ready - press Package."
                    self.window?.level = .normal; timer.invalidate()
                } else { attempts += 1; if attempts > 15 { timer.invalidate() } }
            }
            return
        }
        let appName = findAdobeApp("InDesign")
        guard !appName.isEmpty else { statusLbl?.stringValue = "InDesign not found"; return }
        var scriptLines = [String]()
        let pathParts = fileQueue.map { "\"" + $0.path.replacingOccurrences(of:"\"", with:"\\\"") + "\"" }
        scriptLines.append("var BATCHPRESS_FILES=[" + pathParts.joined(separator:",") + "];")
        scriptLines.append("var BATCHPRESS_OUTPUT=\"" + outPath.replacingOccurrences(of:"\"", with:"\\\"") + "\";")
        scriptLines.append(jsxBase)
        let tmpURL = URL(fileURLWithPath:NSTemporaryDirectory()).appendingPathComponent("bp_package.jsx")
        guard (try? scriptLines.joined(separator:"\n").write(to:tmpURL, atomically:true, encoding:.utf8)) != nil else {
            statusLbl?.stringValue = "ERROR: Could not write package script"; return
        }
        exportBtn?.isEnabled = false; previewBtn?.isEnabled = false; packageBtn?.isEnabled = false
        progressBar?.startAnimation(nil); progressBar?.doubleValue = 0
        statusLbl?.stringValue = "Packaging \(fileQueue.count) file(s)..."
        window?.level = .floating
        let tmp = tmpURL.path; let count = fileQueue.count
        DispatchQueue.global(qos:.userInitiated).async {
            var err: NSDictionary?
            if let errMsg = runJSXInInDesign(jsxPath: tmp, appName: appName) {
                err = ["NSAppleScriptErrorMessage": errMsg]
            }
            DispatchQueue.main.async {
                self.exportBtn?.isEnabled = true; self.previewBtn?.isEnabled = true; self.packageBtn?.isEnabled = true
                self.progressBar?.stopAnimation(nil); self.progressBar?.doubleValue = 100
                self.window?.level = .normal
                NSApp.activate(ignoringOtherApps:true); self.window?.makeKeyAndOrderFront(nil)
                if let e = err {
                    self.statusLbl?.stringValue = "Error: \(e["NSAppleScriptErrorMessage"] as? String ?? "unknown")"
                } else {
                    self.statusLbl?.stringValue = "Package complete - \(count) folder(s) created."
                }
            }
        }
    }

    func setWatchWindow(_ w: NSWindow) {
        watchWindow = w
    }

    // The main window has a real (transparent) title bar reserving space at
    // the top of its frame that its contentView doesn't include. Our side
    // panels are borderless (no title bar of their own), so without this
    // correction their custom header would start noticeably higher than the
    // main window's actual visible header.
    func titleBarHeight(of win: NSWindow) -> CGFloat {
        win.frame.height - (win.contentView?.frame.height ?? win.frame.height)
    }

    func positionWatchWindow() {
        guard let win = window, let ww = watchWindow else { return }
        let mf = win.frame
        let tb = titleBarHeight(of: win)
        let wf = NSRect(x: mf.maxX + 6, y: mf.minY, width: 260, height: mf.height - tb)
        ww.setFrame(wf, display: true)
    }

    func positionExportLogWindow() {
        guard let win = window, let lw = exportLogWindow else { return }
        let mf = win.frame
        let tb = titleBarHeight(of: win)
        let wf = NSRect(x: mf.minX - 266, y: mf.minY, width: 260, height: mf.height - tb)
        lw.setFrame(wf, display: true)
    }

    func buildExportLogWindowIfNeeded() {
        guard exportLogWindow == nil else { return }

        let w = NSWindow(
            contentRect: NSRect(x:0, y:0, width:260, height:600),
            styleMask: [.borderless],
            backing: .buffered, defer: false
        )
        w.isOpaque = false
        w.backgroundColor = .clear
        w.isReleasedWhenClosed = false
        // Hard-lock the width at the window level itself (not just via
        // setFrame) so no amount of content pressure from a long message can
        // ever make this window physically wider than intended.
        w.minSize = NSSize(width:260, height:100)
        w.maxSize = NSSize(width:260, height:4000)
        // Slightly above .normal so it stays above the main window even after
        // the user clicks back on the main window.
        w.level = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue + 1)

        // Same vibrancy/gradient chrome as the watch panel
        let vfx = NSVisualEffectView(frame: w.contentView!.bounds)
        vfx.material = .underWindowBackground; vfx.blendingMode = .behindWindow
        vfx.state = .active; vfx.wantsLayer = true
        vfx.layer?.cornerRadius = 16
        vfx.layer?.masksToBounds = true
        vfx.autoresizingMask = [.width,.height]
        w.contentView = vfx

        let tint = NSView(frame: vfx.bounds); tint.wantsLayer = true
        tint.autoresizingMask = [.width,.height]
        let grad = CAGradientLayer()
        grad.colors = [BP_BG_TOP.cgColor, BP_BG_BOT.cgColor]
        grad.startPoint = CGPoint(x:0,y:1); grad.endPoint = CGPoint(x:1,y:0)
        grad.frame = CGRect(x:0,y:0,width:2000,height:2000)
        tint.layer?.addSublayer(grad)
        vfx.addSubview(tint)

        // Same orange header treatment as the watch panel
        let hdrVFX = NSVisualEffectView()
        hdrVFX.material = .headerView; hdrVFX.blendingMode = .behindWindow
        hdrVFX.state = .active; hdrVFX.wantsLayer = true
        hdrVFX.translatesAutoresizingMaskIntoConstraints = false; vfx.addSubview(hdrVFX)
        let hdrTint = NSView(); hdrTint.wantsLayer = true
        let hdrGrad = CAGradientLayer()
        hdrGrad.colors = [
            NSColor(red:0.52,green:0.17,blue:0.02,alpha:0.85).cgColor,
            NSColor(red:0.65,green:0.24,blue:0.04,alpha:0.75).cgColor
        ]
        hdrGrad.startPoint = CGPoint(x:0.5,y:1); hdrGrad.endPoint = CGPoint(x:0.5,y:0)
        hdrGrad.frame = CGRect(x:0,y:0,width:2000,height:2000)
        hdrTint.layer?.addSublayer(hdrGrad)
        hdrTint.translatesAutoresizingMaskIntoConstraints = false; hdrVFX.addSubview(hdrTint)

        let titleLbl = mkLabel("Export Log", 12, true, BP_TEXT)
        titleLbl.lineBreakMode = .byTruncatingTail
        titleLbl.translatesAutoresizingMaskIntoConstraints = false; vfx.addSubview(titleLbl)

        let closeBtn = hoverPill("Close")
        closeBtn.target = self; closeBtn.action = #selector(closeExportLog)
        closeBtn.heightAnchor.constraint(equalToConstant:24).isActive = true
        vfx.addSubview(closeBtn)

        let summaryLbl = mkLabel("", 12, true, BP_TEXT)
        summaryLbl.lineBreakMode = .byWordWrapping
        summaryLbl.usesSingleLineMode = false
        summaryLbl.maximumNumberOfLines = 0
        summaryLbl.preferredMaxLayoutWidth = 232  // 260 window width - 14pt leading - 14pt trailing
        summaryLbl.translatesAutoresizingMaskIntoConstraints = false; vfx.addSubview(summaryLbl)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true; scroll.drawsBackground = false
        scroll.borderType = .noBorder; scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.scrollerStyle = .overlay; scroll.autohidesScrollers = true
        scroll.hasHorizontalScroller = false
        scroll.appearance = NSAppearance(named:.darkAqua)
        vfx.addSubview(scroll)

        let textView = NSTextView()
        textView.isEditable = false; textView.isSelectable = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width:4, height:4)
        // Wrap long lines within the scroll view's width instead of
        // extending horizontally - a plain NSTextView defaults to NOT
        // wrapping, which was letting long FAIL: lines push outward.
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        scroll.documentView = textView

        NSLayoutConstraint.activate([
            hdrVFX.topAnchor.constraint(equalTo:vfx.topAnchor),
            hdrVFX.leadingAnchor.constraint(equalTo:vfx.leadingAnchor),
            hdrVFX.trailingAnchor.constraint(equalTo:vfx.trailingAnchor),
            hdrVFX.heightAnchor.constraint(equalToConstant:50),
            hdrTint.topAnchor.constraint(equalTo:hdrVFX.topAnchor),
            hdrTint.bottomAnchor.constraint(equalTo:hdrVFX.bottomAnchor),
            hdrTint.leadingAnchor.constraint(equalTo:hdrVFX.leadingAnchor),
            hdrTint.trailingAnchor.constraint(equalTo:hdrVFX.trailingAnchor),
            titleLbl.centerYAnchor.constraint(equalTo:hdrVFX.centerYAnchor),
            titleLbl.leadingAnchor.constraint(equalTo:vfx.leadingAnchor, constant:14),
            titleLbl.trailingAnchor.constraint(lessThanOrEqualTo:closeBtn.leadingAnchor, constant:-10),
            closeBtn.centerYAnchor.constraint(equalTo:hdrVFX.centerYAnchor),
            closeBtn.trailingAnchor.constraint(equalTo:vfx.trailingAnchor, constant:-10),
            closeBtn.widthAnchor.constraint(equalToConstant:56),
            summaryLbl.topAnchor.constraint(equalTo:hdrVFX.bottomAnchor, constant:12),
            summaryLbl.leadingAnchor.constraint(equalTo:vfx.leadingAnchor, constant:14),
            summaryLbl.trailingAnchor.constraint(equalTo:vfx.trailingAnchor, constant:-14),
            scroll.topAnchor.constraint(equalTo:summaryLbl.bottomAnchor, constant:8),
            scroll.leadingAnchor.constraint(equalTo:vfx.leadingAnchor, constant:6),
            scroll.trailingAnchor.constraint(equalTo:vfx.trailingAnchor, constant:-6),
            scroll.bottomAnchor.constraint(equalTo:vfx.bottomAnchor, constant:-14),
        ])

        exportLogWindow      = w
        exportLogSummaryLbl  = summaryLbl
        exportLogTextView    = textView
        // Deliberately not a child window: this relationship can cause
        // AppKit to auto-adjust the window's geometry when it's first
        // established (which happens here, before this window has ever
        // been given its real frame via positionExportLogWindow). The
        // elevated window level set earlier already keeps this above the
        // main window without needing the parent/child relationship.
        w.orderOut(nil)  // hidden until showExportLog is called
    }

    // summary is the first line of batchpress_result.txt (e.g. "3 of 4 exported, 1 failed").
    // lines are the remaining "OK: ..." / "FAIL: ..." entries, one per file.
    func showExportLog(summary: String, lines: [String]) {
        buildExportLogWindowIfNeeded()
        guard let lw = exportLogWindow, window != nil else { return }

        let summaryLower = summary.lowercased()
        let isError = summaryLower.contains("fail") || summaryLower.contains("error")
        exportLogSummaryLbl?.stringValue = summary
        exportLogSummaryLbl?.textColor = isError
            ? NSColor(red:1, green:0.4, blue:0.35, alpha:1)      // red
            : NSColor(red:0.45, green:0.85, blue:0.55, alpha:1)  // green

        let colorOK   = NSColor(red:0.6, green:0.85, blue:0.65, alpha:1)   // green
        let colorWarn = NSColor(red:1, green:0.68, blue:0.3, alpha:1)      // orange
        let colorFail = NSColor(red:1, green:0.5, blue:0.4, alpha:1)       // red

        let attr = NSMutableAttributedString()
        let font = NSFont.systemFont(ofSize:11)
        for line in lines {
            let upper = line.uppercased()
            let color: NSColor
            if upper.hasPrefix("FAIL") || upper.hasPrefix("ERROR") {
                color = colorFail
            } else if upper.hasPrefix("WARN") {
                color = colorWarn
            } else {
                color = colorOK
            }
            attr.append(NSAttributedString(string: line + "\n", attributes:[.font:font, .foregroundColor:color]))
        }
        exportLogTextView?.textStorage?.setAttributedString(attr)

        exportLogVisible = true
        positionExportLogWindow()
        lw.makeKeyAndOrderFront(nil)
    }

    @objc func closeExportLog() {
        exportLogVisible = false
        exportLogWindow?.orderOut(nil)
    }

    @objc func toggleWatchPanel() {
        watchPanelVisible.toggle()
        guard let ww = watchWindow else { return }

        if watchPanelVisible {
            positionWatchWindow()
            ww.makeKeyAndOrderFront(nil)
            window?.makeKeyAndOrderFront(nil)  // keep main window key
            watchTable?.reloadData()
        } else {
            ww.orderOut(nil)
        }

        watchBtn?.layer?.backgroundColor = watchPanelVisible
            ? BP_ORANGE.withAlphaComponent(0.85).cgColor
            : NSColor(white:1, alpha:0.13).cgColor
        watchBtn?.contentTintColor = watchPanelVisible ? .white : BP_TEXT2
    }

    @objc func addWatchedFolder() {
        // Pick input folder
        let inputPanel = NSOpenPanel()
        inputPanel.canChooseFiles = false; inputPanel.canChooseDirectories = true
        inputPanel.prompt = "Select Watch Folder (input)"
        guard inputPanel.runModal() == .OK, let inputURL = inputPanel.url else { return }

        let outputPanel = NSOpenPanel()
        outputPanel.canChooseFiles = false; outputPanel.canChooseDirectories = true
        outputPanel.prompt = "Select Output Folder"
        guard outputPanel.runModal() == .OK, let outputURL = outputPanel.url else { return }

        let alert = NSAlert()
        alert.messageText = "Export Format"
        alert.informativeText = "What format should BatchPress export files in this folder?"
        for fmt in ["PDF", "JPEG", "PNG", "TIFF"] { alert.addButton(withTitle: fmt) }
        let response = alert.runModal()
        let formats = ["PDF", "JPEG", "PNG", "TIFF"]
        let chosenFmt = formats[min(Int(response.rawValue) - 1000, formats.count - 1)]

        // Detect input type from folder name / user choice
        let inFmt = inputURL.path.lowercased().contains("psd") ? "psd" : "indd"

        let folder = WatchedFolder(
            id: UUID().uuidString,
            name: inputURL.lastPathComponent,
            inputPath: inputURL.path,
            outputPath: outputURL.path,
            inputFmt: inFmt,
            outputFmt: chosenFmt,
            isActive: true,
            isHotFolder: false
        )
        WatchManager.shared.add(folder)
        watchTable?.reloadData()
    }

    @objc func scanHotFolders() {
        let found = WatchManager.shared.scanHotFolders()
        if found.isEmpty {
            let a = NSAlert()
            a.messageText = "No Hot Folders Found"
            a.informativeText = "No InDesign hot folders were detected on this Mac."
            a.addButton(withTitle: "OK")
            a.runModal()
        } else {
            let a = NSAlert()
            a.messageText = "\(found.count) Hot Folder(s) Found"
            a.informativeText = found.joined(separator: "\n")
            a.addButton(withTitle: "OK")
            a.runModal()
        }
    }

    @objc func openOutputFolder() {
        let path = outFolderFld?.stringValue ?? ""
        guard !path.isEmpty else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    // licence window opened via BPMenuHandler.shared.showLicenceWindow()
    @objc func previewFirst() { guard validate() else { return }; runExport(files:[fileQueue[0]], preview:true) }
    @objc func exportAll()    { guard validate() else { return }; runExport(files:fileQueue,       preview:false) }

    func validate() -> Bool {
        // Block export if trial has expired and no valid licence
        if case .trialExpired = LicenseManager.shared.state {
            BPMenuHandler.shared.showLicenceWindow()
            return false
        }
        if fileQueue.isEmpty { alert("No files loaded","Add files first."); return false }
        if outFolderFld?.stringValue.isEmpty ?? true { alert("No output folder","Choose a folder first."); return false }
        return true
    }
    func alert(_ m:String,_ i:String) { let a = NSAlert(); a.messageText=m; a.informativeText=i; a.runModal() }

    func updateStatusDots() {
        updateDot(idDot, label:"InDesign")
        updateDot(psDot, label:"Photoshop")
        updateDot(aiDot, label:"Illustrator")
    }

    func updateDot(_ dot: NSView?, label: String) {
        let installed = !findAdobeApp(label).isEmpty
        let running   = isAdobeRunning(label)
        let color: NSColor
        if running        { color = NSColor.systemGreen }
        else if installed { color = BP_ORANGE2 }
        else              { color = NSColor(white:1, alpha:0.18) }

        guard let layer = dot?.layer else { return }
        let anim = CABasicAnimation(keyPath: "backgroundColor")
        anim.fromValue = layer.presentation()?.backgroundColor ?? layer.backgroundColor
        anim.toValue   = color.cgColor
        anim.duration  = 0.6
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(anim, forKey: "colorFade")
        layer.backgroundColor = color.cgColor
    }

    @objc func toggleInDesign()   { toggleApp("InDesign") }
    @objc func togglePhotoshop()  { toggleApp("Photoshop") }
    @objc func toggleIllustrator(){ toggleApp("Illustrator") }

    func toggleApp(_ label: String) {
        if isAdobeRunning(label) {
            // Confirm quit
            let alert = NSAlert()
            alert.messageText = "Quit \(label)?"
            alert.informativeText = "\(label) will be asked to quit. Any unsaved documents will prompt you to save first."
            alert.addButton(withTitle: "Quit \(label)")
            alert.addButton(withTitle: "Cancel")
            alert.buttons[0].hasDestructiveAction = true
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            // Send quit via AppleScript so the app handles unsaved docs natively
            let src = "tell application \"\(findAdobeApp(label))\" to quit"
            // Try each version
            var didQuit = false
            for ver in adobeVersions {
                let appName = "Adobe \(label) \(ver)"
                let quitSrc = "tell application \"\(appName)\" to quit"
                var err: NSDictionary?
                if let script = NSAppleScript(source: quitSrc) {
                    script.executeAndReturnError(&err)
                    if err == nil { didQuit = true; break }
                }
            }
            if !didQuit {
                // Fallback: terminate via NSWorkspace
                for app in NSWorkspace.shared.runningApplications {
                    let bid = (app.bundleIdentifier ?? "").lowercased()
                    let nm  = (app.localizedName   ?? "").lowercased()
                    if bid.contains(label.lowercased()) || nm.contains(label.lowercased()) {
                        app.terminate()
                        break
                    }
                }
            }
            return
        } else if !findAdobeApp(label).isEmpty {
            // Stay on top while Adobe app opens
            window?.level = .floating
            launchAdobeApp(label)
            var attempts = 0
            Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { timer in
                if isAdobeRunning(label) {
                    self.updateStatusDots()
                    self.updateIdleStatus()
                    // Reload presets if InDesign just opened
                    if label == "InDesign" {
                        // Give InDesign a couple more seconds to fully initialise before querying presets
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                            self.loadPresets()
                        }
                    }
                    timer.invalidate()
                } else {
                    attempts += 1
                    if attempts > 20 {
                        self.window?.level = .normal
                        timer.invalidate()
                    }
                }
            }
        } else {
            // Not installed
            let a = NSAlert()
            a.messageText = "Adobe \(label) Not Found"
            a.informativeText = "\(label) doesn't appear to be installed on this Mac."
            a.addButton(withTitle: "OK")
            a.runModal()
        }
    }

    func loadPresets() {
        DispatchQueue.main.async {
            guard isAdobeRunning("InDesign") else {
                self.presetPopup?.removeAllItems()
                for p in ["High Quality Print","Press Quality","Smallest File Size","PDF/X-1a:2001"] { self.presetPopup?.addItem(withTitle:p) }
                if let s = UserDefaults.standard.string(forKey:"bp_preset") { self.presetPopup?.selectItem(withTitle:s) }
                return
            }
            for ver in adobeVersions {
                let appName = "Adobe InDesign \(ver)"
                let src = "tell application \"\(appName)\"\nset l to {}\nrepeat with p in pdf export presets\nset end of l to name of p\nend repeat\nreturn l\nend tell"
                var err:NSDictionary?
                if let as_ = NSAppleScript(source:src) {
                    let res = as_.executeAndReturnError(&err)
                    if err == nil {
                        var presets:[String] = []
                        if let str = res.stringValue, !str.isEmpty {
                            presets = str.components(separatedBy:", ").filter { !$0.isEmpty }
                        } else {
                            let ct = res.numberOfItems
                            if ct > 0 { for i in 1...ct { if let item = res.atIndex(i), let nm = item.stringValue { presets.append(nm) } } }
                        }
                        if !presets.isEmpty {
                            self.presetPopup?.removeAllItems()
                            for p in presets { self.presetPopup?.addItem(withTitle:p) }
                            if let s = UserDefaults.standard.string(forKey:"bp_preset") { self.presetPopup?.selectItem(withTitle:s) }
                            return
                        }
                    }
                }
                break
            }
        }
    }

    // MARK: - Settings rebuild
    func rebuildSettings() {
        guard let card = settingsCard else { return }
        for v in card.subviews { v.removeFromSuperview() }
        switch inputFmt {
        case "indd": buildINDDSettings(card)
        case "ai", "eps": buildAISettings(card)
        default:     buildPSSettings(card)
        }
    }

    func buildINDDSettings(_ card:NSView) {
        if outputFmt == "PDF" {
            // Preset + update links
            let pLbl = mkLabel("PDF PRESET",10,true,BP_TEXT2); card.addSubview(pLbl)
            let pp = NSPopUpButton(); stylePopup(pp, size:12, bold:false)
            card.addSubview(pp); presetPopup = pp
            pp.addItem(withTitle:"Loading...")

            let ulChk = NSButton(checkboxWithTitle:"Update links", target:nil, action:nil)
            ulChk.state = .on; ulChk.font = .systemFont(ofSize:12); ulChk.contentTintColor = BP_TEXT
            ulChk.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(ulChk); updateLinksChk = ulChk

            NSLayoutConstraint.activate([
                pLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:12),
                pLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
                pp.topAnchor.constraint(equalTo:pLbl.bottomAnchor, constant:5),
                pp.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
                // Fixed width so it never shrinks when switching modes
                pp.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-155),
                ulChk.centerYAnchor.constraint(equalTo:pp.centerYAnchor),
                ulChk.leadingAnchor.constraint(equalTo:pp.trailingAnchor, constant:12),
                ulChk.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-14),
                card.bottomAnchor.constraint(equalTo:pp.bottomAnchor, constant:12),
            ])
            loadPresets()

        } else {
            // JPEG/PNG from INDD - clean single row layout
            let qLbl = mkLabel("QUALITY",10,true,BP_TEXT2); card.addSubview(qLbl)
            let sl   = NSSlider(value:80, minValue:1, maxValue:100, target:self, action:#selector(qualityChanged(_:)))
            sl.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(sl); qualitySlider = sl
            let qv   = mkLabel("80",12,true,BP_ORANGE2); card.addSubview(qv); qualityVal = qv

            let rLbl = mkLabel("DPI",10,true,BP_TEXT2); card.addSubview(rLbl)
            let rf   = glassField("150", width:60); card.addSubview(rf); dpiField = rf

            let cs = NSSegmentedControl(labels:["RGB","CMYK"], trackingMode:.selectOne, target:nil, action:nil)
            cs.selectedSegment = 0; cs.font = .systemFont(ofSize:11)
            cs.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(cs); colorSeg = cs

            let spChk = NSButton(checkboxWithTitle:"Export as spreads", target:nil, action:nil)
            spChk.state = .off; spChk.font = .systemFont(ofSize:12); spChk.contentTintColor = BP_TEXT
            spChk.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(spChk); spreadsChk = spChk

            let ulChk = NSButton(checkboxWithTitle:"Update links", target:nil, action:nil)
            ulChk.state = .on; ulChk.font = .systemFont(ofSize:12); ulChk.contentTintColor = BP_TEXT
            ulChk.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(ulChk); updateLinksChk = ulChk

            NSLayoutConstraint.activate([
                // Row 1: QUALITY label
                qLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:12),
                qLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
                // Row 1: slider
                sl.topAnchor.constraint(equalTo:qLbl.bottomAnchor, constant:5),
                sl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
                sl.trailingAnchor.constraint(equalTo:qv.leadingAnchor, constant:-6),
                // Row 1: quality value
                qv.centerYAnchor.constraint(equalTo:sl.centerYAnchor),
                qv.widthAnchor.constraint(equalToConstant:26),
                qv.trailingAnchor.constraint(equalTo:rLbl.leadingAnchor, constant:-16),
                // Row 1: DPI label + field
                rLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:12),
                rLbl.trailingAnchor.constraint(equalTo:cs.leadingAnchor, constant:-14),
                rf.topAnchor.constraint(equalTo:rLbl.bottomAnchor, constant:5),
                rf.leadingAnchor.constraint(equalTo:rLbl.leadingAnchor),
                rf.widthAnchor.constraint(equalToConstant:60),
                rf.trailingAnchor.constraint(equalTo:cs.leadingAnchor, constant:-10),
                // Row 1: colour segment far right
                cs.topAnchor.constraint(equalTo:card.topAnchor, constant:12),
                cs.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-14),
                // Row 2: checkboxes
                spChk.topAnchor.constraint(equalTo:sl.bottomAnchor, constant:10),
                spChk.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
                ulChk.centerYAnchor.constraint(equalTo:spChk.centerYAnchor),
                ulChk.leadingAnchor.constraint(equalTo:spChk.trailingAnchor, constant:16),
                ulChk.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-12),
            ])
        }
    }

    func buildPSSettings(_ card:NSView) {
        let maxQ: Double = outputFmt == "PNG" ? 9 : 12
        let defQ: Double = outputFmt == "PNG" ? 6 : 10

        // Row 1: QUALITY label + slider + value
        let qLbl = mkLabel("QUALITY",10,true,BP_TEXT2); card.addSubview(qLbl)
        let sl = NSSlider(value:defQ, minValue:0, maxValue:maxQ, target:self, action:#selector(qualityChanged(_:)))
        sl.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(sl); qualitySlider = sl
        let qv = mkLabel(String(Int(defQ)),12,true,BP_TEXT); card.addSubview(qv); qualityVal = qv

        // Row 1: DPI label + field (right column)
        let rLbl = mkLabel("DPI",10,true,BP_TEXT2); card.addSubview(rLbl)
        let rf = glassField("300", width:60); card.addSubview(rf); dpiField = rf

        // Row 1: Colour mode (far right)
        let cs = NSSegmentedControl(labels:["RGB","CMYK","Grey"], trackingMode:.selectOne, target:nil, action:nil)
        cs.selectedSegment = 0; cs.font = .systemFont(ofSize:11)
        cs.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(cs); colorSeg = cs

        // Row 2: toggles
        let rsChk = NSButton(checkboxWithTitle:"Resample", target:nil, action:nil)
        rsChk.state = .on; rsChk.font = .systemFont(ofSize:12); rsChk.contentTintColor = BP_TEXT
        rsChk.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(rsChk); resampleChk = rsChk

        let mkChk = NSButton(checkboxWithTitle:"Keep metadata", target:nil, action:nil)
        mkChk.state = .on; mkChk.font = .systemFont(ofSize:12); mkChk.contentTintColor = BP_TEXT
        mkChk.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(mkChk); metaChk = mkChk

        let shChk = NSButton(checkboxWithTitle:"Smart sharpen", target:nil, action:nil)
        shChk.state = .off; shChk.font = .systemFont(ofSize:12); shChk.contentTintColor = BP_TEXT
        shChk.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(shChk); sharpenChk = shChk

        let rzChk = NSButton(checkboxWithTitle:"Resize longest edge:", target:self, action:#selector(resizeToggled(_:)))
        rzChk.state = .off; rzChk.font = .systemFont(ofSize:12); rzChk.contentTintColor = BP_TEXT
        rzChk.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(rzChk); resizeChk = rzChk

        let pxFld = glassField("2000", width:65); pxFld.isEnabled = false
        card.addSubview(pxFld); resizePxFld = pxFld

        let pxLbl = mkLabel("px",10,false,BP_TEXT2); card.addSubview(pxLbl)

        NSLayoutConstraint.activate([
            // QUALITY label top-left
            qLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:12),
            qLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),

            // DPI label top-centre-right
            rLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:12),
            rLbl.trailingAnchor.constraint(equalTo:cs.leadingAnchor, constant:-14),

            // Colour segment top-right
            cs.topAnchor.constraint(equalTo:card.topAnchor, constant:12),
            cs.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-14),

            // Slider row - stretches from left to DPI field start
            sl.topAnchor.constraint(equalTo:qLbl.bottomAnchor, constant:5),
            sl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
            sl.trailingAnchor.constraint(equalTo:qv.leadingAnchor, constant:-6),

            // Quality value right of slider
            qv.centerYAnchor.constraint(equalTo:sl.centerYAnchor),
            qv.widthAnchor.constraint(equalToConstant:26),
            qv.trailingAnchor.constraint(equalTo:rf.leadingAnchor, constant:-10),

            // DPI field - same row as slider, aligned under DPI label
            rf.centerYAnchor.constraint(equalTo:sl.centerYAnchor),
            rf.leadingAnchor.constraint(equalTo:rLbl.leadingAnchor),
            rf.widthAnchor.constraint(equalToConstant:60),
            rf.trailingAnchor.constraint(equalTo:cs.leadingAnchor, constant:-10),

            // Toggles row 1
            rsChk.topAnchor.constraint(equalTo:sl.bottomAnchor, constant:14),
            rsChk.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
            mkChk.centerYAnchor.constraint(equalTo:rsChk.centerYAnchor),
            mkChk.leadingAnchor.constraint(equalTo:rsChk.trailingAnchor, constant:18),

            // Toggles row 2
            shChk.topAnchor.constraint(equalTo:rsChk.bottomAnchor, constant:10),
            shChk.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),

            // Resize row
            rzChk.topAnchor.constraint(equalTo:shChk.bottomAnchor, constant:10),
            rzChk.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
            pxFld.centerYAnchor.constraint(equalTo:rzChk.centerYAnchor),
            pxFld.leadingAnchor.constraint(equalTo:rzChk.trailingAnchor, constant:8),
            pxLbl.centerYAnchor.constraint(equalTo:pxFld.centerYAnchor),
            pxLbl.leadingAnchor.constraint(equalTo:pxFld.trailingAnchor, constant:4),
            rzChk.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-14),
        ])
    }

    func buildAISettings(_ card:NSView) {
        // Illustrator / EPS export settings.
        // - JPEG: show quality slider (JPEG compression applies)
        // - PNG:  hide quality slider entirely (PNG24 is lossless; no slider needed)
        //         show transparent-background checkbox instead
        // - PDF:  neither slider nor checkbox needed (handled by PDF preset row)
        let showQuality = (outputFmt == "JPEG")
        let showTransparency = (outputFmt == "PNG")

        let rLbl = mkLabel("DPI",10,true,BP_TEXT2); card.addSubview(rLbl)
        let rf = glassField("150", width:60); card.addSubview(rf); dpiField = rf

        rLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:12).isActive = true
        rf.topAnchor.constraint(equalTo:rLbl.bottomAnchor, constant:5).isActive = true
        rf.translatesAutoresizingMaskIntoConstraints = false

        if showQuality {
            let maxQ: Double = 12; let defQ: Double = 10
            let qLbl = mkLabel("QUALITY",10,true,BP_TEXT2); card.addSubview(qLbl)
            let sl = NSSlider(value:defQ, minValue:0, maxValue:maxQ, target:self, action:#selector(qualityChanged(_:)))
            sl.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(sl); qualitySlider = sl
            let qv = mkLabel(String(Int(defQ)),12,true,BP_TEXT); card.addSubview(qv); qualityVal = qv

            NSLayoutConstraint.activate([
                qLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:12),
                qLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),

                rLbl.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-14),

                sl.topAnchor.constraint(equalTo:qLbl.bottomAnchor, constant:5),
                sl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
                sl.trailingAnchor.constraint(equalTo:qv.leadingAnchor, constant:-6),

                qv.centerYAnchor.constraint(equalTo:sl.centerYAnchor),
                qv.widthAnchor.constraint(equalToConstant:26),
                qv.trailingAnchor.constraint(equalTo:rf.leadingAnchor, constant:-10),

                rf.centerYAnchor.constraint(equalTo:sl.centerYAnchor),
                rf.leadingAnchor.constraint(equalTo:rLbl.leadingAnchor),
                rf.widthAnchor.constraint(equalToConstant:60),
                rf.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-14),

                sl.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-14),
            ])
        } else {
            // PNG or PDF: DPI on its own row, full width
            NSLayoutConstraint.activate([
                rLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
                rf.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
                rf.widthAnchor.constraint(equalToConstant:60),
            ])

            if showTransparency {
                let trChk = NSButton(checkboxWithTitle:"Transparent background", target:nil, action:nil)
                trChk.state = .on; trChk.font = .systemFont(ofSize:12); trChk.contentTintColor = BP_TEXT
                trChk.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(trChk); transparentChk = trChk
                NSLayoutConstraint.activate([
                    trChk.topAnchor.constraint(equalTo:rf.bottomAnchor, constant:14),
                    trChk.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:14),
                    trChk.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-14),
                ])
            } else {
                rf.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-14).isActive = true
            }
        }
    }

    func buildSettings() -> String {
        var d = [String:String]()
        d["format"] = outputFmt
        d["suffix"] = jsEscape(suffixFld?.stringValue ?? "")
        switch inputFmt {
        case "indd":
            d["preset"]      = jsEscape(presetPopup?.titleOfSelectedItem ?? "")
            d["updateLinks"] = updateLinksChk?.state == .on ? "true" : "false"
            d["jpegQuality"] = String(qualitySlider?.intValue ?? 80)
            d["resolution"]  = dpiField?.stringValue ?? "150"
            d["colorSpace"]  = colorSeg?.selectedSegment == 1 ? "CMYK" : "RGB"
            d["spreads"]     = spreadsChk?.state == .on ? "true" : "false"
            d["exportPages"] = "all"
        case "ai", "eps":
            d["quality"]     = String(qualitySlider?.intValue ?? 10)
            d["dpi"]         = dpiField?.stringValue ?? "150"
            d["transparent"] = transparentChk?.state == .on ? "true" : "false"
        default:
            d["quality"]   = String(qualitySlider?.intValue ?? 10)
            d["dpi"]       = dpiField?.stringValue ?? "300"
            d["resample"]  = resampleChk?.state == .on  ? "true" : "false"
            d["sharpen"]   = sharpenChk?.state  == .on  ? "true" : "false"
            d["metadata"]  = metaChk?.state     == .on  ? "true" : "false"
            d["resize"]    = resizeChk?.state   == .on  ? "true" : "false"
            d["resizePx"]  = resizePxFld?.stringValue ?? "2000"
            d["colorMode"] = colorSeg?.selectedSegment == 1 ? "CMYK" : colorSeg?.selectedSegment == 2 ? "Grayscale" : "RGB"
        }
        return "{" + d.map { "\"\($0.key)\":\"\($0.value)\"" }.joined(separator:",") + "}"
    }

    func runExport(files:[URL], preview:Bool) {
        let appLabel   = fmtApp[inputFmt]    ?? "InDesign"
        let scriptName = fmtScript[inputFmt] ?? "BatchExportPDF"
        let appRunning = isAdobeRunning(appLabel)
        let outPath    = outFolderFld?.stringValue ?? ""

        guard let scriptURL = Bundle.main.url(forResource:scriptName, withExtension:"jsx", subdirectory:"Scripts"),
              let jsxBase   = try? String(contentsOf:scriptURL, encoding:.utf8) else {
            statusLbl?.stringValue = "ERROR: Script not found"; return
        }

        // If app not running - launch it first
        if !appRunning {
            // Try to launch - if nothing found at all, warn user
            let installed = findAdobeApp(appLabel)
            if installed.isEmpty {
                // Try launch anyway via mdfind - if that also fails, show error
                launchAdobeApp(appLabel)
                // Give it a moment then check
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    if !isAdobeRunning(appLabel) {
                        let alert = NSAlert()
                        alert.messageText = "\(appLabel) Not Found"
                        alert.informativeText = "BatchPress could not find Adobe \(appLabel) on this Mac. Please install it and try again."
                        alert.addButton(withTitle: "OK")
                        alert.runModal()
                        self.statusLbl?.stringValue = "\(appLabel) not installed"
                        self.exportBtn?.isEnabled = true
                        self.previewBtn?.isEnabled = true
                    }
                }
            } else {
                launchAdobeApp(appLabel)
            }

            // For InDesign: pause, let user pick preset once open, then export manually
            if inputFmt == "indd" {
                statusLbl?.stringValue = "InDesign is launching - choose your preset and press Export again."
                exportBtn?.isEnabled  = true
                previewBtn?.isEnabled = true
                progressBar?.stopAnimation(nil)
                var attempts = 0
                Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { timer in
                    if isAdobeRunning("InDesign") {
                        self.loadPresets()
                        self.statusLbl?.stringValue = "InDesign ready - select your preset and press Export."
                        timer.invalidate()
                    } else {
                        attempts += 1
                        if attempts > 15 { timer.invalidate() }
                    }
                }
                return  // Don't export yet - user presses Export again
            }

            // Photoshop: just show launching status and continue
            statusLbl?.stringValue = "Launching \(appLabel)..."
        }

        // Get app name now (it should be running or about to)
        let appName = findAdobeApp(appLabel)
        guard !appName.isEmpty else {
            statusLbl?.stringValue = "\(appLabel) not found"; return
        }

        var lines = [String]()
        let usesIllustrator = (inputFmt == "ai" || inputFmt == "eps")
        let pathParts = files.map { url -> String in
            let path = usesIllustrator ? sanitizedInputPath(url.path) : url.path
            return "\"" + jsEscape(extendScriptPathEscape(path)) + "\""
        }
        lines.append("var BATCHPRESS_FILES=[\(pathParts.joined(separator:","))];")
        let originalNameParts = files.map { "\"" + jsEscape($0.lastPathComponent) + "\"" }
        lines.append("var BATCHPRESS_ORIGINAL_NAMES=[\(originalNameParts.joined(separator:","))];")
        let outEsc = jsEscape(extendScriptPathEscape(outPath))
        lines.append("var BATCHPRESS_OUTPUT=\"\(outEsc)\";")
        lines.append("var BATCHPRESS_PREVIEW=\(preview ? "true" : "false");")
        lines.append("var BATCHPRESS_SETTINGS=\(buildSettings());")
        let runID = UUID().uuidString
        let resultName = "batchpress_result_\(runID).txt"
        lines.append("var BATCHPRESS_RESULT_FILE=\"\(resultName)\";")
        lines.append(jsxBase)

        let tmpURL = URL(fileURLWithPath:"/tmp/bp_run_\(runID).jsx")
        guard (try? lines.joined(separator:"\n").write(to:tmpURL, atomically:true, encoding:.utf8)) != nil else {
            statusLbl?.stringValue = "ERROR: Could not write launcher"; return
        }

        UserDefaults.standard.set(outPath, forKey:"bp_outFolder")
        if let p = presetPopup?.titleOfSelectedItem { UserDefaults.standard.set(p, forKey:"bp_preset") }

        exportBtn?.isEnabled  = false; previewBtn?.isEnabled = false
        progressBar?.startAnimation(nil); progressBar?.doubleValue = 0
        statusLbl?.stringValue = preview ? "Previewing..." : "Exporting \(files.count) file(s)..."
        etaLbl?.stringValue = ""
        // Float above Adobe app while exporting
        window?.level = .floating

        let t0 = Date(); let tmp = tmpURL.path; let notRunning = !appRunning
        let resultURL = URL(fileURLWithPath:"/tmp/\(resultName)")
        // Per-file launcher builder (InDesign runs one file per script call so a
        // crash only loses the file in flight). Captured here on the main thread
        // because buildSettings() reads UI controls.
        let settingsJSON = buildSettings()
        let makeJSX: ([Int], String) -> String = { idxs, rName in
            var l = [String]()
            l.append("var BATCHPRESS_FILES=[\(idxs.map { pathParts[$0] }.joined(separator:","))];")
            l.append("var BATCHPRESS_ORIGINAL_NAMES=[\(idxs.map { originalNameParts[$0] }.joined(separator:","))];")
            l.append("var BATCHPRESS_OUTPUT=\"\(outEsc)\";")
            l.append("var BATCHPRESS_PREVIEW=\(preview ? "true" : "false");")
            l.append("var BATCHPRESS_SETTINGS=\(settingsJSON);")
            l.append("var BATCHPRESS_RESULT_FILE=\"\(rName)\";")
            l.append(jsxBase)
            return l.joined(separator:"\n")
        }
        // Snapshot before starting - lets us detect exactly which new files
        // appear afterward, rather than predicting what Illustrator will
        // actually name them (which has proven unreliable to guess).
        let outputSnapshotBefore = Set((try? FileManager.default.contentsOfDirectory(atPath: outPath)) ?? [])
        exportToken += 1
        let myToken = exportToken

        DispatchQueue.global(qos:.userInitiated).async {
            if notRunning { Thread.sleep(forTimeInterval:6) }
            let isIllustrator = appName.contains("Illustrator")
            let isInDesign    = !isIllustrator && !appName.contains("Photoshop")
            var err:NSDictionary?

            if isIllustrator {
                // Illustrator: open JSX via NSWorkspace — avoids "do javascript" silent no-op bug.
                if let appURL = findAdobeAppURL("Illustrator") {
                    let cfg = NSWorkspace.OpenConfiguration()
                    cfg.activates = true
                    NSWorkspace.shared.open([URL(fileURLWithPath:tmp)],
                                           withApplicationAt: appURL,
                                           configuration: cfg)
                } else {
                    let d: NSDictionary = ["NSAppleScriptErrorMessage": "Could not locate \(appName).app"]
                    err = d
                }
            } else if isInDesign {
                // InDesign: one file per script call, with crash recovery.
                // InDesign 2027 (22.x) can quit unexpectedly during/after export.
                // Running file-by-file means a crash only costs the file in
                // flight: BatchPress relaunches InDesign and carries on.
                try? FileManager.default.removeItem(atPath: tmp)   // combined launcher not used here
                let fm = FileManager.default
                let total = preview ? 1 : files.count
                var combined = [String]()
                var okN = 0, failN = 0
                var abort = false

                let readText: (String) -> String? = { path in
                    (try? String(contentsOfFile: path, encoding: .utf8))
                        ?? (try? String(contentsOfFile: path, encoding: .utf16))
                        ?? (try? String(contentsOfFile: path, encoding: .isoLatin1))
                }
                let outputTouched: (Date) -> Bool = { since in
                    guard let items = try? fm.contentsOfDirectory(atPath: outPath) else { return false }
                    for n in items where !n.hasPrefix(".") {
                        if let a = try? fm.attributesOfItem(atPath: outPath + "/" + n),
                           let m = a[.modificationDate] as? Date,
                           m >= since.addingTimeInterval(-1) { return true }
                    }
                    return false
                }
                let relaunchInDesign: () -> Bool = {
                    var w = 0.0
                    while isAdobeRunning("InDesign") && w < 15 { Thread.sleep(forTimeInterval: 1); w += 1 }
                    launchAdobeApp("InDesign")
                    w = 0
                    while !isAdobeRunning("InDesign") && w < 90 { Thread.sleep(forTimeInterval: 1); w += 1 }
                    guard isAdobeRunning("InDesign") else { return false }
                    Thread.sleep(forTimeInterval: 15)   // let it finish loading
                    return true
                }
                let tally: (String) -> Void = { line in
                    combined.append(line)
                    let u = line.uppercased()
                    if u.hasPrefix("OK:") { okN += 1 } else if u.hasPrefix("FAIL:") { failN += 1 }
                }

                var idx = 0
                while idx < total && !abort {
                    let name = files[idx].lastPathComponent
                    let position = idx + 1
                    if total > 1 {
                        DispatchQueue.main.async {
                            if myToken == self.exportToken {
                                self.statusLbl?.stringValue = "Exporting \(position) of \(total): \(name)"
                            }
                        }
                    }
                    var attempt = 0
                    var finished = false
                    while !finished && !abort {
                        attempt += 1
                        let rName = "batchpress_result_\(runID)_\(idx)_\(attempt).txt"
                        let rPath = "/tmp/" + rName
                        let jPath = "/tmp/bp_run_\(runID)_\(idx)_\(attempt).jsx"
                        guard (try? makeJSX([idx], rName).write(toFile: jPath, atomically: true, encoding: .utf8)) != nil else {
                            tally("FAIL: \(name) - could not write launcher"); finished = true; break
                        }
                        let startedAt = Date()
                        let errMsg = runJSXInInDesign(jsxPath: jPath, appName: appName)
                        try? fm.removeItem(atPath: jPath)

                        if errMsg == nil {
                            var w: TimeInterval = 0
                            while !fm.fileExists(atPath: rPath) && w < 30 { Thread.sleep(forTimeInterval: 0.5); w += 0.5 }
                            if let txt = readText(rPath) {
                                let ls = txt.components(separatedBy: .newlines).dropFirst().filter { !$0.isEmpty }
                                if ls.isEmpty { tally("FAIL: \(name) - InDesign returned no result") }
                                for l in ls { tally(l) }
                            } else {
                                tally("FAIL: \(name) - no result from InDesign")
                            }
                            try? fm.removeItem(atPath: rPath)
                            finished = true
                        } else {
                            try? fm.removeItem(atPath: rPath)
                            let m = errMsg ?? ""
                            let crashed = !isAdobeRunning("InDesign") || m.contains("-609") || m.lowercased().contains("connection is invalid")
                            if !crashed {
                                tally("FAIL: \(name) - \(m)"); finished = true
                            } else {
                                let wrote = outputTouched(startedAt)
                                if wrote {
                                    tally("FAIL: \(name) - InDesign quit unexpectedly while exporting. An output file was written, but please check it before using it.")
                                    finished = true
                                } else if attempt >= 2 {
                                    tally("FAIL: \(name) - InDesign quit unexpectedly twice on this file")
                                    finished = true
                                }
                                // Bring InDesign back if there is more to do (retry or next file)
                                if !finished || idx < total - 1 {
                                    DispatchQueue.main.async {
                                        if myToken == self.exportToken {
                                            self.statusLbl?.stringValue = "InDesign quit unexpectedly - relaunching and continuing..."
                                        }
                                    }
                                    if !relaunchInDesign() {
                                        if !finished { tally("FAIL: \(name) - InDesign could not be relaunched"); finished = true }
                                        if idx < total - 1 {
                                            for r in (idx + 1)..<total { tally("FAIL: \(files[r].lastPathComponent) - not exported (InDesign could not be relaunched)") }
                                        }
                                        abort = true
                                    }
                                }
                            }
                        }
                    }
                    idx += 1
                }

                // Hand the combined result to the shared parser below
                let head = "\(okN) of \(okN + failN) exported" + (failN > 0 ? ", \(failN) failed" : " successfully")
                try? ([head] + combined).joined(separator: "\n").write(to: resultURL, atomically: true, encoding: .utf8)
            } else {
                // Photoshop: "do javascript file" via AppleScript works reliably.
                let asSrc = "with timeout of 600 seconds\ntell application \"\(appName)\"\nactivate\ndo javascript file \"\(tmp)\"\nend tell\nend timeout"
                if let as_ = NSAppleScript(source:asSrc) { as_.executeAndReturnError(&err) }
            }

            // Illustrator and InDesign both run JSX asynchronously — poll for
            // the result file the script writes when it finishes.
            let usesOpen = isIllustrator || isInDesign
            var openWaited: TimeInterval = 0
            if usesOpen && err == nil {
                while !FileManager.default.fileExists(atPath:resultURL.path) && openWaited < 200 {
                    Thread.sleep(forTimeInterval:0.5); openWaited += 0.5
                }
            }

            DispatchQueue.main.async {
                // If the user switched format or cleared files while this was
                // still running, treat this completion as stale and skip
                // touching the UI entirely.
                guard myToken == self.exportToken else { return }

                let elapsed = Int(-t0.timeIntervalSinceNow)
                self.exportBtn?.isEnabled = true; self.previewBtn?.isEnabled = true
                self.progressBar?.stopAnimation(nil)
                NSApp.activate(ignoringOtherApps:true)
                self.window?.makeKeyAndOrderFront(nil)
                self.window?.level = .normal  // release float after export
                if let e = err {
                    let msg = "Error: \(e["NSAppleScriptErrorMessage"] as? String ?? "unknown")"
                    self.statusLbl?.stringValue = msg
                    self.showExportLog(summary: msg, lines: [])
                } else {
                    self.progressBar?.doubleValue = 100
                    self.etaLbl?.stringValue = "\(elapsed/60)m \(elapsed%60)s"
                    let shortMsg = preview ? "Preview complete" : "Export complete"
                    let txt = (try? String(contentsOf:resultURL, encoding:.utf8))
                        ?? (try? String(contentsOf:resultURL, encoding:.utf16))
                        ?? (try? String(contentsOf:resultURL, encoding:.isoLatin1))
                        ?? (try? String(contentsOf:resultURL, encoding:.macOSRoman))
                    if let txt = txt {
                        var resultLines = txt.components(separatedBy: .newlines)
                        while resultLines.last?.isEmpty == true { resultLines.removeLast() }
                        let rawFileLines = resultLines.count > 1 ? Array(resultLines.dropFirst()) : []

                        var renameDiagnostics: [String] = []
                        // Declared here so overwrite-detection below can also reference toNames
                        let fromNames = rawFileLines.filter { $0.hasPrefix("RENAME_FROM:") }.map { String($0.dropFirst("RENAME_FROM:".count)) }
                        let toNames   = rawFileLines.filter { $0.hasPrefix("RENAME_TO:") }.map { String($0.dropFirst("RENAME_TO:".count)) }
                        if isIllustrator {
                            // Illustrator has a confirmed bug where exportFile()
                            // replaces spaces with hyphens in JPEG/PNG/GIF
                            // filenames - the script exported to safe temp
                            // names and logged the real names it wants as
                            // separate RENAME_FROM/RENAME_TO lines (correlated
                            // by order); now that the script has genuinely
                            // finished, perform the actual renames here.
                            if fromNames.count == toNames.count {
                                for (tempN, realN) in zip(fromNames, toNames) {
                                    let tempPath = outPath + "/" + tempN
                                    let realPath = outPath + "/" + realN
                                    if FileManager.default.fileExists(atPath: tempPath) {
                                        try? FileManager.default.removeItem(atPath: realPath)
                                        do {
                                            try FileManager.default.moveItem(atPath: tempPath, toPath: realPath)
                                        } catch {
                                            renameDiagnostics.append("DIAG: rename failed (\(tempN) -> \(realN)): \(error.localizedDescription)")
                                        }
                                    } else {
                                        renameDiagnostics.append("DIAG: temp file not found for rename: \(tempPath)")
                                    }
                                }
                            } else if !fromNames.isEmpty || !toNames.isEmpty {
                                renameDiagnostics.append("DIAG: rename line count mismatch - \(fromNames.count) FROM, \(toNames.count) TO")
                            }
                        }

                        let fileLines: [String]
                        let okCount: Int
                        let failCount: Int
                        if isIllustrator {
                            // The script no longer tries to self-report success
                            // for JPEG/PNG (Illustrator defers writing files to
                            // disk until the whole script finishes, so it can
                            // never reliably verify itself mid-script). Rather
                            // than predict what Illustrator actually names the
                            // output file (proven unreliable - punctuation in
                            // the original name, artboard numbering, etc. can
                            // all affect it), just detect whatever new files
                            // genuinely appeared in the output folder.
                            let dirContentsAfter = Set((try? FileManager.default.contentsOfDirectory(atPath: outPath)) ?? [])
                            // Brand-new files that didn't exist before the export
                            let brandNewFiles = dirContentsAfter.subtracting(outputSnapshotBefore)
                                .filter { !$0.hasPrefix(".") }
                            // Files that already existed but were overwritten
                            // (rename target was already in the snapshot — same
                            // name exported again). We detect these by checking
                            // which RENAME_TO names exist in the output now AND
                            // were already in the snapshot (so subtracting wouldn't
                            // catch them as new).
                            let overwrittenFiles = toNames.filter { outputSnapshotBefore.contains($0) && dirContentsAfter.contains($0) }
                            let exportedFiles = (Array(brandNewFiles) + overwrittenFiles)
                                .filter { !$0.hasPrefix(".") }
                                .sorted()

                            var lines: [String] = []
                            var fail = 0
                            // Keep any genuine thrown-error failures the
                            // script itself reported - that's real diagnostic
                            // info Swift can't know independently.
                            for rawLine in rawFileLines where rawLine.uppercased().hasPrefix("FAIL:") {
                                lines.append(rawLine)
                                fail += 1
                            }
                            if exportedFiles.isEmpty {
                                if fail == 0 {
                                    lines.append("FAIL: no files exported to \(outPath)")
                                    fail += 1
                                }
                            } else {
                                for name in exportedFiles { lines.append("OK: \(name) exported") }
                            }
                            lines.append(contentsOf: renameDiagnostics)
                            fileLines = lines
                            okCount = exportedFiles.count
                            failCount = fail
                        } else {
                            fileLines = rawFileLines
                            okCount = rawFileLines.filter { $0.uppercased().hasPrefix("OK:") }.count
                            failCount = rawFileLines.filter { $0.uppercased().hasPrefix("FAIL:") }.count
                        }

                        let total = okCount + failCount
                        let summary = total > 0
                            ? "\(okCount) of \(total) exported" + (failCount > 0 ? ", \(failCount) failed" : " successfully")
                            : (resultLines.first ?? shortMsg)
                        self.statusLbl?.stringValue = shortMsg
                        self.showExportLog(summary: summary, lines: fileLines)
                    } else {
                        let fileExists = FileManager.default.fileExists(atPath:resultURL.path)
                        let msg = usesOpen
                            ? (fileExists
                                ? "Error: result file appeared but couldn't be read (encoding issue) after \(Int(openWaited))s"
                                : "Error: App did not respond after \(Int(openWaited))s - check it's not showing a dialog")
                            : shortMsg
                        self.statusLbl?.stringValue = msg
                        self.showExportLog(summary: msg, lines: [])
                    }
                }
            }
        }
    }
}

// MARK: - Update Checker
class BPUpdateChecker: NSObject {
    static let shared = BPUpdateChecker()
    let currentVersion: Int = {
        let parts = BP_VERSION.split(separator: ".")
        guard parts.count == 2, let major = Int(parts[0]), let minor = Int(parts[1]) else { return 0 }
        return major * 100 + (parts[1].count == 1 ? minor * 10 : minor)  // 5.8 -> 580
    }()
    let appcastURL = "https://raw.githubusercontent.com/stephencreate/BatchPress/main/appcast.xml"

    func checkForUpdates(silent: Bool = true) {
        guard let url = URL(string: appcastURL) else { return }
        URLSession.shared.dataTask(with: url) { data, _, error in
            guard let data = data, error == nil,
                  let xml = String(data: data, encoding: .utf8) else {
                if !silent {
                    DispatchQueue.main.async { self.showNoUpdateAlert() }
                }
                return
            }
            // Parse sparkle:version from appcast
            let versions = self.parseVersions(xml)
            guard let latest = versions.max() else {
                if !silent { DispatchQueue.main.async { self.showNoUpdateAlert() } }
                return
            }
            let latestShort = self.parseShortVersion(xml, forVersion: latest) ?? "\(latest)"
            let downloadURL  = self.parseDownloadURL(xml, forVersion: latest) ?? ""
            let releaseNotes = self.parseReleaseNotes(xml, forVersion: latest)

            DispatchQueue.main.async {
                if latest > self.currentVersion {
                    self.showUpdateAlert(version: latestShort, downloadURL: downloadURL, notes: releaseNotes)
                } else if !silent {
                    self.showNoUpdateAlert()
                }
            }
        }.resume()
    }

    // Simple XML parsing - no external dependencies
    func parseVersions(_ xml: String) -> [Int] {
        var versions: [Int] = []
        var search = xml
        while let r = search.range(of: "<sparkle:version>") {
            search = String(search[r.upperBound...])
            if let end = search.range(of: "</sparkle:version>") {
                let v = String(search[..<end.lowerBound]).trimmingCharacters(in: .whitespaces)
                if let i = Int(v) { versions.append(i) }
                search = String(search[end.upperBound...])
            }
        }
        return versions
    }

    func parseShortVersion(_ xml: String, forVersion ver: Int) -> String? {
        let pattern = "<sparkle:version>" + String(ver) + "</sparkle:version>"
        guard let r = xml.range(of: pattern) else { return nil }
        let startIdx = xml.index(r.lowerBound, offsetBy: -500, limitedBy: xml.startIndex) ?? xml.startIndex
        let endIdx   = xml.index(r.upperBound, offsetBy:  500, limitedBy: xml.endIndex)   ?? xml.endIndex
        let around = String(xml[startIdx..<endIdx])
        guard let s = around.range(of: "<sparkle:shortVersionString>"),
              let e = around.range(of: "</sparkle:shortVersionString>") else { return nil }
        return String(around[s.upperBound..<e.lowerBound])
    }

    func parseDownloadURL(_ xml: String, forVersion ver: Int) -> String? {
        let q = String(UnicodeScalar(34))
        let versionTag = "sparkle:version=" + q + String(ver)
        guard let r = xml.range(of: versionTag) else { return nil }
        let before = String(xml[...r.lowerBound])
        let urlOpen = "url=" + q
        guard let encR = before.range(of: urlOpen, options: .backwards) else { return nil }
        let afterURL = String(before[encR.upperBound...])
        guard let endR = afterURL.range(of: q) else { return nil }
        return String(afterURL[..<endR.lowerBound])
    }

    func parseReleaseNotes(_ xml: String, forVersion ver: Int) -> String {
        let pattern = "<sparkle:version>" + String(ver) + "</sparkle:version>"
        guard let r = xml.range(of: pattern) else { return "" }
        // Grab the 2000 chars before this version tag to find the description
        let startIdx = xml.index(r.lowerBound, offsetBy: -2000, limitedBy: xml.startIndex) ?? xml.startIndex
        let around = String(xml[startIdx..<r.lowerBound])
        let cdataOpen  = "<description><![CDATA["
        let cdataClose = "]]></description>"
        guard let s = around.range(of: cdataOpen,  options: [.backwards]),
              let e = around.range(of: cdataClose, options: [.backwards]) else { return "" }
        let raw = String(around[s.upperBound..<e.lowerBound])
        return raw
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func showUpdateAlert(version: String, downloadURL: String, notes: String) {
        let alert = NSAlert()
        alert.messageText = "BatchPress \(version) is Available"
        alert.informativeText = notes.isEmpty
            ? "A new version of BatchPress is available. Would you like to download it?"
            : notes
        alert.addButton(withTitle: "Download Update")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            if let u = URL(string: downloadURL.isEmpty ? "https://batchpress.carrd.co" : downloadURL) {
                NSWorkspace.shared.open(u)
            }
        }
    }

    func showNoUpdateAlert() {
        let alert = NSAlert()
        alert.messageText = "BatchPress is Up to Date"
        alert.informativeText = "You are running the latest version of BatchPress (v\(BP_VERSION))."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}

// MARK: - Watch Table Delegate
class WatchTableDelegate: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    weak var watchTable: NSTableView?

    func numberOfRows(in t: NSTableView) -> Int { WatchManager.shared.folders.count }

    func tableView(_ t: NSTableView, viewFor c: NSTableColumn?, row: Int) -> NSView? {
        guard row < WatchManager.shared.folders.count else { return nil }
        let folder = WatchManager.shared.folders[row]

        let cell = NSView()
        let card = glassCard(radius:8, tint:0.07, border: folder.isActive ? 0.0 : 0.10)
        if folder.isActive {
            card.layer?.borderColor = NSColor.systemGreen.withAlphaComponent(0.35).cgColor
            card.layer?.borderWidth = 0.5
        }
        card.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(card)

        // Status dot
        let dot = NSView(); dot.wantsLayer = true; dot.layer = CALayer()
        dot.layer?.cornerRadius = 4
        dot.layer?.backgroundColor = (folder.isActive ? NSColor.systemGreen : BP_ORANGE2).cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(dot)

        let nameLbl = mkLabel(folder.name, 11, true, BP_TEXT); card.addSubview(nameLbl)
        let inLbl   = mkLabel(URL(fileURLWithPath:folder.inputPath).lastPathComponent, 9, false, BP_TEXT2)
        card.addSubview(inLbl)
        let outLbl  = mkLabel("-> " + URL(fileURLWithPath:folder.outputPath).lastPathComponent + " - " + folder.outputFmt, 9, false, BP_TEXT3)
        card.addSubview(outLbl)

        // Toggle button
        let toggleBtn = NSButton(title: folder.isActive ? "Pause" : "Resume", target: self, action: #selector(toggleWatch(_:)))
        toggleBtn.bezelStyle = .inline; toggleBtn.isBordered = false
        toggleBtn.wantsLayer = true
        toggleBtn.layer?.backgroundColor = NSColor(white:1, alpha:0.10).cgColor
        toggleBtn.layer?.cornerRadius = 5
        toggleBtn.font = .systemFont(ofSize:9)
        toggleBtn.contentTintColor = BP_TEXT2
        toggleBtn.tag = row
        toggleBtn.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(toggleBtn)

        // Remove button
        let removeBtn = NSButton(title: "Remove", target: self, action: #selector(removeWatch(_:)))
        removeBtn.bezelStyle = .inline; removeBtn.isBordered = false
        removeBtn.wantsLayer = true
        removeBtn.layer?.backgroundColor = NSColor(white:1, alpha:0.07).cgColor
        removeBtn.layer?.cornerRadius = 5
        removeBtn.font = .systemFont(ofSize:9)
        removeBtn.contentTintColor = BP_TEXT3
        removeBtn.tag = row
        removeBtn.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(removeBtn)

        // Package toggle (InDesign folders only) - packages instead of exporting
        var packageBtn: NSButton? = nil
        if folder.inputFmt == "indd" {
            let pBtn = NSButton(title: "Package", target: self, action: #selector(togglePackage(_:)))
            pBtn.bezelStyle = .inline; pBtn.isBordered = false
            pBtn.wantsLayer = true
            pBtn.layer?.backgroundColor = folder.isPackageMode
                ? BP_ORANGE.withAlphaComponent(0.85).cgColor
                : NSColor(white:1, alpha:0.07).cgColor
            pBtn.layer?.cornerRadius = 5
            pBtn.font = .systemFont(ofSize:9)
            pBtn.contentTintColor = folder.isPackageMode ? .white : BP_TEXT3
            pBtn.tag = row
            pBtn.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(pBtn)
            packageBtn = pBtn
        }

        var constraints = [
            card.topAnchor.constraint(equalTo:cell.topAnchor, constant:2),
            card.leadingAnchor.constraint(equalTo:cell.leadingAnchor, constant:2),
            card.trailingAnchor.constraint(equalTo:cell.trailingAnchor, constant:-2),
            card.bottomAnchor.constraint(equalTo:cell.bottomAnchor, constant:-2),
            dot.topAnchor.constraint(equalTo:card.topAnchor, constant:8),
            dot.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-8),
            dot.widthAnchor.constraint(equalToConstant:8),
            dot.heightAnchor.constraint(equalToConstant:8),
            nameLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:8),
            nameLbl.topAnchor.constraint(equalTo:card.topAnchor, constant:10),
            nameLbl.trailingAnchor.constraint(equalTo:dot.leadingAnchor, constant:-6),
            inLbl.topAnchor.constraint(equalTo:nameLbl.bottomAnchor, constant:3),
            inLbl.topAnchor.constraint(equalTo:nameLbl.bottomAnchor, constant:4),
            inLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:10),
            inLbl.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-10),
            outLbl.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:10),
            outLbl.trailingAnchor.constraint(equalTo:card.trailingAnchor, constant:-10),
            toggleBtn.topAnchor.constraint(equalTo:outLbl.bottomAnchor, constant:6),
            toggleBtn.leadingAnchor.constraint(equalTo:card.leadingAnchor, constant:8),
            toggleBtn.heightAnchor.constraint(equalToConstant:18),
            toggleBtn.bottomAnchor.constraint(equalTo:card.bottomAnchor, constant:-6),
            removeBtn.centerYAnchor.constraint(equalTo:toggleBtn.centerYAnchor),
            removeBtn.leadingAnchor.constraint(equalTo:toggleBtn.trailingAnchor, constant:6),
            removeBtn.heightAnchor.constraint(equalToConstant:18),
        ]
        if let pBtn = packageBtn {
            constraints.append(pBtn.centerYAnchor.constraint(equalTo:toggleBtn.centerYAnchor))
            constraints.append(pBtn.leadingAnchor.constraint(equalTo:removeBtn.trailingAnchor, constant:6))
            constraints.append(pBtn.heightAnchor.constraint(equalToConstant:18))
        }
        NSLayoutConstraint.activate(constraints)
        return cell
    }

    func tableView(_ t: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let rv = NSTableRowView(); rv.isEmphasized = false; return rv
    }

    @objc func toggleWatch(_ sender: NSButton) {
        WatchManager.shared.toggle(at: sender.tag)
        watchTable?.reloadData()
    }

    @objc func removeWatch(_ sender: NSButton) {
        WatchManager.shared.remove(at: sender.tag)
        watchTable?.reloadData()
    }

    @objc func togglePackage(_ sender: NSButton) {
        WatchManager.shared.togglePackageMode(at: sender.tag)
        watchTable?.reloadData()
    }
}

// MARK: - Menu Handler (dedicated target - always reachable)
class BPMenuHandler: NSObject {
    static let shared = BPMenuHandler()
    weak var licStatusItem: NSMenuItem?

    @objc func showLicenceWindow() {
        let wc = ActivationWindowController(onActivated: {
            BPMenuHandler.shared.updateStatus()
        })
        ActivationWindowController.shared = wc
        wc.window?.center()
        wc.showWindow(nil)
        wc.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func buyLicence() {
        if let u = URL(string: BP_PRICE_URL) { NSWorkspace.shared.open(u) }
    }

    @objc func openWebsite() {
        if let u = URL(string: BP_URL) { NSWorkspace.shared.open(u) }
    }

    @objc func showCustomAbout() {
        let alert = NSAlert()
        alert.messageText = "BatchPress"
        alert.informativeText = "Version \(BP_VERSION)\n\nBatch export Adobe InDesign, Photoshop, and Illustrator files.\n\nCopyright 2026 Stephen Underwood\nAll rights reserved.\n\nbatchpress.carrd.co"
        if let iconURL = Bundle.main.url(forResource:"AppIcon", withExtension:"icns"),
           let icon = NSImage(contentsOf: iconURL) {
            alert.icon = icon
        } else if let icon = NSImage(contentsOfFile: Bundle.main.bundlePath + "/Contents/Resources/AppIcon.png") {
            alert.icon = icon
        }
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc func checkForUpdates() {
        BPUpdateChecker.shared.checkForUpdates(silent: false)
    }

    func updateStatus() {
        switch LicenseManager.shared.state {
        case .trial(let d):
            licStatusItem?.title = "Trial - \(d) day\(d==1 ? "" : "s") remaining"
        case .trialExpired:
            licStatusItem?.title = "Trial Expired"
        case .activated(_, let label):
            licStatusItem?.title = "Active - \(label)"
        }
    }
}

// MARK: - Tour System
// Popover-based guided tour — same approach as StudioKit apps.
// Steps point at specific UI views with a highlight arrow, body text, and Prev/Next/Done.
struct BPTourStepDef {
    var title:  String
    var body:   String
    var anchor: () -> NSView?        // closure so we can capture weak refs built later
    var edge:   NSRectEdge
}

class BPTour: NSObject, NSPopoverDelegate {
    static let shared = BPTour()
    var steps: [BPTourStepDef] = []
    var current = 0
    var popover: NSPopover?

    func start() {
        guard !steps.isEmpty else { return }
        current = 0
        show(step: 0)
    }

    func show(step: Int) {
        guard step >= 0 && step < steps.count else { dismiss(); return }
        current = step
        let def = steps[step]
        guard let anchor = def.anchor() else { advance(); return }

        popover?.close()

        let pop = NSPopover()
        pop.behavior  = .applicationDefined
        pop.delegate  = self
        pop.appearance = NSAppearance(named: .darkAqua)

        let vc = NSViewController()
        let view = NSView(frame: NSRect(x:0,y:0, width:300, height:130))
        vc.view = view

        // Glass background
        let bg = NSView(frame: view.bounds); bg.wantsLayer = true
        bg.layer?.backgroundColor = NSColor(red:0.08, green:0.06, blue:0.14, alpha:0.96).cgColor
        bg.layer?.cornerRadius = 12; bg.autoresizingMask = [.width,.height]
        view.addSubview(bg)

        // Step counter
        let counter = NSTextField(labelWithString: "Step \(step+1) of \(steps.count)")
        counter.font = .systemFont(ofSize:9, weight:.medium)
        counter.textColor = NSColor(red:0.90, green:0.38, blue:0.06, alpha:0.90)
        counter.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(counter)

        let titleLbl = NSTextField(labelWithString: def.title)
        titleLbl.font = .boldSystemFont(ofSize:13)
        titleLbl.textColor = .white
        titleLbl.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(titleLbl)

        let bodyLbl = NSTextField(wrappingLabelWithString: def.body)
        bodyLbl.font = .systemFont(ofSize:11)
        bodyLbl.textColor = NSColor(white:1, alpha:0.72)
        bodyLbl.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(bodyLbl)

        let prevBtn = NSButton(title:"← Back", target:self, action:#selector(prevStep))
        prevBtn.bezelStyle = .inline; prevBtn.isBordered = false
        prevBtn.wantsLayer = true; prevBtn.layer?.cornerRadius = 8
        prevBtn.layer?.backgroundColor = NSColor(white:1, alpha:0.10).cgColor
        prevBtn.font = .systemFont(ofSize:11); prevBtn.contentTintColor = NSColor(white:1, alpha:0.75)
        prevBtn.isHidden = (step == 0)
        prevBtn.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(prevBtn)

        let isLast = step == steps.count - 1
        let nextBtn = NSButton(title: isLast ? "Done ✓" : "Next →",
                               target:self, action: isLast ? #selector(dismiss) : #selector(nextStep))
        nextBtn.bezelStyle = .inline; nextBtn.isBordered = false
        nextBtn.wantsLayer = true; nextBtn.layer?.cornerRadius = 8
        nextBtn.layer?.backgroundColor = NSColor(red:0.78, green:0.26, blue:0.04, alpha:0.90).cgColor
        nextBtn.font = .boldSystemFont(ofSize:11); nextBtn.contentTintColor = .white
        nextBtn.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(nextBtn)

        let skipBtn = NSButton(title:"Skip Tour", target:self, action:#selector(dismiss))
        skipBtn.bezelStyle = .inline; skipBtn.isBordered = false
        skipBtn.font = .systemFont(ofSize:9); skipBtn.contentTintColor = NSColor(white:1, alpha:0.35)
        skipBtn.isHidden = isLast
        skipBtn.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(skipBtn)

        NSLayoutConstraint.activate([
            counter.topAnchor.constraint(equalTo:view.topAnchor, constant:14),
            counter.leadingAnchor.constraint(equalTo:view.leadingAnchor, constant:14),
            titleLbl.topAnchor.constraint(equalTo:counter.bottomAnchor, constant:4),
            titleLbl.leadingAnchor.constraint(equalTo:view.leadingAnchor, constant:14),
            titleLbl.trailingAnchor.constraint(equalTo:view.trailingAnchor, constant:-14),
            bodyLbl.topAnchor.constraint(equalTo:titleLbl.bottomAnchor, constant:5),
            bodyLbl.leadingAnchor.constraint(equalTo:view.leadingAnchor, constant:14),
            bodyLbl.trailingAnchor.constraint(equalTo:view.trailingAnchor, constant:-14),
            nextBtn.bottomAnchor.constraint(equalTo:view.bottomAnchor, constant:-12),
            nextBtn.trailingAnchor.constraint(equalTo:view.trailingAnchor, constant:-14),
            nextBtn.widthAnchor.constraint(equalToConstant:80), nextBtn.heightAnchor.constraint(equalToConstant:26),
            prevBtn.centerYAnchor.constraint(equalTo:nextBtn.centerYAnchor),
            prevBtn.trailingAnchor.constraint(equalTo:nextBtn.leadingAnchor, constant:-8),
            prevBtn.widthAnchor.constraint(equalToConstant:70), prevBtn.heightAnchor.constraint(equalToConstant:26),
            skipBtn.centerYAnchor.constraint(equalTo:nextBtn.centerYAnchor),
            skipBtn.leadingAnchor.constraint(equalTo:view.leadingAnchor, constant:14),
            view.bottomAnchor.constraint(equalTo:nextBtn.bottomAnchor, constant:12),
        ])

        pop.contentViewController = vc
        popover = pop
        pop.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: def.edge)
    }

    @objc func nextStep() { show(step: current + 1) }
    @objc func prevStep() { show(step: current - 1) }
    @objc func dismiss()  { popover?.close(); popover = nil }

    func advance() { show(step: current + 1) }

    func popoverDidClose(_ n:Notification) {
        if popover?.isShown == false { popover = nil }
    }
}

// MARK: - AppDelegate
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ s:NSApplication) -> Bool { true }
}

// MARK: - Build UI
let ctrl = BPController()
let app  = NSApplication.shared
let del  = AppDelegate(); app.delegate = del

let mm  = NSMenu()
let mh  = BPMenuHandler.shared  // dedicated menu target - always alive

// App menu
let appItem = NSMenuItem(); mm.addItem(appItem)
let appMenu = NSMenu(title:"BatchPress"); appItem.submenu = appMenu
let aboutItem2 = NSMenuItem(title:"About BatchPress", action:#selector(BPMenuHandler.showCustomAbout), keyEquivalent:"")
aboutItem2.target = mh
appMenu.addItem(aboutItem2)
appMenu.addItem(.separator())
appMenu.addItem(NSMenuItem(title:"Quit BatchPress", action:#selector(NSApplication.terminate(_:)), keyEquivalent:"q"))

// Edit menu (required so Cmd+C / Cmd+V / Cmd+A work in text fields such as the licence key box)
let editItem = NSMenuItem(title:"Edit", action:nil, keyEquivalent:""); mm.addItem(editItem)
let editMenu = NSMenu(title:"Edit"); editItem.submenu = editMenu
editMenu.addItem(NSMenuItem(title:"Undo", action:Selector(("undo:")), keyEquivalent:"z"))
let redoItem = NSMenuItem(title:"Redo", action:Selector(("redo:")), keyEquivalent:"z")
redoItem.keyEquivalentModifierMask = [.command, .shift]; editMenu.addItem(redoItem)
editMenu.addItem(.separator())
editMenu.addItem(NSMenuItem(title:"Cut", action:#selector(NSText.cut(_:)), keyEquivalent:"x"))
editMenu.addItem(NSMenuItem(title:"Copy", action:#selector(NSText.copy(_:)), keyEquivalent:"c"))
editMenu.addItem(NSMenuItem(title:"Paste", action:#selector(NSText.paste(_:)), keyEquivalent:"v"))
editMenu.addItem(NSMenuItem(title:"Select All", action:#selector(NSText.selectAll(_:)), keyEquivalent:"a"))

// Licence menu
let licItem = NSMenuItem(title:"Licence", action:nil, keyEquivalent:""); mm.addItem(licItem)
let licMenu = NSMenu(title:"Licence"); licItem.submenu = licMenu

let licStateItem = NSMenuItem()
switch LicenseManager.shared.state {
case .trial(let d): licStateItem.title = "Trial - \(d) day\(d==1 ? "" : "s") remaining"
case .trialExpired:  licStateItem.title = "Trial Expired"
case .activated(_, let label): licStateItem.title = "Active - \(label)"
}
licStateItem.isEnabled = false
licMenu.addItem(licStateItem)
mh.licStatusItem = licStateItem
licMenu.addItem(.separator())

let enterKeyItem = NSMenuItem(title:"Licence & Account...", action:#selector(BPMenuHandler.showLicenceWindow), keyEquivalent:"l")
enterKeyItem.target = mh; licMenu.addItem(enterKeyItem)

let buyItem = NSMenuItem(title:"Buy BatchPress...", action:#selector(BPMenuHandler.buyLicence), keyEquivalent:"")
buyItem.target = mh; licMenu.addItem(buyItem)



// Help menu with update check
let helpItem = NSMenuItem(title:"Help", action:nil, keyEquivalent:""); mm.addItem(helpItem)
let helpMenu = NSMenu(title:"Help"); helpItem.submenu = helpMenu
let updateItem = NSMenuItem(title:"Check for Updates...", action:#selector(BPMenuHandler.checkForUpdates), keyEquivalent:"u")
updateItem.target = mh; helpMenu.addItem(updateItem)
helpMenu.addItem(.separator())
let helpWebItem = NSMenuItem(title:"Visit batchpress.carrd.co", action:#selector(BPMenuHandler.openWebsite), keyEquivalent:"")
helpWebItem.target = mh; helpMenu.addItem(helpWebItem)

NSApp.mainMenu = mm

// Transparent / vibrancy window
let win = NSWindow(
    contentRect: NSRect(x:0, y:0, width:640, height:620),
    styleMask: [.titled,.closable,.miniaturizable],
    backing: .buffered, defer:false
)
win.title = "BatchPress"
win.titlebarAppearsTransparent = true
win.isReleasedWhenClosed = false
win.level = .normal
win.isOpaque = false
win.backgroundColor = .clear
win.initialFirstResponder = nil   // prevent suffix field auto-selecting on launch
ctrl.window = win
win.nextResponder = ctrl  // ctrl in responder chain = menu items work

// Root visual effect - frosted glass full window
let rootVFX = NSVisualEffectView(frame:win.contentView!.bounds)
rootVFX.material     = .hudWindow
rootVFX.blendingMode = .behindWindow
rootVFX.state        = .active
rootVFX.autoresizingMask = [.width,.height]
win.contentView = rootVFX

// PressCheck-style dark gradient background
let rootTint = NSView(frame:rootVFX.bounds)
rootTint.wantsLayer = true
rootTint.autoresizingMask = [.width,.height]
// Gradient layer matching PressCheck topLeading -> bottomTrailing
let gradLayer = CAGradientLayer()
gradLayer.colors = [BP_BG_TOP.cgColor, BP_BG_BOT.cgColor]
gradLayer.startPoint = CGPoint(x:0, y:1)
gradLayer.endPoint   = CGPoint(x:1, y:0)
gradLayer.frame      = CGRect(x:0, y:0, width:2000, height:2000)
rootTint.layer?.addSublayer(gradLayer)
rootVFX.addSubview(rootTint)

let cv = rootVFX

// ---- HEADER ----
let headerVFX = NSVisualEffectView()
headerVFX.material     = .headerView
headerVFX.blendingMode = .behindWindow
headerVFX.state        = .active
headerVFX.wantsLayer   = true
headerVFX.layer?.borderWidth  = 0
headerVFX.layer?.cornerRadius = 0
headerVFX.translatesAutoresizingMaskIntoConstraints = false
cv.addSubview(headerVFX)

// Richer orange gradient overlay - PressCheck depth treatment
let headerOrange = NSView()
headerOrange.wantsLayer = true
// Gradient from deeper orange at top to slightly lighter at bottom
let hdrGrad = CAGradientLayer()
hdrGrad.colors = [
    NSColor(red:0.52, green:0.17, blue:0.02, alpha:0.85).cgColor,
    NSColor(red:0.65, green:0.24, blue:0.04, alpha:0.75).cgColor
]
hdrGrad.startPoint = CGPoint(x:0.5, y:1)
hdrGrad.endPoint   = CGPoint(x:0.5, y:0)
hdrGrad.frame      = CGRect(x:0, y:0, width:2000, height:2000)
headerOrange.layer?.addSublayer(hdrGrad)
// Subtle bottom border separator
let hdrBorder = CALayer()
hdrBorder.backgroundColor = NSColor(white:0, alpha:0.25).cgColor
hdrBorder.frame = CGRect(x:0, y:0, width:2000, height:0.5)
headerOrange.layer?.addSublayer(hdrBorder)
headerOrange.translatesAutoresizingMaskIntoConstraints = false
headerVFX.addSubview(headerOrange)

// v6.1 Logo — Liquid Glass icon disc + BATCH·PRESS wordmark
// Icon: frosted glass disc with "BP" monogram and orange accent ring
// App icon in titlebar — load from bundle, fall back to AppIcon.png next to executable
let _logoImg: NSImage? = {
    if let img = NSImage(named: "AppIcon") { return img }
    let candidates = [
        Bundle.main.resourcePath.map { $0 + "/AppIcon.png" } ?? "",
        Bundle.main.bundlePath + "/Contents/Resources/AppIcon.png",
        (Bundle.main.executablePath.map { URL(fileURLWithPath: $0).deletingLastPathComponent().path } ?? "") + "/AppIcon.png",
    ]
    for p in candidates { if let img = NSImage(contentsOfFile: p) { return img } }
    return nil
}()
let logoIconView = NSImageView(image: _logoImg ?? NSImage())
logoIconView.imageScaling = .scaleProportionallyUpOrDown
logoIconView.wantsLayer = true
logoIconView.layer?.cornerRadius = 8
logoIconView.layer?.masksToBounds = true
logoIconView.translatesAutoresizingMaskIntoConstraints = false
cv.addSubview(logoIconView)

// Wordmark labels hidden — icon contains the full BATCH / PRESS wordmark
let logoBatch = mkLabel("",0,true,NSColor.clear); cv.addSubview(logoBatch)
let logoPress = mkLabel("",0,false,NSColor.clear); cv.addSubview(logoPress)

// Status dots
// Clickable dots - green=running, orange=not running, grey=not installed
let idDot = NSButton(); idDot.bezelStyle = .inline; idDot.isBordered = false
idDot.wantsLayer = true; idDot.layer?.cornerRadius = 4.5
idDot.layer?.backgroundColor = NSColor(white:1,alpha:0.18).cgColor
idDot.title = ""; idDot.target = ctrl; idDot.action = #selector(BPController.toggleInDesign)
idDot.translatesAutoresizingMaskIntoConstraints = false
cv.addSubview(idDot); ctrl.idDot = idDot
let idLbl = mkLabel("InDesign",10,false,BP_TEXT2); cv.addSubview(idLbl)

let psDot = NSButton(); psDot.bezelStyle = .inline; psDot.isBordered = false
psDot.wantsLayer = true; psDot.layer?.cornerRadius = 4.5
psDot.layer?.backgroundColor = NSColor(white:1,alpha:0.18).cgColor
psDot.title = ""; psDot.target = ctrl; psDot.action = #selector(BPController.togglePhotoshop)
psDot.translatesAutoresizingMaskIntoConstraints = false
cv.addSubview(psDot); ctrl.psDot = psDot
let psLbl = mkLabel("Photoshop",10,false,BP_TEXT2); cv.addSubview(psLbl)

let aiDot = NSButton(); aiDot.bezelStyle = .inline; aiDot.isBordered = false
aiDot.wantsLayer = true; aiDot.layer?.cornerRadius = 4.5
aiDot.layer?.backgroundColor = NSColor(white:1,alpha:0.18).cgColor
aiDot.title = ""; aiDot.target = ctrl; aiDot.action = #selector(BPController.toggleIllustrator)
aiDot.translatesAutoresizingMaskIntoConstraints = false
cv.addSubview(aiDot); ctrl.aiDot = aiDot
let aiLbl = mkLabel("Illustrator",10,false,BP_TEXT2); cv.addSubview(aiLbl)

// Output folder
let outFolderFld = glassField(placeholder:"No output folder selected")
outFolderFld.isEditable = false; cv.addSubview(outFolderFld); ctrl.outFolderFld = outFolderFld
if let s = UserDefaults.standard.string(forKey:"bp_outFolder"), !s.isEmpty { outFolderFld.stringValue = s }

let outBtn = hoverPill("Browse")
outBtn.target = ctrl; outBtn.action = #selector(BPController.browseOutput)
cv.addSubview(outBtn)

let watchBtn = HoverButton()
watchBtn.isOrange = false
watchBtn.bezelStyle = .inline; watchBtn.isBordered = false
watchBtn.wantsLayer = true
watchBtn.layer?.cornerRadius = 9
watchBtn.layer?.backgroundColor = NSColor(white:1, alpha:0.13).cgColor
watchBtn.layer?.borderWidth = 1.0
watchBtn.layer?.borderColor = NSColor(white:1, alpha:0.18).cgColor
// Eye icon using NSImage
let eyeImg = NSImage(systemSymbolName: "eye.fill", accessibilityDescription: "Watch Folders")
watchBtn.image = eyeImg
watchBtn.imagePosition = .imageOnly
watchBtn.contentTintColor = BP_TEXT2
watchBtn.target = ctrl; watchBtn.action = #selector(BPController.toggleWatchPanel)
watchBtn.translatesAutoresizingMaskIntoConstraints = false
watchBtn.widthAnchor.constraint(equalToConstant:34).isActive = true
watchBtn.heightAnchor.constraint(equalToConstant:30).isActive = true
let watchArea = NSTrackingArea(rect:.zero, options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect], owner:watchBtn, userInfo:nil)
watchBtn.addTrackingArea(watchArea)
cv.addSubview(watchBtn); ctrl.watchBtn = watchBtn

// ---- FORMAT ROW ---- warm orange-tinted glass
let fmtCard = glassCard(radius:16, tint:0.0, border:0.18, glow:false, colorTint:NSColor(red:0.90, green:0.38, blue:0.06, alpha:0.08)); cv.addSubview(fmtCard)
ctrl.fmtCard = fmtCard

let inputPopup = NSPopUpButton()
stylePopup(inputPopup)
fmtCard.addSubview(inputPopup)
for t in [".indd",".psd",".ai",".eps"] { inputPopup.addItem(withTitle:t) }
inputPopup.target = ctrl; inputPopup.action = #selector(BPController.inputChanged(_:))
ctrl.inputPopup = inputPopup

let arrowLbl = mkLabel("→",16,false,BP_ORANGE2); fmtCard.addSubview(arrowLbl)

let outputPopup = NSPopUpButton()
stylePopup(outputPopup)
fmtCard.addSubview(outputPopup)
outputPopup.target = ctrl; outputPopup.action = #selector(BPController.outputChanged(_:))
ctrl.outputPopup = outputPopup

let suffixLbl = mkLabel("Suffix:", 12, false, BP_TEXT2); fmtCard.addSubview(suffixLbl)
let suffixFld = glassField("", placeholder:"e.g. _v2", width:110, pill:true)
fmtCard.addSubview(suffixFld)
ctrl.suffixFld = suffixFld

// ---- SETTINGS ---- cool purple-blue tinted glass
let sCard = glassCard(radius:16, tint:0.0, border:0.16, glow:false, colorTint:NSColor(red:0.30, green:0.20, blue:0.70, alpha:0.09)); cv.addSubview(sCard)
ctrl.settingsCard = sCard
// Populate output popup for current inputFmt (indd = PDF/JPEG/PNG)
ctrl.refreshOutputPopup()
// Now build settings with correct outputFmt
ctrl.rebuildSettings()
ctrl.loadPresets()

// ---- FILE LIST ---- blue-tinted glass
let fileCard = glassCard(radius:16, tint:0.0, border:0.16, glow:false, colorTint:NSColor(red:0.10, green:0.25, blue:0.65, alpha:0.09)); cv.addSubview(fileCard)
ctrl.fileCard = fileCard

let fileHdrLbl   = mkLabel("FILES",10,true,BP_TEXT3); fileCard.addSubview(fileHdrLbl)
let fileCountLbl = mkLabel("No files loaded",10,false,BP_TEXT2); fileCard.addSubview(fileCountLbl)

let fileScroll = NSScrollView()
fileScroll.translatesAutoresizingMaskIntoConstraints = false
fileScroll.hasVerticalScroller = true
fileScroll.drawsBackground = false
fileScroll.borderType = .noBorder
fileScroll.scrollerStyle = .overlay
fileScroll.autohidesScrollers = true
fileScroll.appearance = NSAppearance(named:.darkAqua)
fileCard.addSubview(fileScroll)

let fileTable = NSTableView()
fileTable.backgroundColor = .clear
fileTable.headerView = nil
fileTable.allowsMultipleSelection = true
fileTable.rowHeight = 50
fileTable.intercellSpacing = NSSize(width:0, height:4)
fileTable.selectionHighlightStyle = .none
let ftCol = NSTableColumn(identifier:NSUserInterfaceItemIdentifier("f"))
ftCol.isEditable = false
fileTable.addTableColumn(ftCol)
fileScroll.documentView = fileTable

let ftDel = BPTableDelegate()
ftDel.table = fileTable; ftDel.countLbl = fileCountLbl
fileTable.dataSource = ftDel; fileTable.delegate = ftDel
ctrl.fileTable = fileTable; ctrl.tableDelegate = ftDel; ftDel.registerDrop()

// Drop hint
let dropCard = glassCard(radius:14, tint:0.03, border:0.09)
fileCard.addSubview(dropCard)
let dropLbl = mkLabel("Drag & Drop Files Here",13,false,BP_TEXT2)
dropLbl.alignment = .center; dropLbl.translatesAutoresizingMaskIntoConstraints = false
dropCard.addSubview(dropLbl)
ftDel.dropView = dropCard

// File action buttons
let addBtn     = hoverPill("+ Add Files"); addBtn.target = ctrl; addBtn.action = #selector(BPController.addFiles)
let collateBtn = hoverPill("Collate Folder"); collateBtn.target = ctrl; collateBtn.action = #selector(BPController.collateFolder)
let packageBtn = hoverPill("Package"); packageBtn.target = ctrl; packageBtn.action = #selector(BPController.packageFiles)
let removeBtn  = hoverPill("Remove Selected"); removeBtn.target = ctrl; removeBtn.action = #selector(BPController.removeSelected)
let clearBtn   = hoverPill("Clear All"); clearBtn.target = ctrl; clearBtn.action = #selector(BPController.clearAll)
ctrl.packageBtn = packageBtn

for b in [addBtn,collateBtn,packageBtn,removeBtn,clearBtn] {
    b.heightAnchor.constraint(equalToConstant:30).isActive = true
    b.widthAnchor.constraint(greaterThanOrEqualToConstant:100).isActive = true
    fileCard.addSubview(b)
}

NSLayoutConstraint.activate([
    fileHdrLbl.topAnchor.constraint(equalTo:fileCard.topAnchor, constant:10),
    fileHdrLbl.leadingAnchor.constraint(equalTo:fileCard.leadingAnchor, constant:14),
    fileCountLbl.centerYAnchor.constraint(equalTo:fileHdrLbl.centerYAnchor),
    fileCountLbl.trailingAnchor.constraint(equalTo:fileCard.trailingAnchor, constant:-14),

    fileScroll.topAnchor.constraint(equalTo:fileHdrLbl.bottomAnchor, constant:6),
    fileScroll.leadingAnchor.constraint(equalTo:fileCard.leadingAnchor, constant:6),
    fileScroll.trailingAnchor.constraint(equalTo:fileCard.trailingAnchor, constant:-6),
    fileScroll.heightAnchor.constraint(equalToConstant:150),

    dropCard.topAnchor.constraint(equalTo:fileScroll.topAnchor, constant:4),
    dropCard.leadingAnchor.constraint(equalTo:fileCard.leadingAnchor, constant:8),
    dropCard.trailingAnchor.constraint(equalTo:fileCard.trailingAnchor, constant:-8),
    dropCard.heightAnchor.constraint(equalToConstant:128),
    dropLbl.centerXAnchor.constraint(equalTo:dropCard.centerXAnchor),
    dropLbl.centerYAnchor.constraint(equalTo:dropCard.centerYAnchor),

    addBtn.topAnchor.constraint(equalTo:fileScroll.bottomAnchor, constant:8),
    addBtn.leadingAnchor.constraint(equalTo:fileCard.leadingAnchor, constant:10),
    addBtn.bottomAnchor.constraint(equalTo:fileCard.bottomAnchor, constant:-10),
    collateBtn.centerYAnchor.constraint(equalTo:addBtn.centerYAnchor),
    collateBtn.leadingAnchor.constraint(equalTo:addBtn.trailingAnchor, constant:6),
    packageBtn.centerYAnchor.constraint(equalTo:addBtn.centerYAnchor),
    packageBtn.leadingAnchor.constraint(equalTo:collateBtn.trailingAnchor, constant:6),
    removeBtn.centerYAnchor.constraint(equalTo:addBtn.centerYAnchor),
    removeBtn.trailingAnchor.constraint(equalTo:clearBtn.leadingAnchor, constant:-6),
    clearBtn.centerYAnchor.constraint(equalTo:addBtn.centerYAnchor),
    clearBtn.trailingAnchor.constraint(equalTo:fileCard.trailingAnchor, constant:-10),
])

// ---- PROGRESS ---- neutral glass, subtle green tint when ready
let progCard = glassCard(radius:14, tint:0.0, border:0.14, glow:false, colorTint:NSColor(white:1, alpha:0.06)); cv.addSubview(progCard)
let progressBar = NSProgressIndicator()
progressBar.style = .bar; progressBar.minValue = 0; progressBar.maxValue = 100
progressBar.controlSize = .small
progressBar.translatesAutoresizingMaskIntoConstraints = false; progCard.addSubview(progressBar)
ctrl.progressBar = progressBar
let statusLbl = mkLabel("Ready",12,false,BP_TEXT2); progCard.addSubview(statusLbl); ctrl.statusLbl = statusLbl
let etaLbl    = mkLabel("",11,true,BP_ORANGE2);     etaLbl.alignment = .right; progCard.addSubview(etaLbl); ctrl.etaLbl = etaLbl

NSLayoutConstraint.activate([
    progressBar.topAnchor.constraint(equalTo:progCard.topAnchor, constant:10),
    progressBar.leadingAnchor.constraint(equalTo:progCard.leadingAnchor, constant:12),
    progressBar.trailingAnchor.constraint(equalTo:progCard.trailingAnchor, constant:-12),
    statusLbl.topAnchor.constraint(equalTo:progressBar.bottomAnchor, constant:5),
    statusLbl.leadingAnchor.constraint(equalTo:progCard.leadingAnchor, constant:12),
    statusLbl.bottomAnchor.constraint(equalTo:progCard.bottomAnchor, constant:-8),
    etaLbl.centerYAnchor.constraint(equalTo:statusLbl.centerYAnchor),
    etaLbl.trailingAnchor.constraint(equalTo:progCard.trailingAnchor, constant:-12),
    etaLbl.leadingAnchor.constraint(greaterThanOrEqualTo:statusLbl.trailingAnchor, constant:8),
])

// ---- BOTTOM BUTTONS ----
let previewBtn = hoverPill("Preview")
previewBtn.target = ctrl; previewBtn.action = #selector(BPController.previewFirst)
previewBtn.heightAnchor.constraint(equalToConstant:36).isActive = true
previewBtn.widthAnchor.constraint(equalToConstant:100).isActive = true
cv.addSubview(previewBtn); ctrl.previewBtn = previewBtn

let exportBtn = hoverPill("Export", orange:true, size:14)
exportBtn.target = ctrl; exportBtn.action = #selector(BPController.exportAll)
exportBtn.layer?.cornerRadius = 11
exportBtn.widthAnchor.constraint(equalToConstant:110).isActive = true
exportBtn.heightAnchor.constraint(equalToConstant:36).isActive = true
cv.addSubview(exportBtn); ctrl.exportBtn = exportBtn

// URL + dev credit - plain text, right aligned, URL on top, dev below
let webLbl = mkLabel("batchpress.carrd.co", 10, false, BP_TEXT3)
webLbl.alignment = .right
cv.addSubview(webLbl)

let devLbl = mkLabel("Developed by Stephen Underwood", 9, false, BP_TEXT3)
devLbl.alignment = .right
cv.addSubview(devLbl)

// Open Output Folder button
let openOutputBtn = hoverPill("Output Folder")
openOutputBtn.target = ctrl; openOutputBtn.action = #selector(BPController.openOutputFolder)
openOutputBtn.heightAnchor.constraint(equalToConstant:34).isActive = true
cv.addSubview(openOutputBtn)

// ---- LAYOUT ----
let P: CGFloat = 12

NSLayoutConstraint.activate([
    // Header
    headerVFX.topAnchor.constraint(equalTo:cv.topAnchor),
    headerVFX.leadingAnchor.constraint(equalTo:cv.leadingAnchor),
    headerVFX.trailingAnchor.constraint(equalTo:cv.trailingAnchor),
    headerVFX.heightAnchor.constraint(equalToConstant:50),
    headerOrange.topAnchor.constraint(equalTo:headerVFX.topAnchor),
    headerOrange.bottomAnchor.constraint(equalTo:headerVFX.bottomAnchor),
    headerOrange.leadingAnchor.constraint(equalTo:headerVFX.leadingAnchor),
    headerOrange.trailingAnchor.constraint(equalTo:headerVFX.trailingAnchor),

    // Logo icon + wordmark
    logoIconView.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    logoIconView.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:10),
    logoIconView.widthAnchor.constraint(equalToConstant:38),
    logoIconView.heightAnchor.constraint(equalToConstant:38),
    // logoBatch/logoPress are hidden zero-size placeholders; idDot anchors off logoIconView
    logoBatch.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    logoBatch.leadingAnchor.constraint(equalTo:logoIconView.trailingAnchor),
    logoPress.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    logoPress.leadingAnchor.constraint(equalTo:logoBatch.leadingAnchor),

    // Dots + folder
    idDot.widthAnchor.constraint(equalToConstant:9), idDot.heightAnchor.constraint(equalToConstant:9),
    psDot.widthAnchor.constraint(equalToConstant:9), psDot.heightAnchor.constraint(equalToConstant:9),
    aiDot.widthAnchor.constraint(equalToConstant:9), aiDot.heightAnchor.constraint(equalToConstant:9),
    idDot.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    idDot.leadingAnchor.constraint(equalTo:logoIconView.trailingAnchor, constant:12),
    idLbl.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    idLbl.leadingAnchor.constraint(equalTo:idDot.trailingAnchor, constant:4),
    psDot.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    psDot.leadingAnchor.constraint(equalTo:idLbl.trailingAnchor, constant:10),
    psLbl.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    psLbl.leadingAnchor.constraint(equalTo:psDot.trailingAnchor, constant:4),
    aiDot.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    aiDot.leadingAnchor.constraint(equalTo:psLbl.trailingAnchor, constant:10),
    aiLbl.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    aiLbl.leadingAnchor.constraint(equalTo:aiDot.trailingAnchor, constant:4),

    outFolderFld.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    outFolderFld.leadingAnchor.constraint(equalTo:aiLbl.trailingAnchor, constant:10),
    outFolderFld.trailingAnchor.constraint(equalTo:outBtn.leadingAnchor, constant:-8),
    outBtn.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    outBtn.trailingAnchor.constraint(equalTo:watchBtn.leadingAnchor, constant:-6),
    outBtn.widthAnchor.constraint(equalToConstant:114),
    outBtn.heightAnchor.constraint(equalToConstant:30),
    watchBtn.centerYAnchor.constraint(equalTo:headerVFX.centerYAnchor),
    watchBtn.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-P),

    // Format card
    fmtCard.topAnchor.constraint(equalTo:headerVFX.bottomAnchor, constant:P),
    fmtCard.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:P),
    fmtCard.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-P),
    fmtCard.heightAnchor.constraint(equalToConstant:50),
    inputPopup.centerYAnchor.constraint(equalTo:fmtCard.centerYAnchor),
    inputPopup.leadingAnchor.constraint(equalTo:fmtCard.leadingAnchor, constant:10),
    inputPopup.widthAnchor.constraint(equalToConstant:120),
    arrowLbl.centerYAnchor.constraint(equalTo:fmtCard.centerYAnchor),
    arrowLbl.leadingAnchor.constraint(equalTo:inputPopup.trailingAnchor, constant:8),
    outputPopup.centerYAnchor.constraint(equalTo:fmtCard.centerYAnchor),
    outputPopup.leadingAnchor.constraint(equalTo:arrowLbl.trailingAnchor, constant:8),
    suffixLbl.centerYAnchor.constraint(equalTo:fmtCard.centerYAnchor),
    suffixLbl.leadingAnchor.constraint(equalTo:outputPopup.trailingAnchor, constant:20),
    suffixFld.centerYAnchor.constraint(equalTo:fmtCard.centerYAnchor),
    suffixFld.leadingAnchor.constraint(equalTo:suffixLbl.trailingAnchor, constant:8),
    suffixFld.trailingAnchor.constraint(lessThanOrEqualTo:fmtCard.trailingAnchor, constant:-14),
    outputPopup.widthAnchor.constraint(equalToConstant:110),

    // Settings
    sCard.topAnchor.constraint(equalTo:fmtCard.bottomAnchor, constant:P),
    sCard.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:P),
    sCard.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-P),

    // Files
    fileCard.topAnchor.constraint(equalTo:sCard.bottomAnchor, constant:P),
    fileCard.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:P),
    fileCard.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-P),

    // Progress
    progCard.topAnchor.constraint(equalTo:fileCard.bottomAnchor, constant:P),
    progCard.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:P),
    progCard.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-P),

    // Bottom buttons: Open Output | Preview | Export  (all left), text far right
    openOutputBtn.topAnchor.constraint(equalTo:progCard.bottomAnchor, constant:P),
    openOutputBtn.leadingAnchor.constraint(equalTo:cv.leadingAnchor, constant:P),
    openOutputBtn.bottomAnchor.constraint(equalTo:cv.bottomAnchor, constant:-P),
    previewBtn.centerYAnchor.constraint(equalTo:openOutputBtn.centerYAnchor),
    previewBtn.leadingAnchor.constraint(equalTo:openOutputBtn.trailingAnchor, constant:8),
    previewBtn.widthAnchor.constraint(equalTo:exportBtn.widthAnchor),
    exportBtn.centerYAnchor.constraint(equalTo:openOutputBtn.centerYAnchor),
    exportBtn.leadingAnchor.constraint(equalTo:previewBtn.trailingAnchor, constant:8),
    devLbl.centerYAnchor.constraint(equalTo:openOutputBtn.centerYAnchor, constant:-8),
    devLbl.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-P),
    webLbl.centerYAnchor.constraint(equalTo:openOutputBtn.centerYAnchor, constant:8),
    webLbl.trailingAnchor.constraint(equalTo:cv.trailingAnchor, constant:-P),
])

// Status refresh
Timer.scheduledTimer(withTimeInterval:2, repeats:true) { _ in
    DispatchQueue.main.async {
        ctrl.updateStatusDots()
        ctrl.updateIdleStatus()
    }
}
ctrl.updateStatusDots()

// ---- WATCH PANEL - child window that attaches to right of main window ----
let watchWin = NSWindow(
    contentRect: NSRect(x:0, y:0, width:260, height:600),
    styleMask: [.borderless],
    backing: .buffered, defer: false
)
watchWin.isOpaque = false
watchWin.backgroundColor = .clear
watchWin.isReleasedWhenClosed = false
// Slightly above .normal so it stays above the main window even after the
// user clicks back on the main window (child-window ordering alone isn't
// reliably preserved across manual refocus).
watchWin.level = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue + 1)

// Watch panel vibrancy
let watchVFX = NSVisualEffectView(frame: watchWin.contentView!.bounds)
watchVFX.material = .underWindowBackground; watchVFX.blendingMode = .behindWindow
watchVFX.state = .active; watchVFX.wantsLayer = true
watchVFX.layer?.cornerRadius = 16
watchVFX.layer?.masksToBounds = true
watchVFX.autoresizingMask = [.width,.height]
watchWin.contentView = watchVFX

// PressCheck gradient background in watch panel
let watchTint = NSView(frame: watchVFX.bounds); watchTint.wantsLayer = true
watchTint.autoresizingMask = [.width,.height]
let wpGrad = CAGradientLayer()
wpGrad.colors = [BP_BG_TOP.cgColor, BP_BG_BOT.cgColor]
wpGrad.startPoint = CGPoint(x:0,y:1); wpGrad.endPoint = CGPoint(x:1,y:0)
wpGrad.frame = CGRect(x:0,y:0,width:2000,height:2000)
watchTint.layer?.addSublayer(wpGrad)
watchVFX.addSubview(watchTint)

let wv = watchVFX  // shorthand

// Orange header
let watchHdrVFX = NSVisualEffectView()
watchHdrVFX.material = .headerView; watchHdrVFX.blendingMode = .behindWindow
watchHdrVFX.state = .active; watchHdrVFX.wantsLayer = true
watchHdrVFX.translatesAutoresizingMaskIntoConstraints = false; wv.addSubview(watchHdrVFX)
let watchHdrTint = NSView(); watchHdrTint.wantsLayer = true
let wpHdrGrad = CAGradientLayer()
wpHdrGrad.colors = [
    NSColor(red:0.52,green:0.17,blue:0.02,alpha:0.85).cgColor,
    NSColor(red:0.65,green:0.24,blue:0.04,alpha:0.75).cgColor
]
wpHdrGrad.startPoint = CGPoint(x:0.5,y:1); wpHdrGrad.endPoint = CGPoint(x:0.5,y:0)
wpHdrGrad.frame = CGRect(x:0,y:0,width:2000,height:2000)
watchHdrTint.layer?.addSublayer(wpHdrGrad)
watchHdrTint.translatesAutoresizingMaskIntoConstraints = false; watchHdrVFX.addSubview(watchHdrTint)

let watchTitleLbl = mkLabel("Watched Folders", 12, true, BP_TEXT)
watchTitleLbl.translatesAutoresizingMaskIntoConstraints = false; wv.addSubview(watchTitleLbl)

let activeSecLbl = mkLabel("ACTIVE WATCHES", 9, true, BP_TEXT3)
activeSecLbl.translatesAutoresizingMaskIntoConstraints = false; wv.addSubview(activeSecLbl)

let watchScroll = NSScrollView()
watchScroll.hasVerticalScroller = true; watchScroll.drawsBackground = false
watchScroll.borderType = .noBorder; watchScroll.translatesAutoresizingMaskIntoConstraints = false
watchScroll.scrollerStyle = .overlay; watchScroll.autohidesScrollers = true
watchScroll.appearance = NSAppearance(named:.darkAqua)
wv.addSubview(watchScroll)

let watchTable = NSTableView()
watchTable.backgroundColor = .clear; watchTable.headerView = nil
watchTable.rowHeight = 90; watchTable.intercellSpacing = NSSize(width:0, height:4)
watchTable.selectionHighlightStyle = .none
let wtCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("w"))
wtCol.isEditable = false; watchTable.addTableColumn(wtCol)
watchScroll.documentView = watchTable

let addWatchBtn = hoverPill("+ New Watched Folder", orange:true)
addWatchBtn.target = ctrl; addWatchBtn.action = #selector(BPController.addWatchedFolder)
addWatchBtn.heightAnchor.constraint(equalToConstant:30).isActive = true
wv.addSubview(addWatchBtn)

let hotSecLbl = mkLabel("INDESIGN HOT FOLDERS", 9, true, BP_TEXT3)
hotSecLbl.translatesAutoresizingMaskIntoConstraints = false; wv.addSubview(hotSecLbl)

let scanHotBtn = hoverPill("Scan for Hot Folders")
scanHotBtn.target = ctrl; scanHotBtn.action = #selector(BPController.scanHotFolders)
scanHotBtn.heightAnchor.constraint(equalToConstant:26).isActive = true
wv.addSubview(scanHotBtn)

let logSecLbl = mkLabel("RECENT ACTIVITY", 9, true, BP_TEXT3)
logSecLbl.translatesAutoresizingMaskIntoConstraints = false; wv.addSubview(logSecLbl)

let logCard = glassCard(radius:12, tint:0.05, border:0.12); wv.addSubview(logCard)
let watchLogLbl = mkLabel("No activity yet.", 9, false, BP_TEXT3)
watchLogLbl.alignment = .left; watchLogLbl.maximumNumberOfLines = 10
watchLogLbl.translatesAutoresizingMaskIntoConstraints = false; logCard.addSubview(watchLogLbl)

let WP: CGFloat = 10
NSLayoutConstraint.activate([
    watchHdrVFX.topAnchor.constraint(equalTo:wv.topAnchor),
    watchHdrVFX.leadingAnchor.constraint(equalTo:wv.leadingAnchor),
    watchHdrVFX.trailingAnchor.constraint(equalTo:wv.trailingAnchor),
    watchHdrVFX.heightAnchor.constraint(equalToConstant:50),
    watchHdrTint.topAnchor.constraint(equalTo:watchHdrVFX.topAnchor),
    watchHdrTint.bottomAnchor.constraint(equalTo:watchHdrVFX.bottomAnchor),
    watchHdrTint.leadingAnchor.constraint(equalTo:watchHdrVFX.leadingAnchor),
    watchHdrTint.trailingAnchor.constraint(equalTo:watchHdrVFX.trailingAnchor),
    watchTitleLbl.centerYAnchor.constraint(equalTo:watchHdrVFX.centerYAnchor),
    watchTitleLbl.leadingAnchor.constraint(equalTo:wv.leadingAnchor, constant:10),
    activeSecLbl.topAnchor.constraint(equalTo:watchHdrVFX.bottomAnchor, constant:10),
    activeSecLbl.leadingAnchor.constraint(equalTo:wv.leadingAnchor, constant:WP),
    watchScroll.topAnchor.constraint(equalTo:activeSecLbl.bottomAnchor, constant:4),
    watchScroll.leadingAnchor.constraint(equalTo:wv.leadingAnchor, constant:6),
    watchScroll.trailingAnchor.constraint(equalTo:wv.trailingAnchor, constant:-6),
    watchScroll.heightAnchor.constraint(equalToConstant:160),
    addWatchBtn.topAnchor.constraint(equalTo:watchScroll.bottomAnchor, constant:6),
    addWatchBtn.leadingAnchor.constraint(equalTo:wv.leadingAnchor, constant:WP),
    addWatchBtn.trailingAnchor.constraint(equalTo:wv.trailingAnchor, constant:-WP),
    hotSecLbl.topAnchor.constraint(equalTo:addWatchBtn.bottomAnchor, constant:12),
    hotSecLbl.leadingAnchor.constraint(equalTo:wv.leadingAnchor, constant:WP),
    scanHotBtn.topAnchor.constraint(equalTo:hotSecLbl.bottomAnchor, constant:4),
    scanHotBtn.leadingAnchor.constraint(equalTo:wv.leadingAnchor, constant:WP),
    scanHotBtn.trailingAnchor.constraint(equalTo:wv.trailingAnchor, constant:-WP),
    logSecLbl.topAnchor.constraint(equalTo:scanHotBtn.bottomAnchor, constant:12),
    logSecLbl.leadingAnchor.constraint(equalTo:wv.leadingAnchor, constant:WP),
    logCard.topAnchor.constraint(equalTo:logSecLbl.bottomAnchor, constant:4),
    logCard.leadingAnchor.constraint(equalTo:wv.leadingAnchor, constant:6),
    logCard.trailingAnchor.constraint(equalTo:wv.trailingAnchor, constant:-6),
    logCard.bottomAnchor.constraint(lessThanOrEqualTo:wv.bottomAnchor, constant:-WP),
    watchLogLbl.topAnchor.constraint(equalTo:logCard.topAnchor, constant:8),
    watchLogLbl.leadingAnchor.constraint(equalTo:logCard.leadingAnchor, constant:8),
    watchLogLbl.trailingAnchor.constraint(equalTo:logCard.trailingAnchor, constant:-8),
    watchLogLbl.bottomAnchor.constraint(equalTo:logCard.bottomAnchor, constant:-8),
])

// Store references
ctrl.watchLogLbl = watchLogLbl
ctrl.watchTable  = watchTable
WatchManager.shared.logLabel   = watchLogLbl
WatchManager.shared.panelTable = watchTable

let watchDelegate = WatchTableDelegate()
watchDelegate.watchTable = watchTable
watchTable.dataSource = watchDelegate
watchTable.delegate   = watchDelegate

// Attach child window - it will move with the main window
win.addChildWindow(watchWin, ordered: .above)
watchWin.orderOut(nil)  // hidden initially
ctrl.watchPanel = watchWin.contentView as? NSVisualEffectView

// Store watchWin reference via a helper function in BPController
ctrl.setWatchWindow(watchWin)

WatchManager.shared.startAll()
ctrl.startWindowTracking()

win.center()
win.makeKeyAndOrderFront(nil)
NSApp.setActivationPolicy(.regular)
NSApp.activate(ignoringOtherApps:true)

// MARK: - BatchPress Tour
// Register tour steps — anchored to live UI views via weak captures.
// Triggered on first launch via UserDefaults "bp_tour_shown".
BPTour.shared.steps = [
    BPTourStepDef(
        title: "Format & Output",
        body:  "Choose your export format — JPEG, PNG, TIFF, WebP and more. Set quality and colour space here.",
        anchor: { [weak ctrl] in ctrl?.fmtCard },
        edge:  .maxX
    ),
    BPTourStepDef(
        title: "Filename Suffix",
        body:  "Add a custom suffix to every exported filename — handy for versioning like _v2 or _web.",
        anchor: { [weak ctrl] in ctrl?.suffixFld },
        edge:  .maxY
    ),
    BPTourStepDef(
        title: "Settings",
        body:  "Adjust quality, DPI, colour space, resizing and metadata stripping. All settings apply to every file in the batch.",
        anchor: { [weak ctrl] in ctrl?.settingsCard },
        edge:  .maxX
    ),
    BPTourStepDef(
        title: "File List",
        body:  "Drag images here, or click '+ Add Files' to add files to the batch.",
        anchor: { [weak ctrl] in ctrl?.fileCard },
        edge:  .maxX
    ),
    BPTourStepDef(
        title: "Watch Folders",
        body:  "BatchPress can watch a folder and auto-export new files the moment they arrive — great for dropbox workflows.",
        anchor: { [weak ctrl] in ctrl?.watchBtn },
        edge:  .minY
    ),
    BPTourStepDef(
        title: "You're all set!",
        body:  "Drop files, pick a format, export. Find this tour again any time via Help → Take Tour.",
        anchor: { [weak ctrl] in ctrl?.exportBtn },
        edge:  .minY
    ),
]

// First-launch tour trigger (delayed slightly so the window settles)
DispatchQueue.main.asyncAfter(deadline:.now() + 0.8) {
    if !UserDefaults.standard.bool(forKey:"bp_tour_shown") {
        UserDefaults.standard.set(true, forKey:"bp_tour_shown")
        BPTour.shared.start()
    }
}

// "Take Tour" in Help menu
if let helpMenu = NSApp.mainMenu?.item(withTitle:"Help")?.submenu {
    let tourItem = NSMenuItem(title:"Take Tour", action:#selector(BPController.takeTour), keyEquivalent:"")
    tourItem.target = ctrl
    helpMenu.insertItem(tourItem, at:0)
    helpMenu.insertItem(.separator(), at:1)
}

// MARK: - App Icon
// DO NOT set NSApp.applicationIconImage manually here.
// macOS loads the icon from CFBundleIconFile in Info.plist (AppIcon.icns) automatically.
// Setting it manually bypasses system sizing, causing an oversized app-switcher icon
// and removing the selection highlight ring. The .icns built by iconutil contains all
// required sizes (16–1024pt); macOS picks the right one for Dock/app-switcher/etc.

// Check for updates silently on launch
DispatchQueue.main.asyncAfter(deadline:.now() + 2.0) {
    BPUpdateChecker.shared.checkForUpdates(silent: true)
}

// License check on launch
DispatchQueue.main.asyncAfter(deadline:.now() + 0.3) {
    let licState = LicenseManager.shared.state
    switch licState {
    case .trialExpired:
        // Expired - must activate to continue
        let wc = ActivationWindowController(onActivated: {
            win.makeKeyAndOrderFront(nil)
        })
        ActivationWindowController.shared = wc
        wc.window?.center()
        wc.showWindow(nil)
        wc.window?.makeKeyAndOrderFront(nil)
    case .trial(let d) where d == 7:
        // First launch - show welcome briefly
        let alert = NSAlert()
        alert.messageText = "Welcome to BatchPress"
        alert.informativeText = "You have a 7-day free trial. Enter a licence key from batchpress.carrd.co at any time to unlock permanently."
        alert.addButton(withTitle: "Start Trial")
        alert.addButton(withTitle: "Enter Licence Key")
        let response = alert.runModal()
        if response == .alertSecondButtonReturn {
            let wc = ActivationWindowController(onActivated: { win.makeKeyAndOrderFront(nil) })
            ActivationWindowController.shared = wc
            wc.window?.center(); wc.showWindow(nil)
        }
    default:
        break // Active licence or mid-trial - just launch normally
    }
}

app.run()
