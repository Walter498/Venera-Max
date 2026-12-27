import CoreText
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
  private var badgeLabel: UILabel?
  private var options: [String: Any] = [:]
  func view() -> UIView { node }

  init(_ frame: CGRect, _ id: Int64, _ args: [String: Any], _ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "venera/glass/\(id)", binaryMessenger: messenger)
    let kind = args["kind"] as? String
    switch kind {
    case "strip", "tools": node = ActionStrip(frame:.zero)
    case "segments": node = UISegmentedControl(items: args["labels"] as? [String] ?? [])
    case "slider": node = UISlider()
    case "input": node = GlassTextInput(effect:nil)
    case "setting": node = GlassSettingRow(effect:nil)
    default: node = UIButton(type: .system)
    }
    super.init()
    node.frame = frame
    // Keep clipsToBounds off on native glass buttons and tool strips so iOS 26/27
    // interactive liquid jelly expansion and specular bloom are never hard-clipped.
    node.clipsToBounds = (kind == "input" || kind == "setting")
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
    VeneraTypeface.update(data)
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
    if let input = node as? GlassTextInput {
      input.configure(data) { [weak self] method,value in self?.channel.invokeMethod(method,arguments:value) }
    } else if let row = node as? GlassSettingRow {
      row.configure(data) { [weak self] method in self?.channel.invokeMethod(method,arguments:nil) }
    } else if let strip = node as? ActionStrip {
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
        let visited = data["visited"] as? Bool == true
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
          var output = input
          output.font = VeneraTypeface.name.isEmpty ? UIFont.preferredFont(forTextStyle: .subheadline) : VeneraTypeface.font(.subheadline)
          output.foregroundColor = strong ? UIColor.white : (visited ? UIColor.secondaryLabel : UIColor.label)
          return output
        }
        config.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
          var output = input
          output.font = VeneraTypeface.name.isEmpty ? UIFont.preferredFont(forTextStyle: .caption2) : VeneraTypeface.font(.caption2)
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
      if !chapter && !VeneraTypeface.name.isEmpty {
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
          var output = input
          output.font = VeneraTypeface.font(.body)
          return output
        }
      }
      button.configuration = config
      button.titleLabel?.adjustsFontForContentSizeCategory = true
      button.titleLabel?.adjustsFontSizeToFitWidth = true
      button.titleLabel?.minimumScaleFactor = 0.8
      button.accessibilityLabel = data["hint"] as? String ?? title
      button.accessibilityIdentifier = data["id"] as? String
      if data["active"] as? Bool == true { button.accessibilityTraits.insert(.selected) }
      else { button.accessibilityTraits.remove(.selected) }
      let badgeText = (data["badge"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      if !badgeText.isEmpty {
        let label = badgeLabel ?? GlassBadge.make()
        if label.superview !== button {
          button.addSubview(label)
          badgeLabel = label
        }
        GlassBadge.update(label, text: badgeText, in: button)
      } else {
        badgeLabel?.isHidden = true
      }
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
    channel.invokeMethod("text",arguments:String(Int(slider.value)))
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
  let resize: (CGFloat)->Void
  @Environment(\.dynamicTypeSize) private var typeSize
  @ViewBuilder private func label(_ entry: SheetEntry) -> some View {
    HStack(spacing: 7) {
      if let icon = entry.symbol { Image(systemName: icon).frame(width: 23) }
      VStack(alignment: .leading, spacing: 3) {
        Text(entry.title).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
        if let subtitle = entry.subtitle {
          Text(subtitle).font(VeneraTypeface.swiftFont(.caption)).foregroundStyle(.secondary)
        }
      }
      Spacer(minLength: 0)
      if entry.selected { Image(systemName: "checkmark") }
    }.font(VeneraTypeface.swiftFont(.subheadline)).frame(maxWidth: .infinity, minHeight: 28).multilineTextAlignment(.leading)
  }
  private var groups: [String] {
    entries.filter { !$0.primary && !$0.destructive }.reduce(into: [String]()) { keys, row in
      if !keys.contains(row.group) { keys.append(row.group) }
    }
  }
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          if !title.isEmpty || subtitle != nil || cover != nil {
            HStack(spacing: 14) {
              if let cover {
                Image(uiImage: cover).resizable().scaledToFill().frame(width: 56, height: 76)
                  .clipShape(RoundedRectangle(cornerRadius: 9)).accessibilityHidden(true)
              }
              VStack(alignment: .leading, spacing: 5) {
                Text(title).font(VeneraTypeface.swiftFont(.title3).bold()).fixedSize(horizontal: false, vertical: true)
                if let subtitle { Text(subtitle).font(VeneraTypeface.swiftFont(.subheadline)).foregroundStyle(.secondary) }
              }
            }
          }
          ForEach(entries.filter { $0.primary && !$0.destructive }) { entry in
            Button { choose(entry.id) } label: { label(entry) }
              .buttonStyle(.glassProminent).controlSize(.regular)
          }
          ForEach(groups, id: \.self) { group in
            let rows = entries.filter { !$0.primary && !$0.destructive && $0.group == group }
            if !group.isEmpty { Text(group).font(VeneraTypeface.swiftFont(.subheadline).weight(.semibold)).foregroundStyle(.secondary) }
            GlassEffectContainer(spacing: 6) {
              LazyVGrid(columns: Array(repeating:GridItem(.flexible(minimum:0),spacing:8),count:typeSize.isAccessibilitySize ? 1:2), spacing: 8) {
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
        }.padding(.horizontal, 16).padding(.bottom, 12).frame(maxWidth: 700)
          .onGeometryChange(for:CGFloat.self,of:{$0.size.height}) { height in resize(height+58) }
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
  private var measuredHeight:CGFloat=320
  private var resizePending=false
  private func resize(_ height:CGFloat){
    guard height.isFinite,height>0,abs(height-measuredHeight)>1 else{return}
    measuredHeight=height
    guard !resizePending else{return};resizePending=true
    DispatchQueue.main.async { [weak self] in
      guard let self else{return};self.resizePending=false
      self.presented?.sheetPresentationController?.animateChanges {
        self.presented?.sheetPresentationController?.invalidateDetents()
      }
    }
  }
  static func show(_ args: [String: Any], on parent: UIViewController, result: @escaping FlutterResult) {
    let handler = GlassSheetHost()
    handler.callback = result
    let rows = (args["entries"] as? [[String: Any]] ?? []).enumerated().map { SheetEntry($0.offset, $0.element) }
    let cover = (args["cover"] as? FlutterStandardTypedData).flatMap { UIImage(data: $0.data) }
    let sheet = ActionSheetContent(title: args["title"] as? String ?? "", subtitle: args["subtitle"] as? String,
      cover: cover, entries: rows, closeLabel: args["close"] as? String ?? "Close", choose: { handler.close($0) },resize:{handler.resize($0)})
    let host = UIHostingController(rootView: sheet)
    host.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    host.modalPresentationStyle = .pageSheet
    let fitted=UISheetPresentationController.Detent.Identifier("fitted-content")
    host.sheetPresentationController?.detents = [.custom(identifier:fitted) { [weak handler] context in
      min(context.maximumDetentValue,max(180,handler?.measuredHeight ?? 320))
    }]
    host.sheetPresentationController?.selectedDetentIdentifier=fitted
    host.sheetPresentationController?.prefersScrollingExpandsWhenScrolledToEdge=false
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


@available(iOS 26.0, *)
private final class GlassBadgeLabel: UILabel {
  override var intrinsicContentSize: CGSize {
    let base = super.intrinsicContentSize
    return CGSize(width: max(16, ceil(base.width) + 8), height: 16)
  }
}

@available(iOS 26.0, *)
private enum GlassBadge {
  static func make() -> UILabel {
    let label = GlassBadgeLabel()
    label.backgroundColor = .systemRed
    label.textColor = .white
    label.font = .systemFont(ofSize: 11, weight: .bold)
    label.textAlignment = .center
    label.layer.cornerRadius = 8
    label.layer.masksToBounds = true
    label.isUserInteractionEnabled = false
    label.translatesAutoresizingMaskIntoConstraints = false
    return label
  }
  static func update(_ label: UILabel, text: String, in button: UIButton) {
    label.text = text
    label.isHidden = false
    label.invalidateIntrinsicContentSize()
    if label.constraints.isEmpty {
      NSLayoutConstraint.activate([
        label.heightAnchor.constraint(equalToConstant: 16),
        label.widthAnchor.constraint(greaterThanOrEqualToConstant: 16),
        label.topAnchor.constraint(equalTo: button.topAnchor, constant: 1),
        label.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -1),
      ])
    }
    button.bringSubviewToFront(label)
  }
}

/// A complete row of native buttons. Only the row participates in Flutter composition.
@available(iOS 26.0, *)
final class ActionStrip: UIScrollView {
  private var buttons: [UIButton] = []
  private var badgeLabels: [Int: UILabel] = [:]
  private var tools = false
  private var compact = false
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
    clipsToBounds = false
    backgroundColor = .clear
  }
  required init?(coder: NSCoder) { fatalError() }
  override func touchesShouldCancel(in view: UIView) -> Bool { true }

  func configure(_ data: [String:Any], pick: @escaping (Int)->Void) {
    listener = pick
    tools = data["kind"] as? String == "tools"
    compact = data["compact"] as? Bool == true
    stretch = data["stretch"] as? Bool == true
    let labels = data["labels"] as? [String] ?? []
    let icons = data["symbols"] as? [String] ?? []
    let badges = data["badges"] as? [String] ?? []
    let selected = data["index"] as? Int ?? -1
    if selectedIndex != selected { revealSelection = true }
    selectedIndex = selected
    while buttons.count > labels.count {
      let removedIdx = buttons.count - 1
      badgeLabels.removeValue(forKey: removedIdx)?.removeFromSuperview()
      buttons.removeLast().removeFromSuperview()
    }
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
        c.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize:tools ? (compact ? 16 : 18) : 15, weight:.medium)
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
      let badgeText = badges.indices.contains(i) ? badges[i].trimmingCharacters(in: .whitespacesAndNewlines) : ""
      if !badgeText.isEmpty {
        let label = badgeLabels[i] ?? GlassBadge.make()
        if label.superview !== b {
          b.addSubview(label)
          badgeLabels[i] = label
        }
        GlassBadge.update(label, text: badgeText, in: b)
      } else {
        badgeLabels[i]?.isHidden = true
      }
    }
    setNeedsLayout()
  }
  @objc private func chose(_ button: UIButton) { listener?(button.tag) }
  override func layoutSubviews() {
    super.layoutSubviews()
    guard bounds.width > 0, bounds.height > 0, !buttons.isEmpty else { return }
    let gap: CGFloat = 4
    let inset: CGFloat = tools ? (compact ? 2 : 4) : 12
    let width = bounds.width - 2 * inset - gap * CGFloat(buttons.count-1)
    let share = floor(width / CGFloat(buttons.count))
    let height = min(bounds.height, compact ? 40 : 44)
    let sizes = buttons.map { b -> CGFloat in
      if tools { return compact ? 38 : 44 }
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


/// Complete editable control. UIKit owns typing, marked text and focus; Dart
/// remains the controller and receives every change/submit on the same channel.
@available(iOS 26.0, *)
final class GlassTextInput: UIVisualEffectView, UITextFieldDelegate, UITextViewDelegate {
  let field = UITextField()
  private let textView=UITextView(), placeholder=UILabel()
  private var multiline=false
  private var activeInput:UIView { multiline ? textView:field }
  private var event: ((String,String)->Void)?
  private var focusedOnce = false
  private var wantsFocus=false
  private var lastDismiss=0
  override init(effect: UIVisualEffect?) {
    let glass = UIGlassEffect(); glass.isInteractive = true
    super.init(effect: glass)
    clipsToBounds = true
    field.borderStyle = .none
    field.clearButtonMode = .whileEditing
    field.font = VeneraTypeface.font(.body)
    field.adjustsFontForContentSizeCategory = true
    field.textColor = .label
    field.delegate = self
    field.addTarget(self, action:#selector(changed), for:.editingChanged)
    contentView.addSubview(field)
    textView.backgroundColor = .clear
    textView.font = VeneraTypeface.font(.body)
    textView.adjustsFontForContentSizeCategory=true
    textView.textColor = .label
    textView.textContainerInset=UIEdgeInsets(top:10,left:9,bottom:10,right:9)
    textView.delegate=self
    textView.isHidden=true
    contentView.addSubview(textView)
    placeholder.font = VeneraTypeface.font(.body)
    placeholder.textColor = .placeholderText
    placeholder.isUserInteractionEnabled=false
    contentView.addSubview(placeholder)
  }
  required init?(coder:NSCoder) { fatalError() }
  override func layoutSubviews() {
    super.layoutSubviews(); layer.cornerRadius = min(22,bounds.height/2)
    field.frame = bounds.insetBy(dx:14,dy:0)
    textView.frame=bounds
    placeholder.frame=CGRect(x:14,y:10,width:max(0,bounds.width-28),height:24)
  }
  func configure(_ data:[String:Any], event:@escaping (String,String)->Void) {
    self.event=event
    field.font=VeneraTypeface.font(.body);textView.font=VeneraTypeface.font(.body);placeholder.font=VeneraTypeface.font(.body)
    multiline=data["multiline"] as? Bool == true
    field.isHidden=multiline;textView.isHidden = !multiline
    placeholder.text=data["hint"] as? String
    field.placeholder=data["hint"] as? String
    let next=data["text"] as? String ?? ""
    if !multiline && field.text != next && field.markedTextRange == nil { field.text=next }
    if multiline && textView.text != next && textView.markedTextRange == nil { textView.text=next }
    placeholder.isHidden = !multiline || !textView.text.isEmpty
    textView.isEditable=data["enabled"] as? Bool != false
    field.isEnabled=data["enabled"] as? Bool != false
    field.isSecureTextEntry=data["obscure"] as? Bool == true
    field.returnKeyType=data["search"] as? Bool == true ? .search : .done
    field.autocorrectionType=data["search"] as? Bool == true ? .no : .default
    field.accessibilityLabel=data["hint"] as? String
    field.accessibilityIdentifier=data["hint"] as? String
    if data["autofocus"] as? Bool == true && !focusedOnce { wantsFocus=true }
    if data["requestFocus"] as? Bool == true && !activeInput.isFirstResponder { wantsFocus=true }
    let dismiss=data["dismiss"] as? Int ?? 0
    if dismiss != lastDismiss {
      lastDismiss=dismiss
      wantsFocus=false
      activeInput.resignFirstResponder()
    }
    focusIfReady()
  }
  override func didMoveToWindow(){super.didMoveToWindow();focusIfReady()}
  private func focusIfReady(){
    guard wantsFocus,window != nil,!activeInput.isFirstResponder else{return}
    DispatchQueue.main.async { [weak self] in
      guard let self,self.window != nil,self.wantsFocus else{return}
      self.focusedOnce=true;self.wantsFocus=false;self.activeInput.becomeFirstResponder()
    }
  }
  @objc private func changed(){ event?("text",field.text ?? "") }
  func textFieldShouldReturn(_ textField:UITextField)->Bool {
    event?("submit",textField.text ?? ""); textField.resignFirstResponder(); return true
  }
  func textFieldDidBeginEditing(_ textField:UITextField){ event?("focus","true") }
  func textFieldDidEndEditing(_ textField:UITextField){ event?("focus","false") }
  func textViewDidChange(_ textView:UITextView){placeholder.isHidden = !textView.text.isEmpty;event?("text",textView.text)}
  func textViewDidBeginEditing(_ textView:UITextView){event?("focus","true")}
  func textViewDidEndEditing(_ textView:UITextView){event?("focus","false")}
}

@available(iOS 26.0, *)
final class GlassSettingRow: UIVisualEffectView {
  private let button=UIButton(type:.system)
  private let title=UILabel(), detail=UILabel(), value=UILabel()
  private let toggle=UISwitch(), arrow=UIImageView(image:UIImage(systemName:"chevron.right"))
  private let reset=UIButton(type:.system), help=UIButton(type:.system)
  private var event:((String)->Void)?
  override init(effect:UIVisualEffect?) {
    let glass=UIGlassEffect();glass.isInteractive=true
    super.init(effect:glass);clipsToBounds=true
    title.font = .preferredFont(forTextStyle:.body);title.numberOfLines=0
    detail.font = .preferredFont(forTextStyle:.caption1);detail.textColor = .secondaryLabel;detail.numberOfLines=0
    value.font = .preferredFont(forTextStyle:.subheadline);value.textColor = .secondaryLabel;value.textAlignment = .right
    title.adjustsFontForContentSizeCategory=true;detail.adjustsFontForContentSizeCategory=true
    arrow.tintColor = .tertiaryLabel;arrow.contentMode = .scaleAspectFit
    for view in [button,title,detail,value,toggle,arrow,reset,help] { contentView.addSubview(view) }
    title.isUserInteractionEnabled=false;detail.isUserInteractionEnabled=false;value.isUserInteractionEnabled=false
    button.addTarget(self,action:#selector(tap),for:.primaryActionTriggered)
    let hold=UILongPressGestureRecognizer(target:self,action:#selector(held(_:)))
    hold.cancelsTouchesInView=true;button.addGestureRecognizer(hold)
    toggle.addTarget(self,action:#selector(change),for:.valueChanged)
    reset.setImage(UIImage(systemName:"arrow.uturn.backward"),for:.normal)
    reset.accessibilityLabel="Use inherited value"
    reset.addTarget(self,action:#selector(resetValue),for:.primaryActionTriggered)
    help.setImage(UIImage(systemName:"questionmark.circle"),for:.normal)
    help.accessibilityLabel="帮助"
    help.addTarget(self,action:#selector(showHelp),for:.primaryActionTriggered)
  }
  required init?(coder:NSCoder){fatalError()}
  func configure(_ data:[String:Any],event:@escaping(String)->Void) {
    self.event=event;title.text=data["title"] as? String;detail.text=data["subtitle"] as? String
    title.font=VeneraTypeface.font(.body);detail.font=VeneraTypeface.font(.caption1);value.font=VeneraTypeface.font(.subheadline)
    value.text=data["value"] as? String
    toggle.isHidden=data["toggle"] == nil
    if let on=data["toggle"] as? Bool, !toggle.isTracking { toggle.isOn=on }
    reset.isHidden=data["reset"] as? Bool != true
    help.isHidden=data["help"] as? Bool != true
    arrow.isHidden=data["chevron"] as? Bool != true
    button.isEnabled=data["enabled"] as? Bool != false
    toggle.isEnabled=button.isEnabled
    accessibilityLabel=title.text;setNeedsLayout()
  }
  override func layoutSubviews() {
    super.layoutSubviews();layer.cornerRadius=14;button.frame=bounds
    var right=bounds.width-14
    if !help.isHidden {help.frame=CGRect(x:right-32,y:(bounds.height-36)/2,width:32,height:36);right-=36}
    if !toggle.isHidden {toggle.frame=CGRect(x:right-51,y:(bounds.height-31)/2,width:51,height:31);right-=61}
    if !arrow.isHidden {arrow.frame=CGRect(x:right-12,y:(bounds.height-16)/2,width:12,height:16);right-=22}
    if !reset.isHidden {reset.frame=CGRect(x:right-36,y:(bounds.height-36)/2,width:36,height:36);right-=40}
    if !(value.text ?? "").isEmpty {let w=min(bounds.width*0.32,140);value.frame=CGRect(x:right-w,y:10,width:w,height:bounds.height-20);right-=w+8}
    let width=max(20,right-14)
    let a=title.sizeThatFits(CGSize(width:width,height:1000)).height
    let b=(detail.text ?? "").isEmpty ? 0:detail.sizeThatFits(CGSize(width:width,height:1000)).height
    let top=max(8,(bounds.height-a-b-(b>0 ? 3:0))/2)
    title.frame=CGRect(x:14,y:top,width:width,height:a)
    detail.frame=CGRect(x:14,y:top+a+3,width:width,height:b)
  }
  @objc private func tap(){event?(toggle.isHidden ? "tap":"toggle")}
  @objc private func change(){event?("toggle")}
  @objc private func resetValue(){event?("reset")}
  @objc private func showHelp(){event?("help")}
  @objc private func held(_ gesture:UILongPressGestureRecognizer){if gesture.state == .began {event?("hold")}}
}

/// Shared typography for UIKit controls and SwiftUI screens.
enum VeneraTypeface {
  static var name=""
  static var scale:CGFloat=1
  static func register(_ path:String)throws->[String]{
    let url=URL(fileURLWithPath:path).standardizedFileURL
    guard url.path.hasPrefix(NSHomeDirectory()+"/"),["ttf","otf","ttc"].contains(url.pathExtension.lowercased()) else {
      throw NSError(domain:"font",code:1,userInfo:[NSLocalizedDescriptionKey:"无效的字体文件路径"])
    }
    let descriptors=CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] ?? []
    let names=descriptors.compactMap{CTFontDescriptorCopyAttribute($0,kCTFontNameAttribute) as? String}
    guard !names.isEmpty else{throw NSError(domain:"font",code:2,userInfo:[NSLocalizedDescriptionKey:"字体不包含可用字形"])}
    if !names.contains(where:{UIFont(name:$0,size:16) != nil}){
      var error:Unmanaged<CFError>?
      guard CTFontManagerRegisterFontsForURL(url as CFURL,.process,&error) else {
        if let error {throw error.takeRetainedValue() as Error}
        throw NSError(domain:"font",code:3)
      }
    }
    return names.filter{UIFont(name:$0,size:16) != nil}
  }
  static func update(_ data:[String:Any]){
    name=data["fontName"] as? String ?? data["name"] as? String ?? ""
    scale=CGFloat(min(1.3,max(0.85,(data["fontScale"] as? NSNumber ?? data["scale"] as? NSNumber)?.doubleValue ?? 1)))
  }
  static func font(_ style:UIFont.TextStyle)->UIFont{
    let size=UIFont.preferredFont(forTextStyle:style).pointSize*scale
    return UIFont(name:name,size:size) ?? UIFont.systemFont(ofSize:size)
  }
  static func swiftFont(_ style:Font.TextStyle)->Font{
    let sizes:[Font.TextStyle:CGFloat]=[.largeTitle:34,.title:28,.title2:22,.title3:20,.headline:17,.body:17,.callout:16,.subheadline:15,.footnote:13,.caption:12,.caption2:11]
    return swiftFont(sizes[style] ?? 17)
  }
  static func swiftFont(_ size:CGFloat)->Font{
    name.isEmpty ? .system(size:size*scale):.custom(name,size:size*scale)
  }
  static func apply(_ view:UIView){
    if let label=view as? UILabel,let font=label.font,let chosen=UIFont(name:name,size:font.pointSize){label.font=chosen}
    for child in view.subviews {apply(child)}
  }
}
