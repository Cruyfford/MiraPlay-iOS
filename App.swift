import SwiftUI
import WebKit
import AVKit

@main struct MiraPlay: App {
    @StateObject private var model = Library()
    var body: some Scene {
        WindowGroup {
            Root(model:model).preferredColorScheme(.dark)
                .environment(\.layoutDirection,.rightToLeft).tint(.mint)
        }
    }
}

struct Movie: Identifiable {
    let url: URL
    var id: URL { url }
    var label: String { url.deletingPathExtension().lastPathComponent }
}

final class Library: NSObject, ObservableObject, WKNavigationDelegate {
    let browser: WKWebView
    let folder = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0]
    @Published var movies:[Movie] = []
    @Published var busy = false
    @Published var message:String?
    @Published var progress:Double = 0
    private var active:URLSessionDownloadTask?
    private var observation:NSKeyValueObservation?
    private var token = UUID()
    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        browser = WKWebView(frame:.zero,configuration:config)
        super.init()
        browser.navigationDelegate = self
        browser.allowsBackForwardNavigationGestures = true
        refresh()
        open("https://kawaiianime.cc/browse")
    }
    func open(_ address:String) {
        guard let url = URL(string:address) else {return}
        browser.load(URLRequest(url:url))
    }
    func webView(_ webView:WKWebView, decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void) {
        if action.targetFrame?.isMainFrame == false {decisionHandler(.allow);return}
        let url = action.request.url
        let ok = url?.scheme == "https" && ["kawaiianime.cc","www.kawaiianime.cc"].contains(url?.host ?? "")
        decisionHandler(ok ? .allow : .cancel)
    }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error) {
        if (error as NSError).code != NSURLErrorCancelled { message = error.localizedDescription }
    }
    func refresh() {
        do {
            movies = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)
                .filter{["mp4","mov","m4v"].contains($0.pathExtension.lowercased())}
                .sorted{$0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending}
                .map{Movie(url:$0)}
        } catch {message = error.localizedDescription}
    }
    func remove(_ movie:Movie) {
        do {try FileManager.default.removeItem(at:movie.url); refresh()} catch {message = error.localizedDescription}
    }
    func save() {
        guard !busy else {return}
        guard let file = Bundle.main.url(forResource:"player",withExtension:"js"),let script = try? String(contentsOf:file,encoding:.utf8) else {message="ملف المشغّل مفقود";return}
        busy = true
        progress = 0
        let id = UUID()
        token = id
        browser.evaluateJavaScript(script) { [weak self] value, error in
            guard let self = self, self.token == id else {return}
            guard let info = value as? [String:Any], let title = info["title"] as? String,
                  let str = info["link"] as? String, let url = URL(string:str),
                  url.scheme == "https", ["video.kawaii-anime.com","kawaiianime.cc","www.kawaiianime.cc"].contains(url.host ?? "") else {
                self.finish("شغّل الحلقة ثم أعد المحاولة. البث المجزّأ أو المحمي والمشغلات المضمّنة غير مدعومة.");return
            }
            let name = String(title.components(separatedBy:CharacterSet(charactersIn:"/:\\").union(.controlCharacters)).joined(separator:"-").prefix(70)).trimmingCharacters(in:CharacterSet(charactersIn:". "))
            let path = self.folder.appendingPathComponent(name.isEmpty ? "Episode-"+id.uuidString : name).appendingPathExtension("mp4")
            if FileManager.default.fileExists(atPath:path.path) {self.finish("الحلقة محفوظة مسبقًا");return}
            let download = URLSession.shared.downloadTask(with:url) { [weak self] tmp,response,err in
                let stage = FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString+".mp4")
                do {
                    if let err = err {throw err}
                    guard let tmp = tmp, let http = response as? HTTPURLResponse, http.statusCode == 200,
                          ["video/mp4","application/octet-stream","video/x-m4v"].contains(http.mimeType ?? "") else {throw URLError(.badServerResponse)}
                    try FileManager.default.moveItem(at:tmp,to:stage)
                } catch {
                    DispatchQueue.main.async { [weak self] in if let self = self, self.token == id {self.finish("تعذّر التنزيل. "+error.localizedDescription)} }
                    return
                }
                Task { @MainActor [weak self] in
                    defer {try? FileManager.default.removeItem(at:stage)}
                    guard let self = self,self.token == id else {return}
                    do {
                        let asset = AVURLAsset(url:stage)
                        let tracks = try await asset.loadTracks(withMediaType:.video)
                        let duration = try await asset.load(.duration)
                        guard self.token == id else {return}
                        guard !tracks.isEmpty, duration.seconds > 0 else {throw URLError(.cannotDecodeContentData)}
                        try FileManager.default.moveItem(at:stage,to:path)
                        self.refresh(); self.finish("تم حفظ الحلقة في التنزيلات")
                    } catch { if self.token == id {self.finish(error.localizedDescription)} }
                }
            }
            self.active = download
            self.observation = download.progress.observe(\.fractionCompleted,options:[.new]) { [weak self] p,_ in
                let f = p.fractionCompleted
                DispatchQueue.main.async { [weak self] in if self?.token == id {self?.progress = min(1,max(0,f))} }
            }
            download.resume()
        }
    }
    func finish(_ note:String?) {token = UUID(); busy = false; active = nil; observation = nil; message = note}
    func cancel() {active?.cancel(); finish(nil)}
}

struct Site:UIViewRepresentable {
    let browser:WKWebView
    func makeUIView(context:Context)->WKWebView {browser}
    func updateUIView(_ uiView:WKWebView,context:Context){}
}
struct Watch:View {
    @State private var player:AVPlayer
    @Environment(\.dismiss) private var dismiss
    init(movie:Movie){_player = State(initialValue:AVPlayer(url:movie.url))}
    var body:some View {
        VStack { HStack{Button("إغلاق"){dismiss()};Spacer()}.padding()
            VideoPlayer(player:player).onAppear{player.play()}.onDisappear{player.pause()}
        }.background(Color.black)
    }
}
struct Root:View {
    @ObservedObject var model:Library
    @State private var selected:Movie?
    @State private var deletion:Movie?
    var body:some View {
        VStack(spacing:0) {
            if model.busy {
                HStack {
                    Text("حفظ الحلقة").font(.caption)
                    if model.progress > 0 {ProgressView(value:model.progress)} else {ProgressView(); Spacer()}
                    Button("إلغاء"){model.cancel()}
                }.padding()
            }
            TabView {
                VStack(spacing:0){
                    HStack(spacing:16){
                        Button { model.browser.goBack() } label:{Image(systemName:"chevron.forward")}.accessibilityLabel("رجوع")
                        Button {model.open("https://kawaiianime.cc/browse")} label:{Image(systemName:"square.grid.2x2")}.accessibilityLabel("الأنميات")
                        Button {model.browser.reload()} label:{Image(systemName:"arrow.clockwise")}.accessibilityLabel("تحديث")
                        Button {model.open("https://kawaiianime.cc/watch/206814?num=11&hi=dragon-ball-super-1692")} label:{Image(systemName:"star.fill")}.accessibilityLabel("دراغون بول الحلقة 11")
                        Spacer()
                        Button {model.save()} label:{Label("حفظ الحلقة",systemImage:"arrow.down.circle.fill")}.buttonStyle(.borderedProminent).disabled(model.busy)
                    }.padding(.horizontal).padding(.vertical,8)
                    Site(browser:model.browser).environment(\.layoutDirection,.leftToRight)
                }.tabItem{Label("استكشاف",systemImage:"play.rectangle")}
                NavigationStack {
                    List {
                        if model.movies.isEmpty {Text("شغّل الحلقة من استكشاف واضغط حفظ الحلقة. أبقِ التطبيق مفتوحًا حتى يكتمل التنزيل.").foregroundStyle(.secondary)}
                        ForEach(model.movies){movie in
                            HStack{
                                Button {selected=movie} label:{Label(movie.label,systemImage:"play.circle.fill")}.buttonStyle(.borderless)
                                Spacer()
                                ShareLink(item:movie.url){Image(systemName:"square.and.arrow.up")}.buttonStyle(.borderless)
                            }.swipeActions{Button("حذف",role:.destructive){deletion=movie}}
                        }
                    }.navigationTitle("التنزيلات").onAppear{model.refresh()}
                }.tabItem{Label("التنزيلات",systemImage:"arrow.down.circle")}
            }
        }.fullScreenCover(item:$selected){Watch(movie:$0)}
        .alert("MiraPlay",isPresented:Binding(get:{model.message != nil},set:{if !$0 {model.message=nil}})){Button("حسنًا",role:.cancel){}} message:{Text(model.message ?? "")}
        .confirmationDialog("حذف الحلقة من الجهاز؟",isPresented:Binding(get:{deletion != nil},set:{if !$0 {deletion=nil}}),presenting:deletion){m in Button("حذف",role:.destructive){model.remove(m)}}
    }
}
