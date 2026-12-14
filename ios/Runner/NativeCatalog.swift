import UIKit
import SwiftUI
import Flutter

// One host per catalog. No platform views or image requests per Flutter cell.
@available(iOS 26.0, *)
private final class CatalogState: ObservableObject {
  @Published var data: [String:Any] = [:]
  let channel: FlutterMethodChannel
  let cache = NSCache<NSString,UIImage>()
  init(_ channel: FlutterMethodChannel) {
    self.channel = channel
    cache.totalCostLimit = 32 * 1024 * 1024
  }
  func color(_ key:String, fallback:UIColor) -> UIColor {
    guard let number = data[key] as? NSNumber else { return fallback }
    let c = number.uint32Value
    return UIColor(red: CGFloat((c >> 16) & 255)/255, green: CGFloat((c >> 8) & 255)/255,
                   blue: CGFloat(c & 255)/255, alpha: 1)
  }
  var paper: UIColor { color("paper", fallback:.secondarySystemBackground) }
  var epoch: Int { data["epoch"] as? Int ?? 0 }
  var rows: [[String:Any]] { data["rows"] as? [[String:Any]] ?? [] }
  var books: [[String:Any]] { data["books"] as? [[String:Any]] ?? [] }
  func send(_ method: String, _ index: Int = 0, _ key: String = "", _ row: Int = -1) {
    channel.invokeMethod(method, arguments: ["epoch":epoch, "i":index, "key":key, "row":row])
  }
  func load(_ key: String, _ index: Int, completion: @escaping (UIImage?) -> Void) {
    if let image = cache.object(forKey:key as NSString) { completion(image); return }
    channel.invokeMethod("cover",arguments:["epoch":epoch,"i":index,"key":key]) { [weak self] value in
      guard let bytes = value as? FlutterStandardTypedData,
            let image = UIImage(data:bytes.data) else { completion(nil); return }
      self?.cache.setObject(image,forKey:key as NSString,cost:Int(image.size.width * image.size.height * 4))
      completion(image)
    }
  }
}

@available(iOS 26.0, *)
private struct FilterFlow: Layout {
  private func positions(_ width: CGFloat, _ views: Subviews) -> ([CGRect],CGFloat) {
    var x:CGFloat = 0, y:CGFloat = 0, line:CGFloat = 0
    var cells = [CGRect]()
    for view in views {
      let fit = view.sizeThatFits(ProposedViewSize(width:width, height:nil))
      let w = min(width,ceil(fit.width)), h = max(44,ceil(fit.height))
      if x > 0 && x+w > width { y += line+8; x = 0; line = 0 }
      cells.append(CGRect(x:x,y:y,width:w,height:h))
      x += w+8; line = max(line,h)
    }
    return (cells,y+line)
  }
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let proposed = proposal.width ?? 320
    let w:CGFloat = proposed.isFinite ? max(1,proposed) : 320
    return CGSize(width:w,height:positions(w,subviews).1)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (view,rect) in zip(subviews,positions(bounds.width,subviews).0) {
      view.place(at:CGPoint(x:bounds.minX+rect.minX,y:bounds.minY+rect.minY),anchor:.topLeading,proposal:ProposedViewSize(rect.size))
    }
  }
}

@available(iOS 26.0, *)
private struct GlassChoice: View {
  let title: String
  let selected: Bool
  let action: () -> Void
  @ViewBuilder var body: some View {
    let label = Text(title).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
      .fixedSize(horizontal:false,vertical:true).frame(minHeight:32)
    if selected {
      Button(action:action) { label }.buttonStyle(.glassProminent).accessibilityAddTraits(.isSelected)
    } else {
      Button(action:action) { label }.buttonStyle(.glass)
    }
  }
}

@available(iOS 26.0, *)
private struct CatalogBook: View {
  let model: CatalogState
  let index: Int
  let book: [String:Any]
  @State private var cover: UIImage?
  @State private var failed = false
  var key: String { book["key"] as? String ?? "" }
  var title: String { book["title"] as? String ?? "" }
  private func load() {
    if cover != nil { return }
    failed = false
    model.load(key,index) { image in cover = image; failed = image == nil }
  }
  var body: some View {
    VStack(alignment:.leading,spacing:6) {
      Rectangle().fill(.quaternary).aspectRatio(0.72,contentMode:.fit)
        .overlay {
          if let cover { Image(uiImage:cover).resizable().scaledToFill() }
          else if failed { Image(systemName:"photo").foregroundStyle(.secondary) }
          else { ProgressView().controlSize(.small) }
        }.clipped().clipShape(RoundedRectangle(cornerRadius:8))
        .overlay(alignment:.topLeading) {
          HStack(spacing:2) {
            if book["favorite"] as? Bool == true { Image(systemName:"bookmark.fill").foregroundStyle(.green) }
            if book["later"] as? Bool == true { Image(systemName:"clock.fill").foregroundStyle(.orange) }
            if book["collection"] as? Bool == true { Image(systemName:"folder.fill").foregroundStyle(.purple) }
          }.font(.caption).padding(3).shadow(radius:1)
        }
        .overlay(alignment:.bottomLeading) {
          if let note = book["note"] as? String, !note.isEmpty {
            Text(note).font(.caption2.weight(.semibold)).lineLimit(2).foregroundStyle(.white)
              .padding(4).background(.black.opacity(0.65),in:RoundedRectangle(cornerRadius:5)).padding(3)
          }
        }
      Text(title).font(.footnote.weight(.medium)).lineLimit(2,reservesSpace:true)
        .frame(maxWidth:.infinity,alignment:.leading)
    }.contentShape(Rectangle()).accessibilityElement(children:.combine)
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { model.send("open",index,key) }
      .accessibilityAction(named:Text("更多")) { model.send("menu",index,key) }
      .gesture(LongPressGesture(minimumDuration:0.5).exclusively(before:TapGesture()).onEnded { gesture in
        switch gesture {
        case .first: model.send("menu",index,key)
        case .second: model.send("open",index,key)
        }
      })
      .onAppear(perform:load)
  }
}

@available(iOS 26.0, *)
private struct LibraryList: View {
  @ObservedObject var model: CatalogState
  private func label(_ key:String) -> String { model.data[key] as? String ?? key }
  @ViewBuilder private func library(_ item:[String:Any], at index:Int) -> some View {
    let key = item["id"] as? String ?? ""
    let name = item["name"] as? String ?? ""
    let enabled = item["enabled"] as? Bool == true
    let toggle = Binding<Bool>(get:{ enabled },set:{ model.send($0 ? "enable":"disable",index,key) })
    VStack(alignment:.leading,spacing:8) {
      Button { model.send("browse",index,key) } label: {
        HStack {
          VStack(alignment:.leading,spacing:5) {
            Text(name).font(.headline)
            Text(item["host"] as? String ?? "").font(.subheadline).foregroundStyle(.secondary)
            Text(item["detail"] as? String ?? "").font(.footnote).foregroundStyle(.secondary)
          }.lineLimit(nil).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
          Spacer(minLength:4)
          Image(systemName:"chevron.forward").font(.footnote).foregroundStyle(.secondary)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      HStack(spacing:12) {
        Toggle(name,isOn:toggle).labelsHidden().accessibilityLabel(Text(name))
        Spacer()
        Button { model.send("edit",index,key) } label: { Image(systemName:"pencil").frame(width:24,height:32) }
          .buttonStyle(.glass).accessibilityLabel(Text(label("edit")))
        Button(role:.destructive) { model.send("delete",index,key) } label: {
          Image(systemName:"trash").foregroundStyle(.red).frame(width:24,height:32)
        }.buttonStyle(.glass).accessibilityLabel(Text(label("delete")))
      }
    }.padding(.vertical,6)
  }
  var body: some View {
    let libraries = model.rows
    NavigationStack {
      List {
        if libraries.isEmpty {
          ContentUnavailableView(label("empty"),systemImage:"books.vertical")
            .listRowBackground(Color.clear)
        } else {
          ForEach(libraries.indices,id:\.self) { i in
            library(libraries[i],at:i).id(libraries[i]["id"] as? String ?? String(i))
          }.onMove { indices, destination in
            guard indices.count == 1, let from = indices.first, libraries.indices.contains(from) else {return}
            model.send("move",from,libraries[from]["id"] as? String ?? "",destination > from ? destination-1 : destination)
          }
        }
      }.scrollContentBackground(.hidden).background(Color(uiColor:model.paper)).navigationTitle(label("title")).navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement:.topBarLeading) {
            Button { model.send("back") } label: { Image(systemName:"chevron.backward") }.accessibilityLabel(Text(label("back")))
          }
          if libraries.count > 1 { ToolbarItem(placement:.topBarTrailing) { EditButton() } }
          ToolbarItemGroup(placement:.topBarTrailing) {
            Button { model.send("refresh") } label: { Image(systemName:"arrow.clockwise") }.accessibilityLabel(Text(label("refresh")))
            Button { model.send("add") } label: { Image(systemName:"plus") }.accessibilityLabel(Text(label("add")))
          }
        }
    }
  }
}

@available(iOS 26.0, *)
private struct NativeScreen: View {
  @ObservedObject var model: CatalogState
  var body: some View {
    if model.data["screen"] as? String == "libraries" { LibraryList(model:model) }
    else if !model.data.isEmpty { CatalogScreen(model:model) }
    else { ProgressView() }
  }
}

@available(iOS 26.0, *)
private struct CatalogScreen: View {
  @ObservedObject var model: CatalogState
  @Environment(\.dynamicTypeSize) private var size
  private var sources: [String] { model.data["sources"] as? [String] ?? [] }
  private var busy: Bool { model.data["loading"] as? Bool == true }
  private var message: String? { model.data["error"] as? String }
  @ViewBuilder private func filters(_ row: [String:Any], at r: Int) -> some View {
    let labels = row["labels"] as? [String] ?? []
    let selected = row["selected"] as? [Int] ?? []
    let expanded = row["expanded"] as? Bool == true
    let title = row["title"] as? String ?? ""
    let visible = labels.indices.filter { expanded || labels.count <= 10 || $0 < 9 || selected.contains($0) }
    VStack(alignment:.leading, spacing:6) {
      HStack {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
        Spacer()
        if labels.count > 10 {
          Button { model.send("expand",0,title,r) } label: {
            Label(expanded ? "收起" : "展开",systemImage: expanded ? "chevron.up" : "chevron.down")
              .font(.subheadline).frame(minHeight:32)
          }.buttonStyle(.glass)
        }
      }
      GlassEffectContainer(spacing:5) {
        FilterFlow {
          ForEach(visible,id:\.self) { i in
            GlassChoice(title: labels[i],selected:selected.contains(i)) {
              model.send("filter",i,title,r)
            }.accessibilityIdentifier("filter-\(r)-\(i)")
          }
        }
      }
    }.padding(.horizontal,16)
  }
  @ViewBuilder private var footer: some View {
    if busy { ProgressView().padding() }
    else if let error = message {
      Text(error).font(.footnote).foregroundStyle(.secondary).padding(.horizontal,16)
      Button("重试") { model.send("retry") }.buttonStyle(.glass)
    } else if model.data["more"] as? Bool == true {
      Button("加载更多") { model.send("more") }.buttonStyle(.glass)
    } else if model.books.isEmpty { Text(sources.isEmpty ? "暂无可用漫画源" : "没有结果").foregroundStyle(.secondary) }
    else { Text("没有更多了").font(.footnote).foregroundStyle(.secondary) }
  }
  private var grid: some View {
    let books = model.books
    let columns = Array(repeating:GridItem(.flexible(minimum:0),spacing:8,alignment:.top),count:size.isAccessibilitySize ? 2 : 4)
    return LazyVGrid(columns:columns,alignment:.leading,spacing:14) {
      ForEach(books.indices,id:\.self) { i in
        CatalogBook(model:model,index:i,book:books[i]).id(books[i]["key"] as? String ?? String(i))
          .onAppear {
            if i == max(0,books.count-5), !busy, message == nil, model.data["more"] as? Bool == true {
              model.send("more")
            }
          }
      }
    }.padding(.horizontal,12)
  }
  var body: some View {
    ScrollViewReader { reader in
      ScrollView {
        LazyVStack(spacing:16) {
          let sources = self.sources
          if sources.count > 1 {
            ScrollView(.horizontal,showsIndicators:false) {
              GlassEffectContainer(spacing:5) {
                HStack(spacing:10) {
                  ForEach(sources.indices,id:\.self) { i in
                    GlassChoice(title:sources[i],selected:i == (model.data["source"] as? Int)) {
                      model.send("source",i,sources[i])
                    }.accessibilityIdentifier("source-\(i)")
                  }
                }.padding(.horizontal,16).padding(.vertical,6)
              }
            }.id("top")
          }
          let groups = model.rows
          ForEach(groups.indices,id:\.self) { i in filters(groups[i],at:i) }
          if let text = model.data["summary"] as? String, !text.isEmpty {
            Text(text).font(.footnote).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,16)
          }
          grid
          footer
        }.padding(.top,8).padding(.bottom,CGFloat((model.data["inset"] as? NSNumber)?.doubleValue ?? 104))
      }.onChange(of:model.data["source"] as? Int) { _,_ in reader.scrollTo("top",anchor:.top) }
    }.background(Color(uiColor:model.paper)).tint(Color(uiColor:model.color("accent",fallback:.systemBlue)))
  }
}

@available(iOS 26.0, *)
private final class CatalogContainer: UIView {
  let host: UIHostingController<NativeScreen>
  init(_ frame:CGRect, _ model:CatalogState) {
    host = UIHostingController(rootView:NativeScreen(model:model))
    super.init(frame:frame)
    host.safeAreaRegions = .container
    backgroundColor = .secondarySystemBackground
    isOpaque = true
    clipsToBounds = true
  }
  required init?(coder:NSCoder) { fatalError() }
  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil {
      if host.parent != nil {
        host.willMove(toParent:nil); host.view.removeFromSuperview(); host.removeFromParent()
      }
      return
    }
    var r:UIResponder? = next
    while let parent = r {
      if let vc = parent as? UIViewController {
        if host.parent == nil {
          vc.addChild(host); host.view.frame = bounds; addSubview(host.view); host.didMove(toParent:vc)
        }
        return
      }
      r = parent.next
    }
  }
  override func layoutSubviews() { super.layoutSubviews(); host.view.frame = bounds }
}

@available(iOS 26.0, *)
final class CatalogPlatformView: NSObject, FlutterPlatformView {
  private let model:CatalogState
  private let root:CatalogContainer
  init(_ frame:CGRect,_ id:Int64,_ messenger:FlutterBinaryMessenger) {
    let bridge = FlutterMethodChannel(name:"venera/catalog/\(id)",binaryMessenger:messenger)
    let state = CatalogState(bridge)
    model = state
    root = CatalogContainer(frame,state)
    super.init()
    bridge.setMethodCallHandler { [weak self] call,result in
      guard let self, call.method == "snapshot", let data = call.arguments as? [String:Any] else {
        result(FlutterMethodNotImplemented);return
      }
      self.root.overrideUserInterfaceStyle = data["dark"] as? Bool == true ? .dark : .light
      self.root.host.overrideUserInterfaceStyle = self.root.overrideUserInterfaceStyle
      self.model.data = data
      self.root.backgroundColor = self.model.paper
      self.root.host.view.backgroundColor = self.model.paper
      self.root.host.view.isOpaque = true
      result(nil)
    }
  }
  func view() -> UIView { root }
  deinit { model.channel.setMethodCallHandler(nil) }
}
