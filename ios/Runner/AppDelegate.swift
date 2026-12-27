import Flutter
import UIKit
import UniformTypeIdentifiers
import Foundation // 添加此行

@main
@objc class AppDelegate: FlutterAppDelegate, UIDocumentPickerDelegate, FlutterImplicitEngineDelegate {
  var flutterResult: FlutterResult?
  var directoryPath: URL!
  private var flutterRegistrar: FlutterPluginRegistrar?
  private var flutterViewController: FlutterViewController? {
    // The implicit engine attaches its controller after initialization.
    flutterRegistrar?.viewController as? FlutterViewController
  }

  // 定义插件通道名称
  private var directoryPicker: DirectoryPicker?
  // Scene delegates are held weakly by the engine.
  private let appShortcuts = AppShortcutBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let messenger = engineBridge.applicationRegistrar.messenger()
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    NativeTabBarFactory.register(with: engineBridge.pluginRegistry.registrar(forPlugin: "VeneraNativeTabBar"), messenger: messenger)
    if #available(iOS 26.0, *) {
      engineBridge.pluginRegistry.registrar(forPlugin: "VeneraGlass")?.register(
        GlassControlFactory(messenger), withId: "venera/glass")
    }
    ReadingWidgetBridge.register(messenger: messenger)
    flutterRegistrar = engineBridge.pluginRegistry
      .registrar(forPlugin: "VeneraAppDelegate")
    FlutterEventChannel(
      name: "venera/notification_route",
      binaryMessenger: messenger
    ).setStreamHandler(appShortcuts)
    flutterRegistrar?.addSceneDelegate(appShortcuts)

    let methodChannel = FlutterMethodChannel(
      name: "venera/method_channel",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    methodChannel.setMethodCallHandler { (call, result) in
      if call.method == "registerFont",let data=call.arguments as? [String:Any],let path=data["path"] as? String {
        do{result(try VeneraTypeface.register(path))}catch{result(FlutterError(code:"font",message:error.localizedDescription,details:nil))}
      } else if call.method == "setTypeface",let data=call.arguments as? [String:Any] {
        VeneraTypeface.update(data)
        if let view=self.flutterViewController?.view {VeneraTypeface.apply(view)}
        result(nil)
      } else if call.method == "supportsGlass" {
        if #available(iOS 26.0, *) { result(true) } else { result(false) }
      } else if call.method == "confirmAction", #available(iOS 26.0, *) {
        guard let parent = self.flutterViewController, parent.presentedViewController == nil,
              parent.viewIfLoaded?.window != nil, let data = call.arguments as? [String:Any] else {
          result(FlutterError(code:"presentation",message:nil,details:nil)); return
        }
        let alert = UIAlertController(title:data["title"] as? String, message:data["body"] as? String, preferredStyle:.alert)
        alert.overrideUserInterfaceStyle = data["dark"] as? Bool == true ? .dark : .light
        alert.addAction(UIAlertAction(title:data["cancel"] as? String,style:.cancel) { _ in result(false) })
        let style: UIAlertAction.Style = data["destructive"] as? Bool == true ? .destructive : .default
        alert.addAction(UIAlertAction(title:data["ok"] as? String,style:style) { _ in result(true) })
        parent.present(alert,animated:true)
      } else if call.method == "glassForm", #available(iOS 26.0, *) {
        guard let parent = self.flutterViewController, parent.presentedViewController == nil,
              parent.viewIfLoaded?.window != nil, let data = call.arguments as? [String: Any] else {
          result(FlutterError(code: "presentation", message: "A native panel is already open", details: nil)); return
        }
        GlassFormHost.show(data, on: parent, result: result)
      } else if call.method == "glassChoice", #available(iOS 26.0, *) {
        guard let parent = self.flutterViewController, parent.presentedViewController == nil,
              parent.viewIfLoaded?.window != nil, let data = call.arguments as? [String: Any] else {
          result(FlutterError(code: "presentation", message: "A native panel is already open", details: nil)); return
        }
        GlassChoiceHost.show(data, on: parent, result: result)
      } else if call.method == "glassTagFilter", #available(iOS 26.0, *) {
        guard let parent = self.flutterViewController, parent.presentedViewController == nil,
              parent.viewIfLoaded?.window != nil, let data = call.arguments as? [String: Any] else {
          result(FlutterError(code: "presentation", message: "A native panel is already open", details: nil)); return
        }
        GlassTagFilterHost.show(data, on: parent, result: result)
      } else if call.method == "glassSheet", #available(iOS 26.0, *) {
        guard let presenter = self.flutterViewController, presenter.presentedViewController == nil,
              let args = call.arguments as? [String: Any], presenter.viewIfLoaded?.window != nil else {
          result(FlutterError(code: "presentation", message: nil, details: nil)); return
        }
        GlassSheetHost.show(args, on: presenter, result: result)
      } else if call.method == "getProxy" {
        if let proxySettings = CFNetworkCopySystemProxySettings()?.takeUnretainedValue() as NSDictionary?,
          let dict = proxySettings.object(forKey: kCFNetworkProxiesHTTPProxy) as? NSDictionary,
          let host = dict.object(forKey: kCFNetworkProxiesHTTPProxy) as? String,
          let port = dict.object(forKey: kCFNetworkProxiesHTTPPort) as? Int {
          let proxyConfig = "\(host):\(port)"
          result(proxyConfig)
        } else {
          result("")
        }
      } else if call.method == "setScreenOn" {
        if let arguments = call.arguments as? Bool {
          let screenOn = arguments
          UIApplication.shared.isIdleTimerDisabled = screenOn
        }
        result(nil)
      } else if call.method == "getDirectoryPath" {
        self.flutterResult = result
        self.getDirectoryPath()
      } else if call.method == "stopAccessingSecurityScopedResource" {
        self.directoryPath?.stopAccessingSecurityScopedResource()
        self.directoryPath = nil
        result(nil)
      } else if call.method == "selectDirectory" {
        self.directoryPicker = DirectoryPicker()
        self.directoryPicker?.selectDirectory(
          result: result,
          presenter: self.flutterViewController
        )
      } else if call.method == "supportsAlternateIcons" {
        result(UIApplication.shared.supportsAlternateIcons)
      } else if call.method == "setLauncherIcon" {
        // Alias name from CFBundleAlternateIcons, or nil/empty to restore the
        // primary icon. iOS shows its own "icon changed" alert; we deliberately
        // do not suppress it, since that requires a private selector.
        let args = call.arguments as? [String: Any]
        let alias = args?["alias"] as? String
        self.setAlternateIcon(alias?.isEmpty == false ? alias : nil, result: result)
      } else if call.method == "setAppShortcuts" {
        result(self.appShortcuts.publish(call.arguments))
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

  }

  /// Swap the home-screen launcher icon to an alternate declared in
  /// CFBundleAlternateIcons. Reports false (not an error) when the device
  /// refuses, matching the Android handler's boolean contract.
  private func setAlternateIcon(_ alias: String?, result: @escaping FlutterResult) {
    guard UIApplication.shared.supportsAlternateIcons else {
      result(false)
      return
    }
    UIApplication.shared.setAlternateIconName(alias) { error in
      // setAlternateIconName may call back off the main thread.
      DispatchQueue.main.async {
        if let error = error {
          NSLog("Venera: set launcher icon failed: \(error.localizedDescription)")
          result(false)
        } else {
          result(true)
        }
      }
    }
  }

  func getDirectoryPath() {
    guard let presenter = flutterViewController else {
      flutterResult?(nil)
      flutterResult = nil
      return
    }

    let documentPicker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder], asCopy: false)
    documentPicker.delegate = self
    documentPicker.allowsMultipleSelection = false
    documentPicker.directoryURL = nil
    documentPicker.modalPresentationStyle = .formSheet

    presenter.present(documentPicker, animated: true, completion: nil)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    self.directoryPath = urls.first
    if self.directoryPath == nil {
      flutterResult?(nil)
      return
    }

    let success = self.directoryPath.startAccessingSecurityScopedResource()

    if success {
      flutterResult?(self.directoryPath.path)
    } else {
      flutterResult?(nil)
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    flutterResult?(nil)
  }
}

/// UIKit-backed home navigation bar. Flutter embeds this view as a platform
/// view and only owns the selected page state; the pixels are produced by
/// Apple's UITabBar.
final class NativeTabBarFactory: NSObject, FlutterPlatformViewFactory {
  private static let viewType = "venera/native_tab_bar"
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  static func register(
    with registrar: FlutterPluginRegistrar?,
    messenger: FlutterBinaryMessenger
  ) {
    guard let registrar else { return }
    registrar.register(
      NativeTabBarFactory(messenger: messenger),
      withId: viewType
    )
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    if #available(iOS 26.0, *) {
      return SystemNativeTabBarView(frame: frame, viewIdentifier: viewId,
        arguments: args, messenger: messenger)
    }
    return NativeTabBarView(
      frame: frame,
      viewIdentifier: viewId,
      arguments: args,
      messenger: messenger
    )
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

/// iOS 26+ only. No appearance/blur/corner overrides: UIKit owns Liquid Glass.
@available(iOS 26.0, *)
final class SystemNativeTabBarContainer: UIView, UITabBarControllerDelegate {
  let controller = UITabBarController()
  var onSelect: ((Int) -> Void)?

  init(frame: CGRect, items: [UITabBarItem], selected: Int) {
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    controller.delegate = self
    controller.mode = .tabBar
    controller.viewControllers = items.map { item in
      let page = UIViewController()
      page.view.backgroundColor = .clear
      page.view.isUserInteractionEnabled = false
      page.tabBarItem = item
      return page
    }
    controller.view.backgroundColor = .clear
    controller.view.isOpaque = false
    controller.view.frame = bounds
    controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    setSelected(selected)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func setSelected(_ index: Int) {
    guard let pages = controller.viewControllers, pages.indices.contains(index) else { return }
    if controller.selectedIndex != index { controller.selectedIndex = index }
  }

  func setDark(_ dark: Bool) {
    let style: UIUserInterfaceStyle = dark ? .dark : .light
    overrideUserInterfaceStyle = style
    controller.overrideUserInterfaceStyle = style
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil {
      detach()
      return
    }
    var responder: UIResponder? = next
    while let node = responder {
      if let parent = node as? UIViewController, parent !== controller {
        if controller.parent !== parent {
          detach()
          parent.addChild(controller)
          controller.view.frame = bounds
          addSubview(controller.view)
          controller.didMove(toParent: parent)
        }
        break
      }
      responder = node.next
    }
    controller.view.frame = bounds
    controller.view.setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    controller.view.frame = bounds
  }

  func detach() {
    guard controller.parent != nil else { return }
    controller.willMove(toParent: nil)
    controller.view.removeFromSuperview()
    controller.removeFromParent()
  }

  func tabBarController(_ tabBarController: UITabBarController,
      didSelect viewController: UIViewController) {
    guard let index = tabBarController.viewControllers?.firstIndex(where: { $0 === viewController }) else { return }
    onSelect?(index)
  }
}

@available(iOS 26.0, *)
final class SystemNativeTabBarView: NSObject, FlutterPlatformView {
  private let container: SystemNativeTabBarContainer
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewIdentifier: Int64, arguments: Any?, messenger: FlutterBinaryMessenger) {
    let args = arguments as? [String: Any]
    container = SystemNativeTabBarContainer(frame: frame,
      items: NativeTabBarView.items(from: arguments), selected: args?["selectedIndex"] as? Int ?? 0)
    if let dark = args?["dark"] as? Bool {
      container.setDark(dark)
    }
    channel = FlutterMethodChannel(name: "venera/native_tab_bar/\(viewIdentifier)", binaryMessenger: messenger)
    super.init()
    container.onSelect = { [weak self] index in
      self?.channel.invokeMethod("onTabSelected", arguments: index)
    }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      DispatchQueue.main.async {
        switch call.method {
        case "getPresentation": result("system")
        case "setSelectedIndex":
          self.container.setSelected(call.arguments as? Int ?? 0)
          result(nil)
        case "setDark":
          self.container.setDark(call.arguments as? Bool == true)
          result(nil)
        default: result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { container }
}

final class NativeTabBarView: NSObject, FlutterPlatformView, UITabBarDelegate {
  private static let symbols = [
    // Use SF Symbols with distinct silhouettes. In particular, avoid the
    // generic square glyphs that made the tab bar look like four tiles.
    "house", "house.fill",
    "books.vertical", "books.vertical.fill",
    "person.2", "person.2.fill",
    "rectangle.grid.2x2", "rectangle.grid.2x2.fill",
  ]

  private let container: UIView
  private let tabBar: UITabBar
  private let channel: FlutterMethodChannel

  init(
    frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?,
    messenger: FlutterBinaryMessenger
  ) {
    container = UIView(frame: frame)
    tabBar = UITabBar(frame: CGRect(
      x: 0,
      y: 0,
      width: frame.width,
      height: 64
    ))
    channel = FlutterMethodChannel(
      name: "venera/native_tab_bar/\(viewId)",
      binaryMessenger: messenger
    )
    super.init()

    container.backgroundColor = .clear
    container.isOpaque = false
    tabBar.delegate = self
    tabBar.isTranslucent = true
    tabBar.isOpaque = false
    // The Flutter platform view includes the home indicator inset. Let the
    // UIKit bar fill that whole frame so the inset cannot reveal a black
    // rectangle underneath the material.
    tabBar.frame = container.bounds
    tabBar.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    tabBar.items = Self.items(from: args)
    tabBar.selectedItem = tabBar.items?.first(where: {
      $0.tag == ((args as? [String: Any])?["selectedIndex"] as? Int ?? 0)
    })
    container.addSubview(tabBar)

    // Apply an explicit transparent appearance on BOTH paths. A standalone
    // UITabBar is not hosted by UITabBarController, so iOS 26 does not promise
    // to supply its floating Liquid Glass shell. Its default appearance can
    // instead paint an opaque rectangular background over Flutter.
    // The shared Flutter backdrop samples the actual page texture below us.
    let appearance = UITabBarAppearance()
    appearance.configureWithTransparentBackground()
    appearance.backgroundEffect = nil
    appearance.backgroundColor = .clear
    appearance.shadowColor = .clear
    tabBar.standardAppearance = appearance
    tabBar.scrollEdgeAppearance = appearance
    tabBar.backgroundColor = .clear
    tabBar.layer.cornerRadius = 28
    tabBar.layer.cornerCurve = .continuous
    tabBar.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
    tabBar.clipsToBounds = true
    tabBar.tintColor = .systemBlue
    tabBar.unselectedItemTintColor = .secondaryLabel

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      DispatchQueue.main.async {
        switch call.method {
        case "getPresentation":
          result("legacy")
        case "setSelectedIndex":
          let index = call.arguments as? Int ?? 0
          self.tabBar.selectedItem = self.tabBar.items?.first(where: {
            $0.tag == index
          })
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  static func items(from args: Any?) -> [UITabBarItem] {
    let labels = (args as? [String: Any])?["labels"] as? [String] ?? []
    return labels.enumerated().map { index, label in
      let symbolIndex = min(index * 2, symbols.count - 2)
      return UITabBarItem(
        title: label,
        image: UIImage(systemName: symbols[symbolIndex]),
        selectedImage: UIImage(systemName: symbols[symbolIndex + 1])
      )
    }.enumerated().map { index, item in
      item.tag = index
      return item
    }
  }

  func view() -> UIView {
    container
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    guard let index = tabBar.items?.firstIndex(where: { $0 === item }) else {
      return
    }
    channel.invokeMethod("onTabSelected", arguments: index)
  }
}

/// Home-screen quick actions. A tap is sent to Dart as a route, the same way
/// Android and HarmonyOS deliver notification and shortcut taps.
final class AppShortcutBridge: NSObject, FlutterStreamHandler, FlutterSceneLifeCycleDelegate {
  private static let symbols = [
    "favorites": "star",
    "follow_updates": "bell.badge",
    "history": "clock.arrow.circlepath",
    "search": "magnifyingglass",
  ]
  private var sink: FlutterEventSink?
  // A cold-start tap arrives before Dart listens.
  private var pending: String?

  /// Arguments are `{route, label}` maps in display order.
  func publish(_ arguments: Any?) -> Bool {
    guard let items = arguments as? [[String: Any]] else { return false }
    UIApplication.shared.shortcutItems = items.compactMap { item in
      guard let route = item["route"] as? String,
        let symbol = Self.symbols[route],
        let label = item["label"] as? String, !label.isEmpty
      else { return nil }
      return UIApplicationShortcutItem(
        type: route,
        localizedTitle: label,
        localizedSubtitle: nil,
        icon: UIApplicationShortcutIcon(systemImageName: symbol),
        userInfo: nil
      )
    }
    return true
  }

  private func deliver(_ item: UIApplicationShortcutItem) -> Bool {
    guard Self.symbols[item.type] != nil else { return false }
    if let sink = sink {
      sink(item.type)
    } else {
      pending = item.type
    }
    return true
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    if let route = pending {
      pending = nil
      events(route)
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    if let item = connectionOptions?.shortcutItem {
      _ = deliver(item)
    }
    // A shortcut launch carries no URL; leave the options to other delegates.
    return false
  }

  @objc(windowScene:performActionForShortcutItem:completionHandler:)
  func windowScene(
    _ windowScene: UIWindowScene,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) -> Bool {
    guard deliver(shortcutItem) else { return false }
    completionHandler(true)
    return true
  }
}
