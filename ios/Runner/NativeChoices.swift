import UIKit
import SwiftUI
import Flutter

/// One commit contract for every choice/sort sheet. The view only edits a local
/// selection; data storage is called after dismissal in Dart.
@available(iOS 26.0, *)
private struct NativeChoiceSheet: View {
  let title: String
  let options: [String]
  let initial: Int?
  let immediate: Bool
  let cancel: String
  let confirm: String
  let secondary: String?
  let commit: (Int?) -> Void
  @State private var selection: Int?
  init(_ args: [String: Any], commit: @escaping (Int?) -> Void) {
    title = args["title"] as? String ?? ""
    let labels = args["options"] as? [String] ?? []
    options = labels
    let proposed = args["selected"] as? Int
    initial = proposed.flatMap { labels.indices.contains($0) ? $0 : nil }
    immediate = args["immediate"] as? Bool ?? true
    cancel = args["cancel"] as? String ?? "Cancel"
    confirm = args["confirm"] as? String ?? "Confirm"
    secondary = args["secondary"] as? String
    self.commit = commit
    _selection = State(initialValue: proposed.flatMap { labels.indices.contains($0) ? $0 : nil })
  }
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 10) {
          ForEach(options.indices, id: \.self) { index in
            Button {
              selection = index
              if immediate { commit(index) }
            } label: {
              HStack(spacing: 12) {
                Text(options[index]).font(VeneraTypeface.swiftFont(.body)).foregroundStyle(.primary)
                  .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: selection == index ? "checkmark.circle.fill" : "circle")
                  .foregroundStyle(selection == index ? Color.primary : Color.secondary)
              }.frame(maxWidth: .infinity, minHeight: 40).padding(.horizontal, 4)
            }.buttonStyle(.glass)
              .accessibilityAddTraits(selection == index ? .isSelected : [])
              .accessibilityIdentifier("native-choice-\(index)")
          }
        }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 20)
      }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button(cancel) { commit(nil) } }
          if !immediate {
            ToolbarItem(placement: .confirmationAction) {
              Button(confirm) { commit(selection) }.disabled(selection == nil)
            }
          }
        }
        .safeAreaInset(edge: .bottom) {
          if let secondary, !immediate {
            Button(secondary) {
              if let selection { commit(options.count + selection) }
            }.buttonStyle(.glass).disabled(selection == nil)
              .padding(.horizontal, 20).padding(.vertical, 10)
          }
        }
    }
  }
}

@available(iOS 26.0, *)
final class GlassChoiceHost: NSObject, UIAdaptivePresentationControllerDelegate {
  private weak var host: UIViewController?
  private var result: FlutterResult?
  private var closing = false
  static func show(_ args: [String: Any], on parent: UIViewController, result: @escaping FlutterResult) {
    let handler = GlassChoiceHost()
    handler.result = result
    let root = NativeChoiceSheet(args) { handler.close($0) }
    let host = UIHostingController(rootView: root)
    host.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    host.modalPresentationStyle = .pageSheet
    host.sheetPresentationController?.detents = [.medium(), .large()]
    host.sheetPresentationController?.prefersGrabberVisible = true
    host.presentationController?.delegate = handler
    handler.host = host
    parent.present(host, animated: true)
  }
  private func close(_ selected: Int?) {
    guard !closing, let host else { return }
    closing = true
    host.dismiss(animated: true) { self.finish(selected) }
  }
  private func finish(_ selected: Int?) {
    let send = result
    result = nil
    send?(selected)
  }
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish(nil) }
}

@available(iOS 26.0, *)
private struct NativeOptionForm: View {
  let args: [String: Any]
  let commit: ([String: Any]?) -> Void
  @State private var choices: [String: Int]
  @State private var dates: [String: Date]
  private var fields: [[String: Any]] { args["fields"] as? [[String: Any]] ?? [] }
  private var visible: [[String: Any]] {
    fields.filter { f in
      guard let when = f["when"] as? String, let selected = f["equals"] as? Int else { return true }
      return choices[when] == selected
    }
  }
  private var canSubmit: Bool {
    let activeDates = visible.filter { $0["type"] as? String == "date" }
    guard activeDates.count == 2,
      let first = activeDates[0]["id"] as? String, let second = activeDates[1]["id"] as? String,
      let start = dates[first], let end = dates[second] else { return true }
    return start <= end
  }
  init(_ args: [String: Any], commit: @escaping ([String: Any]?) -> Void) {
    self.args = args
    self.commit = commit
    var choices = [String: Int](), dates = [String: Date]()
    for field in args["fields"] as? [[String: Any]] ?? [] {
      guard let id = field["id"] as? String else { continue }
      if field["type"] as? String == "date" {
        let milliseconds = (field["value"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970 * 1000
        dates[id] = min(Date(), max(Date(timeIntervalSince1970: 946684800), Date(timeIntervalSince1970: milliseconds/1000)))
      } else {
        let values = field["options"] as? [String] ?? []
        let value = field["selected"] as? Int ?? 0
        choices[id] = values.indices.contains(value) ? value : 0
      }
    }
    _choices = State(initialValue: choices)
    _dates = State(initialValue: dates)
  }
  @ViewBuilder private func field(_ data: [String: Any]) -> some View {
    let id = data["id"] as? String ?? ""
    let title = data["title"] as? String ?? ""
    if data["type"] as? String == "date" {
      DatePicker(title, selection: Binding(get: { dates[id] ?? Date() }, set: { dates[id] = $0 }),
        in: Date(timeIntervalSince1970: 946684800)...Date(), displayedComponents: [.date])
        .datePickerStyle(.compact)
    } else {
      let labels = data["options"] as? [String] ?? []
      Picker(title, selection: Binding(get: { choices[id] ?? 0 }, set: { choices[id] = $0 })) {
        ForEach(labels.indices, id: \.self) { i in Text(labels[i]).tag(i) }
      }.pickerStyle(.menu)
    }
  }
  var body: some View {
    NavigationStack {
      Form {
        let rows = self.visible
        ForEach(rows.indices, id: \.self) { i in field(rows[i]) }
        if !canSubmit { Text(args["invalid"] as? String ?? "开始日期须早于结束日期").foregroundStyle(.red) }
      }.navigationTitle(args["title"] as? String ?? "").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(args["cancel"] as? String ?? "Cancel") { commit(nil) }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button(args["confirm"] as? String ?? "Confirm") {
              var result = choices.mapValues { $0 as Any }
              for (key, date) in dates { result[key] = Int64(date.timeIntervalSince1970 * 1000) }
              commit(result)
            }.disabled(!canSubmit)
          }
        }
    }
  }
}

@available(iOS 26.0, *)
final class GlassFormHost: NSObject, UIAdaptivePresentationControllerDelegate {
  private weak var host: UIViewController?
  private var result: FlutterResult?
  private var closing = false
  static func show(_ args: [String: Any], on parent: UIViewController, result: @escaping FlutterResult) {
    let handler = GlassFormHost()
    handler.result = result
    let root = NativeOptionForm(args) { handler.close($0) }
    let host = UIHostingController(rootView: root)
    host.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    host.modalPresentationStyle = .pageSheet
    host.sheetPresentationController?.detents = [.medium(), .large()]
    host.sheetPresentationController?.prefersGrabberVisible = true
    host.presentationController?.delegate = handler
    handler.host = host
    parent.present(host, animated: true)
  }
  private func close(_ selected: [String: Any]?) {
    guard !closing, let host else { return }
    closing = true
    host.dismiss(animated: true) { self.finish(selected) }
  }
  private func finish(_ selected: [String: Any]?) {
    let send = result
    result = nil
    send?(selected)
  }
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish(nil) }
}

@available(iOS 26.0, *)
private struct TagFilterGroup: Identifiable {
  let id: Int
  let title: String
  let tags: [String]
  let multi: Bool
}

@available(iOS 26.0, *)
private struct FlowTagLayout: Layout {
  var spacing: CGFloat = 8
  var runSpacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let maxWidth = proposal.width ?? .infinity
    var x: CGFloat = 0
    var y: CGFloat = 0
    var rowHeight: CGFloat = 0
    var totalWidth: CGFloat = 0
    for subview in subviews {
      let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil))
      if x > 0 && x + size.width > maxWidth {
        x = 0
        y += rowHeight + runSpacing
        rowHeight = 0
      }
      rowHeight = max(rowHeight, size.height)
      x += size.width + spacing
      totalWidth = max(totalWidth, min(maxWidth, max(0, x - spacing)))
    }
    return CGSize(width: proposal.width ?? totalWidth, height: y + rowHeight)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX
    var y = bounds.minY
    var rowHeight: CGFloat = 0
    let maxWidth = bounds.width
    for subview in subviews {
      let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
      if x > bounds.minX && x + size.width > bounds.maxX + 0.5 {
        x = bounds.minX
        y += rowHeight + runSpacing
        rowHeight = 0
      }
      subview.place(
        at: CGPoint(x: x, y: y),
        proposal: ProposedViewSize(width: min(size.width, maxWidth), height: size.height)
      )
      rowHeight = max(rowHeight, size.height)
      x += size.width + spacing
    }
  }
}

@available(iOS 26.0, *)
private struct NativeTagFilterSheet: View {
  let title: String
  let subtitle: String
  let groups: [TagFilterGroup]
  let emptyText: String
  let clearLabel: String
  let applyLabel: String
  let closeLabel: String
  let commit: ([String]?) -> Void
  @State private var picked: Set<String>

  init(_ args: [String: Any], commit: @escaping ([String]?) -> Void) {
    title = args["title"] as? String ?? ""
    subtitle = args["subtitle"] as? String ?? ""
    emptyText = args["empty"] as? String ?? ""
    clearLabel = args["clear"] as? String ?? "Clear"
    applyLabel = args["apply"] as? String ?? "Apply"
    closeLabel = args["close"] as? String ?? "Close"
    let rawGroups = args["groups"] as? [[String: Any]] ?? []
    groups = rawGroups.enumerated().compactMap { index, item in
      let tags = item["tags"] as? [String] ?? []
      guard !tags.isEmpty else { return nil }
      return TagFilterGroup(
        id: index,
        title: item["title"] as? String ?? "",
        tags: tags,
        multi: item["multi"] as? Bool ?? true
      )
    }
    self.commit = commit
    _picked = State(initialValue: Set(args["selected"] as? [String] ?? []))
  }

  private func toggle(_ tag: String, in group: TagFilterGroup) {
    if picked.contains(tag) {
      picked.remove(tag)
    } else {
      if !group.multi {
        for existing in group.tags {
          picked.remove(existing)
        }
      }
      picked.insert(tag)
    }
  }

  private func orderedSelection() -> [String] {
    var ordered: [String] = []
    var seen: Set<String> = []
    for group in groups {
      for tag in group.tags where picked.contains(tag) && !seen.contains(tag) {
        ordered.append(tag)
        seen.insert(tag)
      }
    }
    for tag in picked.sorted() where !seen.contains(tag) {
      ordered.append(tag)
    }
    return ordered
  }

  @ViewBuilder private func tagPill(_ tag: String, in group: TagFilterGroup) -> some View {
    let selected = picked.contains(tag)
    let pillLabel = HStack(spacing: 5) {
      if selected {
        Image(systemName: "checkmark")
          .font(.system(size: 12, weight: .bold))
      }
      Text(tag)
        .font(VeneraTypeface.swiftFont(.subheadline).weight(selected ? .semibold : .regular))
        .lineLimit(1)
    }
    if selected {
      Button { toggle(tag, in: group) } label: { pillLabel }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .accessibilityAddTraits(.isSelected)
    } else {
      Button { toggle(tag, in: group) } label: { pillLabel }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
    }
  }

  var body: some View {
    NavigationStack {
      Group {
        if groups.isEmpty {
          VStack {
            Spacer(minLength: 32)
            Text(emptyText)
              .font(VeneraTypeface.swiftFont(.body))
              .foregroundStyle(.secondary)
              .multilineTextAlignment(.center)
              .padding(.horizontal, 24)
            Spacer(minLength: 32)
          }
        } else {
          ScrollView {
            VStack(alignment: .leading, spacing: 14) {
              if !subtitle.isEmpty {
                Text(subtitle)
                  .font(VeneraTypeface.swiftFont(.footnote))
                  .foregroundStyle(.secondary)
              }
              ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 8) {
                  if !group.title.isEmpty {
                    Text(group.title)
                      .font(VeneraTypeface.swiftFont(.subheadline).weight(.semibold))
                      .foregroundStyle(.secondary)
                  }
                  GlassEffectContainer(spacing: 8) {
                    FlowTagLayout(spacing: 8, runSpacing: 8) {
                      ForEach(Array(group.tags.enumerated()), id: \.offset) { item in
                        tagPill(item.element, in: group)
                      }
                    }
                  }
                }
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
          }
        }
      }
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button { commit(nil) } label: { Image(systemName: "xmark") }
            .accessibilityLabel(Text(closeLabel))
        }
        ToolbarItem(placement: .primaryAction) {
          Button(clearLabel) { picked.removeAll() }
            .disabled(picked.isEmpty)
        }
      }
      .safeAreaInset(edge: .bottom) {
        Button {
          commit(orderedSelection())
        } label: {
          Text(picked.isEmpty ? applyLabel : "\(applyLabel) (\(picked.count))")
            .font(VeneraTypeface.swiftFont(.body).weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
      }
    }
  }
}

@available(iOS 26.0, *)
final class GlassTagFilterHost: NSObject, UIAdaptivePresentationControllerDelegate {
  private weak var host: UIViewController?
  private var result: FlutterResult?
  private var closing = false

  static func show(_ args: [String: Any], on parent: UIViewController, result: @escaping FlutterResult) {
    let handler = GlassTagFilterHost()
    handler.result = result
    let root = NativeTagFilterSheet(args) { handler.close($0) }
    let host = UIHostingController(rootView: root)
    host.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    host.modalPresentationStyle = .pageSheet
    host.sheetPresentationController?.detents = [.medium(), .large()]
    host.sheetPresentationController?.prefersGrabberVisible = true
    host.presentationController?.delegate = handler
    handler.host = host
    parent.present(host, animated: true)
  }

  private func close(_ selected: [String]?) {
    guard !closing, let host else { return }
    closing = true
    host.dismiss(animated: true) { self.finish(selected) }
  }

  private func finish(_ selected: [String]?) {
    let send = result
    result = nil
    send?(selected)
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(nil)
  }
}
