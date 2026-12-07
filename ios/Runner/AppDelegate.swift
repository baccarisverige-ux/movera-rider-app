import Contacts
import ContactsUI
import Flutter
import UIKit
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // v0.18.157 (owner 2026-11-24 "Add to admin all kind of crash"): the
    // native crash catcher first, so a crash during start is caught too.
    MoveraCrashCatcher.install()
    // Owner 2026-12-06 "Hide it": no Apple Writing Tools bar above the keyboard.
    MoveraWritingTools.hide()
    // GMSApiKey comes from the GOOGLE_MAPS_API_KEY build setting
    // (ios/Flutter/Secrets.xcconfig). Without a key the Maps SDK must not be
    // used, so Dart asks over "movera/maps_config" and shows its no-map
    // fallback instead of creating a GoogleMap.
    let mapsAPIKey = (Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let hasMapsAPIKey = !mapsAPIKey.isEmpty && !mapsAPIKey.hasPrefix("$(")
    if hasMapsAPIKey {
      GMSServices.provideAPIKey(mapsAPIKey)
    } else {
      NSLog("[movera] GOOGLE_MAPS_API_KEY is not set: maps are disabled in this build.")
    }
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = self.registrar(forPlugin: "MoveraMapsConfig") {
      let channel = FlutterMethodChannel(
        name: "movera/maps_config",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        if call.method == "hasGoogleMapsKey" {
          result(hasMapsAPIKey)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    // v0.18.205 guest booking R5 (owner 2026-12-06, Option 1): the system
    // contact picker; no contacts permission, no Info.plist text.
    if let registrar = self.registrar(forPlugin: "MoveraContactNamePicker") {
      MoveraContactNamePicker.register(registrar.messenger())
    }
    // Owner 2026-12-07 (prototype): Apple's system Liquid Glass tab bar on
    // iOS 26+ as a platform view; Dart keeps its own bar on older iOS.
    if let registrar = self.registrar(forPlugin: "MoveraGlassTabBar") {
      MoveraGlassTabBarFactory.register(registrar)
    }
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    // Owner 2026-12-04 (light keyboard): the iOS 26 keyboard is rounded glass
    // that shows what is behind it. The native window and Flutter's root view
    // default to black, so the keyboard looked grey with black corners. White
    // behind it gives the clean light keyboard.
    window?.backgroundColor = .white
    window?.rootViewController?.view.backgroundColor = .white
    return launched
  }
}

// Owner 2026-12-06 ("Hide it"): iOS 18+ shows Apple Intelligence "Writing
// Tools" (Proofread / Rewrite) above the keyboard when text is selected.
// UIKit asks the text view for the optional UITextInputTraits property
// writingToolsBehavior; Flutter's FlutterTextInputView (engine
// shell/platform/darwin/ios/framework/Source/FlutterTextInputPlugin.h:140)
// does not implement it, so UIKit uses .default. We add the getter to that
// class at runtime, returning .none. Safe by design:
// - only on iOS 18+ (#available), where the property exists;
// - the class is looked up by name; if a Flutter update renames it, nothing
//   happens (no crash, the bar just shows again);
// - class_addMethod never replaces a getter Flutter may add itself later;
// - FlutterSecureTextInputView (password fields) is a subclass and inherits it.
enum MoveraWritingTools {
  static func hide() {
    guard #available(iOS 18.0, *) else { return }
    guard let cls = NSClassFromString("FlutterTextInputView") else {
      NSLog("[movera] FlutterTextInputView not found: Writing Tools stay visible.")
      return
    }
    let none = UIWritingToolsBehavior.none.rawValue
    let getter: @convention(block) (AnyObject) -> Int = { _ in none }
    // "q@:" = returns NSInteger (UIWritingToolsBehavior), takes self and _cmd.
    _ = class_addMethod(
      cls, NSSelectorFromString("writingToolsBehavior"),
      imp_implementationWithBlock(getter), "q@:")
  }
}

// v0.18.205 guest booking R5: CNContactPickerViewController runs out of
// process and hands back only the contact the rider picks, so no contacts
// permission (and no NSContactsUsageDescription) is needed. Only givenName and
// familyName are read; nothing is stored or logged.
final class MoveraContactNamePicker: NSObject, CNContactPickerDelegate {
  static let shared = MoveraContactNamePicker()
  private var pending: FlutterResult?

  static func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "movera/contact_name_picker", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "pick" else { return result(FlutterMethodNotImplemented) }
      shared.pick(result)
    }
  }

  private func pick(_ result: @escaping FlutterResult) {
    // Fable G2: a picker closed by a swipe may never call the cancel
    // callback; a new pick first answers that old one with nil.
    pending?(nil)
    pending = nil
    guard let root = UIApplication.shared.connectedScenes
        .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first
    else { return result(nil) }
    var top = root
    while let shown = top.presentedViewController { top = shown }
    pending = result
    let picker = CNContactPickerViewController()
    picker.delegate = self
    picker.displayedPropertyKeys = [CNContactGivenNameKey, CNContactFamilyNameKey]
    top.present(picker, animated: true)
  }

  func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
    pending?(["givenName": contact.givenName, "familyName": contact.familyName])
    pending = nil
  }

  func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
    pending?(nil)
    pending = nil
  }
}

// v0.18.157 crash catcher (contract.json#crashCatcher.nativeReason), no third-party SDK:
// an uncaught NSException or a fatal signal writes its name, reason and stack to
// Application Support/movera_native_crash.json; the Dart side reads and deletes it at the
// next launch and sends it as a native_crash report. movera_device.json carries the device
// model and the iOS version. Keep the file names in step with lib/core/observability/crash_files.dart.
private var moveraCrashPath: [CChar] = []
private var moveraSignalBodies: [Int32: [CChar]] = [:]
private var moveraOldActions: [Int32: sigaction] = [:]
private var moveraOldExceptionHandler: (@convention(c) (NSException) -> Void)?

private func moveraSignalHandler(_ sig: Int32) {
  if let body = moveraSignalBodies[sig], !moveraCrashPath.isEmpty {
    moveraCrashPath.withUnsafeBufferPointer { path in
      // O_EXCL: a signal after an uncaught exception never overwrites its file.
      let fd = open(path.baseAddress!, O_WRONLY | O_CREAT | O_EXCL, 0o644)
      if fd >= 0 {
        body.withUnsafeBufferPointer { bytes in _ = write(fd, bytes.baseAddress!, bytes.count - 1) }
        close(fd)
      }
    }
  }
  // Hand the signal on as before (the previous handler, else the default: the app ends).
  if var old = moveraOldActions[sig] {
    sigaction(sig, &old, nil)
  } else {
    signal(sig, SIG_DFL)
  }
  raise(sig)
}

enum MoveraCrashCatcher {
  static func install() {
    let fm = FileManager.default
    guard let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let file = dir.appendingPathComponent("movera_native_crash.json")
    moveraCrashPath = Array(file.path.utf8CString)
    writeDevice(dir.appendingPathComponent("movera_device.json"))
    moveraOldExceptionHandler = NSGetUncaughtExceptionHandler()
    NSSetUncaughtExceptionHandler { exception in
      let body: [String: String] = [
        "name": exception.name.rawValue,
        "reason": exception.reason ?? "",
        "stack": exception.callStackSymbols.prefix(80).joined(separator: "\n"),
      ]
      if let data = try? JSONSerialization.data(withJSONObject: body) {
        let path = moveraCrashPath.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
      }
      moveraOldExceptionHandler?(exception)
    }
    let names: [(Int32, String)] = [(SIGABRT, "SIGABRT"), (SIGSEGV, "SIGSEGV"), (SIGBUS, "SIGBUS"), (SIGILL, "SIGILL"), (SIGFPE, "SIGFPE"), (SIGTRAP, "SIGTRAP")]
    for (sig, name) in names {
      moveraSignalBodies[sig] = Array("{\"name\":\"\(name)\",\"reason\":\"signal \(sig)\",\"stack\":\"\"}".utf8CString)
      var action = sigaction()
      action.__sigaction_u.__sa_handler = moveraSignalHandler
      sigemptyset(&action.sa_mask)
      var old = sigaction()
      if sigaction(sig, &action, &old) == 0 { moveraOldActions[sig] = old }
    }
  }

  private static func writeDevice(_ url: URL) {
    var info = utsname()
    uname(&info)
    let model = withUnsafePointer(to: &info.machine) {
      $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { String(cString: $0) }
    }
    let body = ["model": model, "os": "iOS \(UIDevice.current.systemVersion)"]
    if let data = try? JSONSerialization.data(withJSONObject: body) { try? data.write(to: url, options: .atomic) }
  }
}

// Owner 2026-12-07 (PROTOTYPE): the real UITabBar (system Liquid Glass on
// iOS 26+) inside a Flutter platform view. Dart: lib/features/home/
// presentation/widgets/native_glass_tab_bar.dart. Channel "movera/glass_tab_bar"
// answers isSupported; each view has "movera/glass_tab_bar_<id>": Dart sends
// "select" (index), the view sends "tap" (index). The bar never changes the
// selection itself: Dart owns it (Schedule opens a flow and does not select).
final class MoveraGlassTabBarFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  static func register(_ registrar: FlutterPluginRegistrar) {
    let support = FlutterMethodChannel(name: "movera/glass_tab_bar", binaryMessenger: registrar.messenger())
    support.setMethodCallHandler { call, result in
      guard call.method == "isSupported" else { return result(FlutterMethodNotImplemented) }
      if #available(iOS 26.0, *) { result(true) } else { result(false) }
    }
    registrar.register(MoveraGlassTabBarFactory(messenger: registrar.messenger()), withId: "movera/glass_tab_bar")
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    MoveraGlassTabBarView(frame: frame, viewId: viewId, args: args as? [String: Any] ?? [:], messenger: messenger)
  }
}

/// Calls back after its own layout, so the capsule inside it is measured
/// once Apple has placed it (it can settle after the bar's frame).
final class MoveraTabBar: UITabBar {
  var onLayout: (() -> Void)?
  override func layoutSubviews() {
    super.layoutSubviews()
    onLayout?()
  }
}

final class MoveraLayoutView: UIView {
  var onLayout: (() -> Void)?
  weak var touchView: UIView?
  override func layoutSubviews() {
    super.layoutSubviews()
    onLayout?()
  }
  // Text size or other trait changes: measure again.
  override func traitCollectionDidChange(_ previous: UITraitCollection?) {
    super.traitCollectionDidChange(previous)
    setNeedsLayout()
  }
  // Only the bar takes touches; the clear space around it does not.
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard let bar = touchView, bar.frame.contains(point) else { return nil }
    return super.hitTest(point, with: event)
  }
}

final class MoveraGlassTabBarView: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let container: UIView
  private let bar = MoveraTabBar()
  private let channel: FlutterMethodChannel

  /// Same as NativeGlassTabBar.margin in Dart.
  static let margin: CGFloat = 12

  init(frame: CGRect, viewId: Int64, args: [String: Any], messenger: FlutterBinaryMessenger) {
    container = MoveraLayoutView(frame: frame)
    container.backgroundColor = .clear
    channel = FlutterMethodChannel(name: "movera/glass_tab_bar_\(viewId)", binaryMessenger: messenger)
    super.init()

    let labels = args["labels"] as? [String] ?? []
    let icons = args["icons"] as? [FlutterStandardTypedData] ?? []
    let template = args["template"] as? [Bool] ?? []
    var items: [UITabBarItem] = []
    for (i, label) in labels.enumerated() {
      var image: UIImage?
      if i < icons.count, let img = UIImage(data: icons[i].data, scale: 3) {
        let tinted = i < template.count ? template[i] : true
        image = img.withRenderingMode(tinted ? .alwaysTemplate : .alwaysOriginal)
      }
      let item = UITabBarItem(title: label, image: image, tag: i)
      item.accessibilityLabel = label
      items.append(item)
    }
    bar.items = items
    let selected = args["selected"] as? Int ?? 0
    if selected >= 0 && selected < items.count { bar.selectedItem = items[selected] }
    if let ink = args["selectedInk"] as? Int { bar.tintColor = Self.color(ink) }
    if let ink = args["unselectedInk"] as? Int { bar.unselectedItemTintColor = Self.color(ink) }
    // Default UITabBarAppearance keeps the system material: on iOS 26 this
    // is Liquid Glass, so no background is set here. APPLEBAR step 1: no
    // shadow (the hairline above the bar and any layer shadow); the glass
    // material itself is left as Apple draws it.
    // Fable: setting standardAppearance may switch the glass off, so only
    // the layer shadows are cleared; Apple's own glass is left as drawn.
    bar.layer.shadowOpacity = 0
    container.layer.shadowOpacity = 0
    bar.delegate = self
    bar.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(bar)
    NSLayoutConstraint.activate([
      // Dart's view = the bar + 12 pt clear space above and at the sides
      // (bubble room); the bar is pinned to the bottom centre.
      bar.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Self.margin),
      bar.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Self.margin),
      bar.bottomAnchor.constraint(equalTo: container.bottomAnchor),
      // Phone result on aec44d85: a forced height crushed Apple's layout.
      // Only the bottom and sides are tied; the height is Apple's own and
      // is reported to Dart ("measured"), which sizes the view to it.
    ])

    (container as? MoveraLayoutView)?.onLayout = { [weak self] in self?.reportSize() }
    (container as? MoveraLayoutView)?.touchView = bar
    bar.onLayout = { [weak self] in self?.reportSize() }

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      if call.method == "measure" {
        // Dart asks right after creation (a push before it listened is lost).
        self.container.layoutIfNeeded()
        result(self.barSize())
      } else if call.method == "select", let i = call.arguments as? Int,
         let items = self.bar.items, i >= 0, i < items.count {
        self.bar.selectedItem = items[i]
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func view() -> UIView { container }

  /// The bar's REAL frame after layout (Fable C: not sizeThatFits, which
  /// can add the safe area). Logs Apple's capsule against the frame (D).
  /// Apple's visible capsule (the glass platter) inside the bar, found by
  /// class name for logging/measuring only (no private API is called).
  /// Fable: the first "Platter" found was the 42 pt selection bubble, so
  /// any candidate narrower than half the bar is rejected.
  private func platter(in v: UIView) -> UIView? {
    let minWidth = bar.bounds.width / 2
    for sub in v.subviews {
      if String(describing: type(of: sub)).contains("Platter"),
         sub.convert(sub.bounds, to: bar).width >= minWidth { return sub }
      if let found = platter(in: sub) { return found }
    }
    return nil
  }

  /// The glass is measured once per bar size and text size and kept;
  /// re-layouts with the same frame (bubble moves) change nothing.
  private var measuredKey: String = ""
  private var measured: [String: Double]?

  /// The bar's REAL frame after layout (not sizeThatFits) plus the capsule
  /// inside it: Apple's bar may keep room under the capsule (83 = 49 + a
  /// 34 pt inset), so Dart lines up the CAPSULE with the old bottom line.
  private func barSize() -> [String: Double]? {
    let size = bar.frame.size
    guard size.width > 0, size.height > 0 else { return nil }
    let key = "\(size.width)x\(size.height) \(bar.traitCollection.preferredContentSizeCategory.rawValue)"
    if key == measuredKey, let m = measured { return m }
    var out: [String: Double] = ["width": Double(size.width), "height": Double(size.height)]
    if let p = platter(in: bar) {
      let r = p.convert(p.bounds, to: bar)
      if r.height > 0, r.width > 0 {
        out["capsuleTop"] = Double(r.minY)
        out["capsuleHeight"] = Double(r.height)
        out["capsuleWidth"] = Double(r.width)
      }
    }
    measuredKey = key
    measured = out
    return out
  }

  private var reportedSize: [String: Double] = [:]

  private func reportSize() {
    let frame = bar.frame
    guard frame.width > 0, frame.height > 0, let size = barSize(), size != reportedSize else { return }
    reportedSize = size
    let fits = bar.sizeThatFits(CGSize(width: frame.width, height: CGFloat.greatestFiniteMagnitude))
    let p = platter(in: bar)
    let inWindow = p.map { NSCoder.string(for: $0.convert($0.bounds, to: nil)) } ?? "none"
    let window = container.window.map { NSCoder.string(for: $0.bounds) } ?? "none"
    // Every bar subview two levels deep, in window coordinates.
    var tree: [String] = []
    for a in bar.subviews {
      tree.append("\(type(of: a)) \(NSCoder.string(for: a.convert(a.bounds, to: nil)))")
      for b in a.subviews {
        tree.append("  \(type(of: b)) \(NSCoder.string(for: b.convert(b.bounds, to: nil)))")
      }
    }
    if let p, let w = container.window {
      let g = p.convert(p.bounds, to: nil)
      NSLog("APPLEBAR glass left=%.2f top=%.2f width=%.2f height=%.2f bottomGap=%.2f (window %.0fx%.0f)",
            g.minX, g.minY, g.width, g.height, w.bounds.height - g.maxY, w.bounds.width, w.bounds.height)
    } else {
      NSLog("APPLEBAR glass view NOT found: the whole bar frame is used")
    }
    NSLog("APPLEBAR tree bar(window)=%@ container(window)=%@ | %@",
          NSCoder.string(for: bar.convert(bar.bounds, to: nil)),
          NSCoder.string(for: container.convert(container.bounds, to: nil)),
          tree.joined(separator: " | "))
    NSLog("APPLEBAR bar.frame=%@ intrinsic=%@ sizeThatFits=%@ view=%@ safeArea=%@ capsule(bar)=%@ capsule(window)=%@ window=%@",
          NSCoder.string(for: frame), NSCoder.string(for: bar.intrinsicContentSize),
          NSCoder.string(for: fits), NSCoder.string(for: container.bounds),
          NSCoder.string(for: container.safeAreaInsets),
          p.map { NSCoder.string(for: $0.convert($0.bounds, to: bar)) } ?? "none",
          inWindow, window)
    channel.invokeMethod("measured", arguments: size)
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    channel.invokeMethod("tap", arguments: item.tag)
  }

  private static func color(_ argb: Int) -> UIColor {
    let v = UInt32(truncatingIfNeeded: argb)
    return UIColor(
      red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
      blue: CGFloat(v & 0xFF) / 255, alpha: CGFloat((v >> 24) & 0xFF) / 255)
  }
}
