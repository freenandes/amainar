import AppKit

/// Windows their browser says are private: never recorded, captured or shown while "Incognito windows" is in
/// the Never Recorded list.
///
/// Chromium browsers (Chrome, Edge, Brave and others) give each window a scripting `mode`, "normal" or "incognito",
/// set once when it opens. Amainar asks any app whose scripting dictionary declares it, so it keeps no list of
/// browsers, and never reads titles to guess. Asking needs Automation access to each browser: until a browser
/// answers, or if access is refused, its windows are shown. Safari and Firefox don't say.
@MainActor
final class PrivateWindows {
    private let registry: WindowRegistry
    private let isEnabled: () -> Bool
    /// By registry ID. A window's mode never changes, so it's asked about once.
    private var verdicts: [UUID: Bool] = [:]
    /// Each browser's last answer, for windows only ScreenCaptureKit sees.
    private var answers: [pid_t: [PrivateWindowMatch.Window]] = [:]
    private var asking: Set<pid_t> = []
    /// Whether an app's scripting dictionary declares the window mode, by bundle path.
    private var declaresMode: [String: Bool] = [:]
    /// Asking can wait on the Automation prompt, so it happens off the main thread, one browser at a time.
    private static let queue = DispatchQueue(label: "dev.amainar.Amainar.private-windows")

    init(registry: WindowRegistry, isEnabled: @escaping () -> Bool) {
        self.registry = registry
        self.isEnabled = isEnabled
    }

    /// `id` is nil for a window only ScreenCaptureKit sees (a desktop not visited since launch): its title and
    /// frame tell. Unsure counts as not private, and asks the browser again.
    func isPrivate(_ id: UUID?, pid: pid_t, title: String = "", frame: CGRect = .null) -> Bool {
        guard isEnabled(), declaresMode(pid) else { return false }
        let verdict = id.map { verdicts[$0] } ?? answers[pid].flatMap { PrivateWindowMatch.isPrivate(title: title, frame: frame, among: $0) }
        if verdict == nil { ask(pid) }
        return verdict ?? false
    }

    private func declaresMode(_ pid: pid_t) -> Bool {
        guard let bundle = NSRunningApplication(processIdentifier: pid)?.bundleURL.flatMap(Bundle.init(url:)) else { return false }
        if let known = declaresMode[bundle.bundlePath] { return known }
        let sdef = (bundle.object(forInfoDictionaryKey: "OSAScriptingDefinition") as? String).flatMap { bundle.url(forResource: $0, withExtension: nil) }
        let modes = sdef.flatMap { try? XMLDocument(contentsOf: $0).nodes(forXPath: "//class[@name='window']/property[@code='mode']") } ?? []
        declaresMode[bundle.bundlePath] = !modes.isEmpty
        return !modes.isEmpty
    }

    private func ask(_ pid: pid_t) {
        guard asking.insert(pid).inserted else { return }
        Task {
            let windows = await withCheckedContinuation { done in
                Self.queue.async { done.resume(returning: Self.windows(ofAppWithPID: pid)) }
            }
            asking.remove(pid)
            guard let windows else { return }
            answers[pid] = windows
            verdicts = verdicts.filter { registry.knownIDs.contains($0.key) }
            for entry in registry.entries where entry.pid == pid && verdicts[entry.id] == nil {
                guard let (frame, title) = WindowRegistry.frameAndTitle(entry.element) else { continue }
                verdicts[entry.id] = PrivateWindowMatch.isPrivate(title: title, frame: frame, among: windows)
            }
        }
    }

    // MARK: - Apple Events

    /// Each window's title, frame and mode, from the browser. Nil if it can't answer or Amainar may not ask.
    private nonisolated static func windows(ofAppWithPID pid: pid_t) -> [PrivateWindowMatch.Window]? {
        let target = NSAppleEventDescriptor(processIdentifier: pid)
        guard AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, true) == noErr,
              let titles = everyWindow(FourCharCode(pName), of: target),
              let bounds = everyWindow(FourCharCode(pBounds), of: target),
              let modes = everyWindow(0x6D6F_6465, of: target), // 'mode'
              case let frames = bounds.compactMap(frame), frames.count == titles.count, frames.count == modes.count
        else { return nil }
        return titles.indices.map { .init(title: titles[$0].stringValue ?? "", frame: frames[$0], isPrivate: modes[$0].stringValue == "incognito") }
    }

    /// `get <property> of every window`.
    private nonisolated static func everyWindow(_ property: FourCharCode, of target: NSAppleEventDescriptor) -> [NSAppleEventDescriptor]? {
        let all = withUnsafeBytes(of: FourCharCode(kAEAll)) {
            NSAppleEventDescriptor(descriptorType: DescType(typeAbsoluteOrdinal), bytes: $0.baseAddress, length: $0.count)
        }
        guard let all, let windows = specifier([keyAEDesiredClass: .init(typeCode: FourCharCode(cWindow)), keyAEContainer: .null(),
                                                keyAEKeyForm: .init(enumCode: FourCharCode(formAbsolutePosition)), keyAEKeyData: all]),
              let value = specifier([keyAEDesiredClass: .init(typeCode: FourCharCode(cProperty)), keyAEContainer: windows,
                                     keyAEKeyForm: .init(enumCode: FourCharCode(formPropertyID)), keyAEKeyData: .init(typeCode: property)])
        else { return nil }
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kAECoreSuite), eventID: AEEventID(kAEGetData), targetDescriptor: target,
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(value, forKeyword: keyDirectObject)
        let list = (try? event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 2))?.paramDescriptor(forKeyword: keyDirectObject)
        return list.map { list in (0..<list.numberOfItems).compactMap { list.atIndex($0 + 1) } }
    }

    private nonisolated static func specifier(_ fields: [Int: NSAppleEventDescriptor]) -> NSAppleEventDescriptor? {
        let record = NSAppleEventDescriptor.record()
        for (keyword, value) in fields { record.setDescriptor(value, forKeyword: AEKeyword(keyword)) }
        return record.coerce(toDescriptorType: DescType(typeObjectSpecifier))
    }

    /// Chromium answers a QuickDraw rectangle: top, left, bottom, right, from the top left of the main display.
    private nonisolated static func frame(_ bounds: NSAppleEventDescriptor) -> CGRect? {
        guard let data = bounds.coerce(toDescriptorType: DescType(typeQDRectangle))?.data, data.count == 8 else { return nil }
        let edges = data.withUnsafeBytes { raw in (0..<4).map { CGFloat(raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self)) } }
        return CGRect(x: edges[1], y: edges[0], width: edges[3] - edges[1], height: edges[2] - edges[0])
    }
}
