import Flutter
import UIKit
import SwiftUI

/// All interactive controls own their targets. Decorative surfaces have no hit area.
@available(iOS 26.0, *)
final class GlassControlFactory: NSObject, FlutterPlatformViewFactory {
  let messenger: FlutterBinaryMessenger
  init(_ messenger: FlutterBinaryMessenger) { self.messenger = messenger }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
  func create(withFrame frame: CGRect, viewIdentifier id: Int64, arguments args: Any?) -> FlutterPlatformView {
    let options = args as? [String:Any] ?? [:]
    if options["kind"] as? String == "catalog" {
      return CatalogPlatformView(frame,id,messenger)
    }
    return GlassControl(frame,id,options,messenger)
  }
}

@available(iOS 26.0, *)
private final class GlassControl: NSObject, FlutterPlatformView {
  private let node: UIView
  private let channel: FlutterMethodChannel
  private var hold: UILongPressGestureRecognizer?
  private var options: [String: Any] = [:]
  func view() -> UIView { node }

  init(_ frame: CGRect, _ id: Int64, _ args: [String: Any], _ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "venera/glass/\(id)", binaryMessenger: messenger)
    switch args["kind"] as? String {
    case "strip", "tools": node = ActionStrip(frame:.zero)
    case "segments": node = UISegmentedControl(items: args["labels"] as? [String] ?? [])
    case "slider": node = UISlider()
    default: node = UIButton(type: .system)
    }
    super.init()
    node.frame = frame
    if let button = node as? UIButton {
      button.addTarget(self, action: #selector(tapped), for: .primaryActionTriggered)
      if args["long"] as? Bool == true {
        let gesture = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        gesture.cancelsTouchesInView = true
        button.addGestureRecognizer(gesture)
        hold = gesture
      }
    } else if let slider = node as? UISlider {
      slider.addTarget(self, action: #selector(slid(_:)), for: .valueChanged)
      slider.addTarget(self, action: #selector(ended(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
    } else if let control = node as? UIControl {
      control.addTarget(self, action: #selector(changed), for: .valueChanged)
    }
    apply(args)
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "update", let data = call.arguments as? [String: Any] {
        self?.apply(data)
        result(nil)
      } else { result(FlutterMethodNotImplemented) }
    }
  }
  deinit { channel.setMethodCallHandler(nil) }

  private func apply(_ data: [String: Any]) {
    options = data
    node.overrideUserInterfaceStyle = (data["dark"] as? Bool == true) ? .dark : .light
    let selected = data["index"] as? Int ?? -1
    let enabled = data["enabled"] as? Bool ?? true
    let title = data["title"] as? String ?? ""
    let labels = data["labels"] as? [String] ?? []
    let color = (data["tint"] as? NSNumber).map { n -> UIColor in
      let c = n.uint32Value
      return UIColor(red: CGFloat((c >> 16) & 255)/255, green: CGFloat((c >> 8) & 255)/255,
                     blue: CGFloat(c & 255)/255, alpha: CGFloat(c >> 24)/255)
    }
    (node as? UIControl)?.isEnabled = enabled
    if let strip = node as? ActionStrip {
      strip.configure(data) { [weak self] index in
        self?.channel.invokeMethod("pick",arguments:index)
      }
    } else if let segments = node as? UISegmentedControl {
      if segments.selectedSegmentIndex != selected { segments.selectedSegmentIndex = selected }
    } else if let slider = node as? UISlider {
      slider.semanticContentAttribute = data["reversed"] as? Bool == true ? .forceRightToLeft : .forceLeftToRight
      slider.accessibilityLabel = title
      slider.minimumValue = 0
      slider.maximumValue = Float(data["steps"] as? Int ?? 1)
      if !slider.isTracking { slider.value = Float(selected) }
    } else if let button = node as? UIButton {
      let strong = data["primary"] as? Bool == true
      var config: UIButton.Configuration = strong ? .prominentGlass() : .glass()
      let chapter = data["kind"] as? String == "chapter"
      config.cornerStyle = chapter ? .fixed : .capsule
      if chapter { config.background.cornerRadius = 12 }
      config.title = title.isEmpty ? nil : title
      if chapter {
        config.subtitle = data["subtitle"] as? String
        config.titleAlignment = .center
        config.titleLineBreakMode = .byTruncatingTail
        config.subtitleLineBreakMode = .byTruncatingTail
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
          var output = input
          output.font = UIFont.preferredFont(forTextStyle: .subheadline)
          output.foregroundColor = strong ? UIColor.white : (data["visited"] as? Bool == true ? UIColor.secondaryLabel : UIColor.label)
          return output
        }
        config.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
          var output = input
          output.font = UIFont.preferredFont(forTextStyle: .caption2)
          output.foregroundColor = strong ? UIColor.white : UIColor.secondaryLabel
          return output
        }
        config.titlePadding = 3
      }
      if let symbol = data["symbol"] as? String, !symbol.isEmpty {
        config.image = UIImage(systemName: symbol)
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        config.imagePadding = title.isEmpty ? 0 : 6
      }
      if let png = data["iconPng"] as? FlutterStandardTypedData,
         let image = UIImage(data: png.data, scale: 3) {
        config.image = image.withRenderingMode(.alwaysTemplate)
      }
      config.showsActivityIndicator = data["loading"] as? Bool == true
      config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4)
      if strong { config.baseBackgroundColor = color ?? .systemBlue; config.baseForegroundColor = .white }
      else { config.baseForegroundColor = color ?? .label }
      button.configuration = config
      button.titleLabel?.adjustsFontForContentSizeCategory = true
      button.titleLabel?.adjustsFontSizeToFitWidth = true
      button.titleLabel?.minimumScaleFactor = 0.8
      button.accessibilityLabel = data["hint"] as? String ?? title
      button.accessibilityIdentifier = data["id"] as? String
      if data["active"] as? Bool == true { button.accessibilityTraits.insert(.selected) }
      else { button.accessibilityTraits.remove(.selected) }
      if !labels.isEmpty {
        button.menu = UIMenu(children: labels.enumerated().map { i, label in
          UIAction(title: label, state: i == selected ? .on : .off) { [weak self] _ in
            self?.channel.invokeMethod("pick", arguments: i)
          }
        })
        button.showsMenuAsPrimaryAction = true
      }
    }
  }
  @objc private func slid(_ slider: UISlider) {
    channel.invokeMethod("pick", arguments: Int(slider.value.rounded()))
  }
  @objc private func ended(_ slider: UISlider) {
    slider.value = slider.value.rounded()
    channel.invokeMethod("end", arguments: Int(slider.value))
  }
  @objc private func tapped() {
    if (options["labels"] as? [String] ?? []).isEmpty { channel.invokeMethod("tap", arguments: nil) }
  }
  @objc private func held(_ gesture: UILongPressGestureRecognizer) {
    guard gesture.state == .began else { return }
    (node as? UIButton)?.cancelTracking(with: nil)
    channel.invokeMethod("hold", arguments: nil)
  }
  @objc private func changed() {
    guard let segments = node as? UISegmentedControl else { return }
    channel.invokeMethod("pick", arguments:segments.selectedSegmentIndex)
  }
}

@available(iOS 26.0, *)
private struct SheetEntry: Identifiable {
  let id: Int
  let title: String
  let subtitle: String?
  let symbol: String?
  let group: String
  let primary: Bool
  let destructive: Bool
  let selected: Bool
  let tint: Color?
  init(_ index: Int, _ d: [String: Any]) {
    id = index
    title = d["text"] as? String ?? ""
    subtitle = d["subtitle"] as? String
    symbol = d["icon"] as? String
    group = d["group"] as? String ?? ""
    primary = d["primary"] as? Bool == true
    destructive = d["destructive"] as? Bool == true
    selected = d["selected"] as? Bool == true
    tint = (d["color"] as? NSNumber).map { number in
      let c = number.uint32Value
      return Color(red: Double((c >> 16) & 255)/255, green: Double((c >> 8) & 255)/255, blue: Double(c & 255)/255)
    }
  }
}

@available(iOS 26.0, *)
private struct ActionSheetContent: View {
  let title: String
  let subtitle: String?
  let cover: UIImage?
  let entries: [SheetEntry]
  let closeLabel: String
  let choose: (Int?) -> Void
  @Environment(\.dynamicTypeSize) private var typeSize
  @ViewBuilder private func label(_ entry: SheetEntry) -> some View {
    HStack(spacing: 10) {
      if let icon = entry.symbol { Image(systemName: icon).frame(width: 23) }
      VStack(alignment: .leading, spacing: 3) {
        Text(entry.title).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
        if let subtitle = entry.subtitle {
          Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
      }
      Spacer(minLength: 0)
      if entry.selected { Image(systemName: "checkmark") }
    }.frame(maxWidth: .infinity, minHeight: 36).multilineTextAlignment(.leading)
  }
  private var groups: [String] {
    entries.filter { !$0.primary && !$0.destructive }.reduce(into: [String]()) { keys, row in
      if !keys.contains(row.group) { keys.append(row.group) }
    }
  }
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if !title.isEmpty || subtitle != nil || cover != nil {
            HStack(spacing: 14) {
              if let cover {
                Image(uiImage: cover).resizable().scaledToFill().frame(width: 56, height: 76)
                  .clipShape(RoundedRectangle(cornerRadius: 9)).accessibilityHidden(true)
              }
              VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
              }
            }
          }
          ForEach(entries.filter { $0.primary && !$0.destructive }) { entry in
            Button { choose(entry.id) } label: { label(entry) }
              .buttonStyle(.glassProminent).controlSize(.large)
          }
          ForEach(groups, id: \.self) { group in
            let rows = entries.filter { !$0.primary && !$0.destructive && $0.group == group }
            if !group.isEmpty { Text(group).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary) }
            GlassEffectContainer(spacing: 6) {
              LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 280 : 148), spacing: 10)], spacing: 10) {
                ForEach(rows) { entry in
                  Button { choose(entry.id) } label: {
                    label(entry).foregroundStyle(entry.tint ?? (entry.selected ? Color.accentColor : Color.primary))
                  }.buttonStyle(.glass).accessibilityAddTraits(entry.selected ? .isSelected : [])
                }
              }
            }
          }
          ForEach(entries.filter { $0.destructive }) { entry in
            Button(role: .destructive) { choose(entry.id) } label: { label(entry).foregroundStyle(.red) }
              .buttonStyle(.glass)
          }
        }.padding(.horizontal, 20).padding(.bottom, 24).frame(maxWidth: 700)
      }.navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button { choose(nil) } label: { Image(systemName: "xmark") }.accessibilityLabel(Text(closeLabel))
          }
        }
    }
  }
}

@available(iOS 26.0, *)
final class GlassSheetHost: NSObject, UIAdaptivePresentationControllerDelegate {
  private var callback: FlutterResult?
  private weak var presented: UIViewController?
  private var closing = false
  static func show(_ args: [String: Any], on parent: UIViewController, result: @escaping FlutterResult) {
    let handler = GlassSheetHost()
    handler.callback = result
    let rows = (args["entries"] as? [[String: Any]] ?? []).enumerated().map { SheetEntry($0.offset, $0.element) }
    let cover = (args["cover"] as? FlutterStandardTypedData).flatMap { UIImage(data: $0.data) }
    let sheet = ActionSheetContent(title: args["title"] as? String ?? "", subtitle: args["subtitle"] as? String,
      cover: cover, entries: rows, closeLabel: args["close"] as? String ?? "Close", choose: { handler.close($0) })
    let host = UIHostingController(rootView: sheet)
    host.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    host.modalPresentationStyle = .pageSheet
    host.sheetPresentationController?.detents = rows.count > 6 ? [.large()] : [.medium(), .large()]
    host.sheetPresentationController?.prefersGrabberVisible = true
    host.presentationController?.delegate = handler
    handler.presented = host
    parent.present(host, animated: true)
  }
  private func close(_ value: Int?) {
    guard !closing, let presented else { return }
    closing = true
    presented.dismiss(animated: true) { self.finish(value) }
  }
  private func finish(_ value: Int?) {
    let send = callback
    callback = nil
    send?(value)
  }
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish(nil) }
}


/// A complete row of native buttons. Only the row participates in Flutter composition.
@available(iOS 26.0, *)
final class ActionStrip: UIScrollView {
  private var buttons: [UIButton] = []
  private var tools = false
  private var stretch = false
  private var selectedIndex = -1
  private var revealSelection = false
  private var listener: ((Int) -> Void)?

  override init(frame: CGRect) {
    super.init(frame: frame)
    showsHorizontalScrollIndicator = false
    contentInsetAdjustmentBehavior = .never
    delaysContentTouches = false
    canCancelContentTouches = true
    isDirectionalLockEnabled = true
    scrollsToTop = false
    backgroundColor = .clear
  }
  required init?(coder: NSCoder) { fatalError() }
  override func touchesShouldCancel(in view: UIView) -> Bool { true }

  func configure(_ data: [String:Any], pick: @escaping (Int)->Void) {
    listener = pick
    tools = data["kind"] as? String == "tools"
    stretch = data["stretch"] as? Bool == true
    let labels = data["labels"] as? [String] ?? []
    let icons = data["symbols"] as? [String] ?? []
    let selected = data["index"] as? Int ?? -1
    if selectedIndex != selected { revealSelection = true }
    selectedIndex = selected
    while buttons.count > labels.count { buttons.removeLast().removeFromSuperview() }
    while buttons.count < labels.count {
      let b = UIButton(type:.system)
      b.tag = buttons.count
      b.addTarget(self, action:#selector(chose(_:)), for:.primaryActionTriggered)
      addSubview(b)
      buttons.append(b)
    }
    for (i, b) in buttons.enumerated() {
      let active = selected == i || (data["activeIndices"] as? [Int] ?? []).contains(i)
      var c: UIButton.Configuration = active ? .prominentGlass() : .glass()
      c.cornerStyle = .capsule
      c.baseForegroundColor = active ? .white : .label
      if active { c.baseBackgroundColor = UIColor(red:0,green:0.32,blue:0.70,alpha:1) }
      if icons.indices.contains(i), !icons[i].isEmpty {
        c.image = UIImage(systemName:icons[i])
        c.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize:tools ? 18 : 15, weight:.medium)
        c.imagePadding = tools ? 0 : 6
      }
      c.title = tools && c.image != nil ? nil : labels[i]
      c.contentInsets = .init(top:0,leading:tools ? 0 : 14,bottom:0,trailing:tools ? 0 : 14)
      b.configuration = c
      b.isEnabled = !(data["disabledIndices"] as? [Int] ?? []).contains(i)
      b.accessibilityLabel = labels[i]
      b.accessibilityIdentifier = (tools ? "tool-" : "choice-") + String(i)
      if active { b.accessibilityTraits.insert(.selected) } else { b.accessibilityTraits.remove(.selected) }
      b.titleLabel?.adjustsFontForContentSizeCategory = true
      b.titleLabel?.numberOfLines = 1
    }
    setNeedsLayout()
  }
  @objc private func chose(_ button: UIButton) { listener?(button.tag) }
  override func layoutSubviews() {
    super.layoutSubviews()
    guard bounds.width > 0, bounds.height > 0, !buttons.isEmpty else { return }
    let gap: CGFloat = 4
    let inset: CGFloat = tools ? 4 : 12
    let width = bounds.width - 2 * inset - gap * CGFloat(buttons.count-1)
    let share = floor(width / CGFloat(buttons.count))
    let height = min(bounds.height,44)
    let sizes = buttons.map { b -> CGFloat in
      if tools { return 44 }
      let size = b.sizeThatFits(CGSize(width:10000,height:height))
      return max(44,ceil(size.width)+2)
    }
    let equal = stretch && sizes.allSatisfy { $0 <= share }
    var x = inset
    for (i,b) in buttons.enumerated() {
      let w = equal ? share : sizes[i]
      b.frame = CGRect(x:x,y:floor((bounds.height-height)/2),width:w,height:height)
      x += w+gap
    }
    let required = CGSize(width:max(bounds.width,x-gap+inset),height:bounds.height)
    if contentSize != required { contentSize = required }
    if revealSelection, buttons.indices.contains(selectedIndex) {
      revealSelection = false
      scrollRectToVisible(buttons[selectedIndex].frame.insetBy(dx:-inset,dy:0), animated:false)
    }
  }
}
