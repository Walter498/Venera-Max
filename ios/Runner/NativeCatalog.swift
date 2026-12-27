import UIKit
import SwiftUI
import Flutter
import ImageIO

// One host per catalog. No platform views or image requests per Flutter cell.
@available(iOS 26.0, *)
private final class CatalogState: ObservableObject {
  @Published var data: [String:Any] = [:]
  let channel: FlutterMethodChannel
  let cache = NSCache<NSString,UIImage>()
  private let decodeQueue = DispatchQueue(label: "venera.catalog.cover.decode", qos: .userInitiated, attributes: .concurrent)
  init(_ channel: FlutterMethodChannel) {
    self.channel = channel
    cache.totalCostLimit = 64 * 1024 * 1024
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
  private static func decodeThumbnail(source: CGImageSource, maxPixel: CGFloat = 360) -> UIImage? {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixel,
    ]
    if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
      return UIImage(cgImage: cgImage)
    }
    return nil
  }
  func load(_ key: String, _ index: Int, completion: @escaping (UIImage?) -> Void) {
    if let image = cache.object(forKey:key as NSString) { completion(image); return }
    channel.invokeMethod("cover",arguments:["epoch":epoch,"i":index,"key":key]) { [weak self] value in
      guard let self else { completion(nil); return }
      if let path = value as? String, !path.isEmpty {
        self.decodeQueue.async { [weak self] in
          let url = URL(fileURLWithPath: path)
          let image: UIImage?
          if let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
            image = Self.decodeThumbnail(source: source) ?? UIImage(contentsOfFile: path)
          } else {
            image = UIImage(contentsOfFile: path)
          }
          DispatchQueue.main.async {
            if let image {
              self?.cache.setObject(image, forKey: key as NSString, cost: Int(image.size.width * image.size.height * 4))
            }
            completion(image)
          }
        }
        return
      }
      guard let bytes = value as? FlutterStandardTypedData else { completion(nil); return }
      let raw = bytes.data
      self.decodeQueue.async { [weak self] in
        let image: UIImage?
        if let source = CGImageSourceCreateWithData(raw as CFData, nil) {
          image = Self.decodeThumbnail(source: source) ?? UIImage(data: raw)
        } else {
          image = UIImage(data: raw)
        }
        DispatchQueue.main.async {
          if let image {
            self?.cache.setObject(image, forKey: key as NSString, cost: Int(image.size.width * image.size.height * 4))
          }
          completion(image)
        }
      }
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
      if x > 0 && x+w > width { y += line+5; x = 0; line = 0 }
      cells.append(CGRect(x:x,y:y,width:w,height:h))
      x += w+5; line = max(line,h)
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
    let label = HStack(spacing: 4) {
      if selected { Image(systemName: "checkmark").font(VeneraTypeface.swiftFont(.caption).weight(.bold)) }
      Text(title).font(.system(size:14,weight:selected ? .semibold : .medium))
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }.frame(minHeight:24)
    if selected {
      Button(action: action) { label.foregroundStyle(.white) }
        .buttonStyle(.glassProminent).tint(Color(red: 0.0, green: 0.32, blue: 0.70))
        .accessibilityAddTraits(.isSelected)
    } else {
      Button(action: action) { label.foregroundStyle(.primary) }.buttonStyle(.glass)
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
          }.font(VeneraTypeface.swiftFont(.caption)).padding(3).shadow(radius:1)
        }
        .overlay(alignment:.bottomLeading) {
          if let note = book["note"] as? String, !note.isEmpty {
            Text(note).font(VeneraTypeface.swiftFont(.caption2).weight(.semibold)).lineLimit(2).foregroundStyle(.white)
              .padding(4).background(.black.opacity(0.65),in:RoundedRectangle(cornerRadius:5)).padding(3)
          }
        }
      Text(title).font(VeneraTypeface.swiftFont(.footnote).weight(.medium)).lineLimit(2,reservesSpace:true)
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
            Text(name).font(VeneraTypeface.swiftFont(.headline))
            Text(item["host"] as? String ?? "").font(VeneraTypeface.swiftFont(.subheadline)).foregroundStyle(.secondary)
            Text(item["detail"] as? String ?? "").font(VeneraTypeface.swiftFont(.footnote)).foregroundStyle(.secondary)
          }.lineLimit(nil).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
          Spacer(minLength:4)
          Image(systemName:"chevron.forward").font(VeneraTypeface.swiftFont(.footnote)).foregroundStyle(.secondary)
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
    if model.data["screen"] as? String == "home" { HomeFeedScreen(model:model) }
    else if model.data["screen"] as? String == "detailControls" { DetailControlScreen(model:model) }
    else if model.data["screen"] as? String == "libraries" { LibraryList(model:model) }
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
        Text(title).font(VeneraTypeface.swiftFont(.subheadline).weight(.semibold)).foregroundStyle(.secondary)
        Spacer()
        if labels.count > 10 {
          Button { model.send("expand",0,title,r) } label: {
            Label(expanded ? "收起" : "展开",systemImage: expanded ? "chevron.up" : "chevron.down")
              .font(VeneraTypeface.swiftFont(.subheadline)).frame(minHeight:32)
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
      Text(error).font(VeneraTypeface.swiftFont(.footnote)).foregroundStyle(.secondary).padding(.horizontal,16)
      Button("重试") { model.send("retry") }.buttonStyle(.glass)
    } else if model.data["more"] as? Bool == true {
      Button("加载更多") { model.send("more") }.buttonStyle(.glass)
    } else if model.books.isEmpty { Text(sources.isEmpty ? "暂无可用漫画源" : "没有结果").foregroundStyle(.secondary) }
    else { Text("没有更多了").font(VeneraTypeface.swiftFont(.footnote)).foregroundStyle(.secondary) }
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
            Text(text).font(VeneraTypeface.swiftFont(.footnote)).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,16)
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
      self.root.host.safeAreaRegions = data["screen"] as? String == "detailControls" ? [] : .container
      VeneraTypeface.update(data)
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


@available(iOS 26.0, *)
private struct HomeFeedScreen: View {
  @ObservedObject var model: CatalogState
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var expandedSections = Set<String>()
  private var sections: [[String:Any]] { model.data["sections"] as? [[String:Any]] ?? [] }
  private var sources: [String] { model.data["sources"] as? [String] ?? [] }
  @ViewBuilder private func books(_ section: [String:Any]) -> some View {
    let indices = section["indices"] as? [Int] ?? []
    let rows = model.books
    let available = rows.indices.filter { indices.contains(rows[$0]["sourceIndex"] as? Int ?? -1) }
    let ranks = Dictionary(indices.enumerated().map { ($1,$0) }, uniquingKeysWith: { first,_ in first })
    let ordered = available.sorted {
      (ranks[rows[$0]["sourceIndex"] as? Int ?? -1] ?? 0) <
      (ranks[rows[$1]["sourceIndex"] as? Int ?? -1] ?? 0)
    }
    let columns = Array(repeating:GridItem(.flexible(minimum:0),spacing:8,alignment:.top),count:typeSize.isAccessibilitySize ? 2 : 4)
    LazyVGrid(columns:columns,alignment:.leading,spacing:8) {
      ForEach(ordered,id:\.self) { index in
        CatalogBook(model:model,index:index,book:rows[index]).id(rows[index]["key"] as? String ?? String(index))
      }
    }
  }
  @ViewBuilder private func section(_ data: [String:Any], index: Int) -> some View {
    let id = data["id"] as? String ?? ""
    VStack(alignment:.leading,spacing:6) {
      if data["launch"] as? Bool == true {
        Button {
          if (data["indices"] as? [Int] ?? []).isEmpty { model.send("launch",0,id,index) }
          else if expandedSections.contains(id) { expandedSections.remove(id) }
          else { expandedSections.insert(id) }
        } label: {
          HStack { Text(data["title"] as? String ?? ""); Spacer();
            Image(systemName:(data["indices"] as? [Int] ?? []).isEmpty ? "chevron.right" : expandedSections.contains(id) ? "chevron.up" : "chevron.down") }
            .font(VeneraTypeface.swiftFont(.headline)).foregroundStyle(.primary).frame(minHeight:34)
        }.buttonStyle(.glass)
      } else {
        Text(data["title"] as? String ?? "").font(VeneraTypeface.swiftFont(.title3).weight(.semibold))
      }
      if let labels = data["weekdays"] as? [String], !labels.isEmpty {
        ScrollView(.horizontal,showsIndicators:false) {
          GlassEffectContainer(spacing:8) {
            HStack(spacing:10) {
              ForEach(labels.indices,id:\.self) { i in
                GlassChoice(title:labels[i],selected:i == (data["weekday"] as? Int)) {
                  model.send("weekday",i,id,index)
                }
              }
            }.padding(.vertical,5)
          }
        }
      }
      if data["launch"] as? Bool != true || expandedSections.contains(id) {
        books(data)
        if data["launch"] as? Bool == true {
          GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
              if id == "history" {
                Button { model.send("launch", 0, "readingStatistics", index) } label: {
                  Label(model.data["statsLabel"] as? String ?? "阅读统计", systemImage: "chart.bar")
                    .font(VeneraTypeface.swiftFont(.subheadline).weight(.medium))
                }.buttonStyle(.glass)
              }
              Button(model.data["moreLabel"] as? String ?? "查看更多") { model.send("launch",0,id,index) }.buttonStyle(.glass)
            }
          }
        }
      }
      if data["actions"] as? Bool == true {
        GlassEffectContainer(spacing:12) {
          ViewThatFits(in:.horizontal) {
            HStack(spacing:12) { sectionActions(id,index) }
            VStack(spacing:10) { sectionActions(id,index) }
          }
        }
      }
    }.padding(.horizontal,14)
  }
  @ViewBuilder private func sectionActions(_ id:String,_ index:Int) -> some View {
    Button { model.send("shuffle",0,id,index) } label: {
      Label(model.data["shuffleLabel"] as? String ?? "换一换",systemImage:"arrow.triangle.2.circlepath")
        .font(VeneraTypeface.swiftFont(.body).weight(.medium)).frame(maxWidth:.infinity,minHeight:34)
    }.buttonStyle(.glass)
    Button { model.send("sectionMore",0,id,index) } label: {
      Label(model.data["moreLabel"] as? String ?? "查看更多",systemImage:"chevron.right")
        .font(VeneraTypeface.swiftFont(.body).weight(.medium)).frame(maxWidth:.infinity,minHeight:34)
    }.buttonStyle(.glass)
  }
  var body: some View {
    ScrollViewReader { reader in
      ScrollView {
        VStack(alignment:.leading,spacing:8) {
          HStack(spacing:10) {
            Button { model.send("search") } label: {
              Label(model.data["searchLabel"] as? String ?? "搜索",systemImage:"magnifyingglass")
                .frame(maxWidth:.infinity,minHeight:36,alignment:.leading).padding(.horizontal,8)
            }.buttonStyle(.glass)
            if model.data["hasSync"] as? Bool == true {
              Button { model.send("sync") } label: {
                if model.data["syncBusy"] as? Bool == true { ProgressView().frame(width:28,height:36) }
                else { Image(systemName:"arrow.triangle.2.circlepath").frame(width:28,height:36) }
              }.buttonStyle(.glass).disabled(model.data["syncBusy"] as? Bool == true)
                .accessibilityLabel(Text(model.data["syncLabel"] as? String ?? "同步"))
            }
            Button { model.send("edit") } label: {
              Image(systemName:"slider.horizontal.3").frame(width:28,height:36)
            }.buttonStyle(.glass).accessibilityLabel(Text("编辑首页"))
          }.padding(.horizontal,14).id("homeTop")
          if model.data["showSources"] as? Bool != false { HStack(spacing:6) {
            ScrollView(.horizontal,showsIndicators:false) {
              GlassEffectContainer(spacing:6) {
                HStack(spacing:10) {
                  let labels = self.sources
                  ForEach(labels.indices,id:\.self) { i in
                    GlassChoice(title:labels[i],selected:i == (model.data["source"] as? Int)) {
                      model.send("source",i,labels[i])
                    }
                  }
                }.padding(.leading,14).padding(.trailing,20).padding(.vertical,5)
              }
            }
            .mask(
              HStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                  .frame(width: 20)
              }
            )
            Button { model.send("refresh") } label: {
              Image(systemName:"arrow.clockwise").frame(width:28,height:36)
            }.buttonStyle(.glass).padding(.trailing,14).accessibilityLabel(Text("刷新"))
          }}
          if model.data["loading"] as? Bool == true { ProgressView().frame(maxWidth:.infinity).padding() }
          if let error = model.data["error"] as? String {
            Text(error).font(VeneraTypeface.swiftFont(.footnote)).foregroundStyle(.secondary).padding(.horizontal,16)
            Button("重试") { model.send("refresh") }.buttonStyle(.glass).padding(.horizontal,16)
          }
          let groups = self.sections
          ForEach(groups.indices,id:\.self) { i in section(groups[i],index:i) }
          if groups.isEmpty && model.data["loading"] as? Bool != true {
            Text(model.data["emptyLabel"] as? String ?? "暂无内容").foregroundStyle(.secondary).padding()
          }
        }.padding(.top,8).padding(.bottom,CGFloat((model.data["inset"] as? NSNumber)?.doubleValue ?? 104) + 12)
      }.onChange(of:model.data["source"] as? Int) { _,_ in reader.scrollTo("homeTop",anchor:.top) }
    }.background(Color(uiColor:model.paper))
  }
}

@available(iOS 26.0, *)
private struct NativeToolButton: View {
  let model: CatalogState
  let data: [String:Any]
  let index: Int
  private var id: String { data["id"] as? String ?? "" }
  private var enabled: Bool { data["enabled"] as? Bool ?? true }
  private var primary: Bool { data["primary"] as? Bool == true }
  private var selected: Bool { data["selected"] as? Bool == true }
  private var hasHold: Bool { data["hold"] as? Bool == true }
  @ViewBuilder private var label: some View {
    HStack(spacing:6) {
      if data["loading"] as? Bool == true { ProgressView().controlSize(.small) }
      else if let icon = data["icon"] as? String { Image(systemName:icon) }
      Text(data["title"] as? String ?? "").lineLimit(2).fixedSize(horizontal:false,vertical:true)
      if selected && !primary { Image(systemName:"checkmark").font(VeneraTypeface.swiftFont(.caption).weight(.bold)) }
    }.font(VeneraTypeface.swiftFont(.subheadline).weight(.medium)).frame(minHeight:32).padding(.horizontal,2)
  }
  @ViewBuilder private var control: some View {
    if primary {
      Button { model.send("tool",index,id) } label: { label.foregroundStyle(.white) }
        .buttonStyle(.glassProminent).tint(Color(red:0,green:0.32,blue:0.70))
    } else {
      Button { model.send("tool",index,id) } label: { label.foregroundStyle(.primary) }.buttonStyle(.glass)
    }
  }
  var body: some View {
    if hasHold {
      control.disabled(!enabled).accessibilityAddTraits(selected ? .isSelected : [])
        .highPriorityGesture(LongPressGesture(minimumDuration:0.5).exclusively(before:TapGesture()).onEnded { gesture in
          guard enabled else { return }
          switch gesture {
          case .first: model.send("toolHold",index,id)
          case .second: model.send("tool",index,id)
          }
        })
        .accessibilityAction { if enabled { model.send("tool",index,id) } }
        .accessibilityAction(named:Text("更多")) { if enabled { model.send("toolHold",index,id) } }
    } else { control.disabled(!enabled).accessibilityAddTraits(selected ? .isSelected : []) }
  }
}

@available(iOS 26.0, *)
private struct DetailControlScreen: View {
  @ObservedObject var model: CatalogState
  private var rows: [[String:Any]] { model.data["tools"] as? [[String:Any]] ?? [] }
  var body: some View {
    let tools = self.rows
    ScrollView {
      VStack(alignment:.leading,spacing:8) {
        GlassEffectContainer(spacing:8) {
          FilterFlow {
            ForEach(tools.indices,id:\.self) { i in NativeToolButton(model:model,data:tools[i],index:i) }
          }
        }
      }.padding(.horizontal,12).padding(.vertical,8)
        .frame(maxWidth:.infinity,alignment:.leading)
        .fixedSize(horizontal:false,vertical:true)
        .onGeometryChange(for:CGFloat.self,of:{ $0.size.height }) { height in
          if height.isFinite && height > 0 {
            let maximum = (model.data["maxControlHeight"] as? NSNumber)?.doubleValue ?? 280
            model.channel.invokeMethod("height",arguments:["epoch":model.epoch,"height":min(Double(height),maximum)])
          }
        }
    }.scrollBounceBehavior(.basedOnSize).background(Color(uiColor:model.paper))
  }
}
