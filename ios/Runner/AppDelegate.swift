// SPIKE (never merge): keyboard accessory spike (MoveraSpikeKb, DEBUG only).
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
    #if DEBUG
    // SPIKE (never merge)
    MoveraSpikeKb.install()
    if let registrar = self.registrar(forPlugin: "MoveraSpikeKb") {
      MoveraSpikeKb.register(registrar.messenger())
    }
    #endif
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

/// APPLEBAR 1.1: a plain container that only reports when UIKit laid it
/// out (frame or text-size change). Nothing about the layout changes.
final class MoveraGlassTabBarContainer: UIView {
  var onLayout: (() -> Void)?

  override func layoutSubviews() {
    super.layoutSubviews()
    onLayout?()
  }
}

final class MoveraGlassTabBarView: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let container: MoveraGlassTabBarContainer
  private let bar = UITabBar()
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewId: Int64, args: [String: Any], messenger: FlutterBinaryMessenger) {
    container = MoveraGlassTabBarContainer(frame: frame)
    container.backgroundColor = .clear
    channel = FlutterMethodChannel(name: "movera/glass_tab_bar_\(viewId)", binaryMessenger: messenger)
    super.init()

    applyItems(args)
    let selected = args["selected"] as? Int ?? 0
    if let items = bar.items, selected >= 0 && selected < items.count { bar.selectedItem = items[selected] }
    // Default UITabBarAppearance keeps the system material: on iOS 26 this
    // is Liquid Glass, so no background is set here.
    bar.delegate = self
    bar.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(bar)
    NSLayoutConstraint.activate([
      bar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      bar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      bar.bottomAnchor.constraint(equalTo: container.bottomAnchor),
    ])

    container.onLayout = { [weak self] in
      DispatchQueue.main.async { self?.pushMeasure() }
    }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      if call.method == "select", let i = call.arguments as? Int,
         let items = self.bar.items, i >= 0, i < items.count {
        self.bar.selectedItem = items[i]
        result(nil)
      } else if call.method == "measure" {
        result(self.measure())
      } else if call.method == "items", let a = call.arguments as? [String: Any] {
        self.applyItems(a)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func view() -> UIView { container }

  /// The tab items (labels, normal + selected pictures, inks). Called at
  /// creation and again when Dart re-sends them ("items": a new language).
  /// UITabBarItem(title:image:selectedImage:) is public API: UIKit itself
  /// switches to the selected picture for the tab under the bubble.
  private func applyItems(_ args: [String: Any]) {
    let labels = args["labels"] as? [String] ?? []
    let icons = args["icons"] as? [FlutterStandardTypedData] ?? []
    let template = args["template"] as? [Bool] ?? []
    let selectedIcons = args["selectedIcons"] as? [FlutterStandardTypedData] ?? []
    let selectedTemplate = args["selectedTemplate"] as? [Bool] ?? []
    let scale = CGFloat(args["iconScale"] as? Double ?? 3)
    var items: [UITabBarItem] = []
    for (i, label) in labels.enumerated() {
      var image: UIImage?
      if i < icons.count, let img = UIImage(data: icons[i].data, scale: scale) {
        let tinted = i < template.count ? template[i] : true
        image = img.withRenderingMode(tinted ? .alwaysTemplate : .alwaysOriginal)
      }
      var selectedImage: UIImage?
      if i < selectedIcons.count, let img = UIImage(data: selectedIcons[i].data, scale: scale) {
        // C5 v2 selected pictures are several colours (blue fill, dark
        // lines): baked, so locked to light.
        let tinted = i < selectedTemplate.count ? selectedTemplate[i] : false
        selectedImage = img.withRenderingMode(tinted ? .alwaysTemplate : .alwaysOriginal)
      }
      let item = UITabBarItem(title: label, image: image, selectedImage: selectedImage)
      item.tag = i
      item.accessibilityLabel = label
      items.append(item)
    }
    let previous = bar.selectedItem?.tag
    bar.items = items
    if let p = previous, p >= 0, p < items.count { bar.selectedItem = items[p] }
    if args["selectedInkSystemBlue"] as? Bool == true {
      bar.tintColor = .systemBlue
    } else if let ink = args["selectedInk"] as? Int {
      bar.tintColor = Self.color(ink)
    }
    if let ink = args["unselectedInk"] as? Int { bar.unselectedItemTintColor = Self.color(ink) }
  }

  private var lastMeasure: [String: Double] = [:]

  /// APPLEBAR 1.1 (read-only): the bar frame, the glass rect and the view
  /// rect in window coordinates, plus the window height. The glass is the
  /// first "Platter" view at least half as wide as the bar (the 42 pt
  /// selection bubble is narrower and is rejected); with none found, the
  /// whole bar frame is used and that is logged. Nothing is changed.
  private func measure() -> [String: Double]? {
    guard let window = container.window else { return nil }
    let barRect = bar.convert(bar.bounds, to: window)
    let viewRect = container.convert(container.bounds, to: window)
    var glass: CGRect?
    func find(_ v: UIView) {
      if glass != nil { return }
      let name = NSStringFromClass(type(of: v))
      if name.contains("Platter"), v.bounds.width >= bar.bounds.width / 2 {
        glass = v.convert(v.bounds, to: window)
        return
      }
      for sub in v.subviews { find(sub) }
    }
    find(bar)
    // No glass view found: the whole bar frame is used ("glassFound": 0;
    // Dart logs it through the app logger).
    let g = glass ?? barRect
    let m: [String: Double] = [
      "windowHeight": Double(window.bounds.height),
      "barX": Double(barRect.minX), "barY": Double(barRect.minY),
      "barW": Double(barRect.width), "barH": Double(barRect.height),
      "glassX": Double(g.minX), "glassY": Double(g.minY),
      "glassW": Double(g.width), "glassH": Double(g.height),
      "viewX": Double(viewRect.minX), "viewY": Double(viewRect.minY),
      "viewW": Double(viewRect.width), "viewH": Double(viewRect.height),
      "glassFound": glass == nil ? 0 : 1,
    ]
    return m
  }

  /// Pushes a new measure when UIKit lays the bar out differently.
  private func pushMeasure() {
    guard let m = measure(), m != lastMeasure else { return }
    lastMeasure = m
    channel.invokeMethod("measured", arguments: m)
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

#if DEBUG
// SPIKE (never merge): a native inputAccessoryView on FlutterTextInputView,
// shown only while Plan your ride is open. Variants A/B/C. No crash path:
// a missing class or method only logs.
enum MoveraSpikeKb {
  static var planRide = false
  static var variant = "A"
  static var originalIMP: IMP?
  static var cached: [String: UIView] = [:]

  static func install() {
    guard let cls = NSClassFromString("FlutterTextInputView") else {
      NSLog("SPIKE_KB FlutterTextInputView not found: nothing done")
      return
    }
    let sel = #selector(getter: UIResponder.inputAccessoryView)
    var count: UInt32 = 0
    var own: Method?
    if let list = class_copyMethodList(cls, &count) {
      for i in 0..<Int(count) where method_getName(list[i]) == sel { own = list[i] }
      free(list)
    }
    NSLog("SPIKE_KB FlutterTextInputView own inputAccessoryView method: %@", own == nil ? "NO" : "YES")
    let block: @convention(block) (AnyObject) -> UIView? = { obj in
      if planRide { return accessory() }
      if let imp = originalIMP {
        typealias Fn = @convention(c) (AnyObject, Selector) -> UIView?
        return unsafeBitCast(imp, to: Fn.self)(obj, sel)
      }
      return nil
    }
    let imp = imp_implementationWithBlock(block)
    if let m = own {
      originalIMP = method_setImplementation(m, imp)
      NSLog("SPIKE_KB swapped existing inputAccessoryView")
    } else {
      let ok = class_addMethod(cls, sel, imp, "@@:")
      NSLog("SPIKE_KB class_addMethod inputAccessoryView: %@", ok ? "added" : "failed")
    }
  }

  static func register(_ messenger: FlutterBinaryMessenger) {
    let ch = FlutterMethodChannel(name: "movera/spike_kb", binaryMessenger: messenger)
    ch.setMethodCallHandler { call, result in
      guard call.method == "planRide", let a = call.arguments as? [String: Any] else {
        return result(FlutterMethodNotImplemented)
      }
      planRide = a["on"] as? Bool ?? false
      variant = a["variant"] as? String ?? "A"
      NSLog("SPIKE_KB planRide=%@ variant=%@", planRide ? "on" : "off", variant)
      reload()
      // The field may take focus after this call: reload again shortly.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { reload() }
      result(nil)
    }
  }

  static func reload() {
    func find(_ v: UIView) -> UIView? {
      if v.isFirstResponder { return v }
      for s in v.subviews { if let f = find(s) { return f } }
      return nil
    }
    for scene in UIApplication.shared.connectedScenes {
      for w in (scene as? UIWindowScene)?.windows ?? [] {
        if let fr = find(w) {
          NSLog("SPIKE_KB reloadInputViews on %@", NSStringFromClass(type(of: fr)))
          fr.reloadInputViews()
        }
      }
    }
  }

  static func accessory() -> UIView {
    if let v = cached[variant] { return v }
    let frame = CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 40)
    let v: UIView
    switch variant {
    case "A":
      v = UIInputView(frame: frame, inputViewStyle: .keyboard)
    case "C":
      v = UIView(frame: frame)
      v.backgroundColor = UIColor(red: 0xDA / 255.0, green: 0xDC / 255.0, blue: 0xE0 / 255.0, alpha: 1)
    default:
      v = UIView(frame: frame)
      v.backgroundColor = .clear
    }
    v.autoresizingMask = [.flexibleWidth]
    let pin = UIImageView(image: UIImage(systemName: "mappin.and.ellipse"))
    pin.tintColor = .black
    let label = UILabel()
    label.text = "Choose on map"
    label.font = .systemFont(ofSize: 15, weight: .medium)
    label.textColor = .black
    let row = UIStackView(arrangedSubviews: [pin, label])
    row.spacing = 10
    row.alignment = .center
    row.translatesAutoresizingMaskIntoConstraints = false
    v.addSubview(row)
    NSLayoutConstraint.activate([
      row.centerXAnchor.constraint(equalTo: v.centerXAnchor),
      row.centerYAnchor.constraint(equalTo: v.centerYAnchor),
    ])
    cached[variant] = v
    return v
  }
}
#endif
