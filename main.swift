import SwiftUI
import AppKit

let defaults = UserDefaults.standard
class Model: NSObject, ObservableObject, NSApplicationDelegate {
 @Published var folder = defaults.string(forKey:"folder") ?? ""
 @Published var busy=false
 @Published var beside=false
 @Published var trash = defaults.bool(forKey:"trashVerifiedZIPs") {
   didSet { defaults.set(trash, forKey:"trashVerifiedZIPs") }
 }
 @Published var status=""
 @Published var results=[URL]()
 var window:NSWindow!
 var pending=[URL]()
 func applicationDidFinishLaunching(_ notification:Notification){
   let menu=NSMenu()
   let sub=NSMenu()
   let root=NSMenuItem();menu.addItem(root);root.submenu=sub
   sub.addItem(withTitle:"온집 종료",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
   NSApp.mainMenu=menu
   NSApp.servicesProvider=self
   NSUpdateDynamicServices()
   window=NSWindow(contentRect:NSRect(x:0,y:0,width:540,height:530),styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
   window.titlebarAppearsTransparent=true
   window.isReleasedWhenClosed=false
   window.contentView=NSHostingView(rootView:Home(m:self))
   window.center()
   show()
   if !pending.isEmpty {let p=pending;pending=[];start(p)}
 }
 func show(){window?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true)}
 func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{show();return true}
 func application(_ application:NSApplication,open urls:[URL]){start(urls)}
 @objc func makeZip(_ board:NSPasteboard,userData:String?,error:AutoreleasingUnsafeMutablePointer<NSString?>){
   start(read(board))
 }
 func choose(){
   let p=NSOpenPanel();p.canChooseFiles=false;p.canChooseDirectories=true;p.canCreateDirectories=true;p.prompt="여기에 저장"
   if p.runModal() == .OK,let u=p.url {folder=u.path;defaults.set(folder,forKey:"folder")}
 }
 func pick(){
   let p=NSOpenPanel();p.canChooseDirectories=true;p.allowsMultipleSelection=true
   if p.runModal() == .OK {start(p.urls)}
 }
 func start(_ files:[URL]){
   guard window != nil else {pending += files;return}
   show()
   guard !busy,!files.isEmpty else {NSSound.beep();return}
   if folder.isEmpty && !beside {choose();if folder.isEmpty{return}}
   let out=beside ? files[0].deletingLastPathComponent().path : folder
   if beside && files.contains(where:{$0.deletingLastPathComponent().path != out}) {status="같은 폴더에 있는 항목만 선택해 주세요.";return}
   let fm=FileManager.default
   let originals:[(URL,NSDictionary)] = trash ? files.compactMap { src in
     guard src.pathExtension.lowercased()=="zip",
       let attrs=try? fm.attributesOfItem(atPath:src.path),
       attrs[.type] as? FileAttributeType == .typeRegular else {return nil}
     return (src,attrs as NSDictionary)
   } : []
   busy=true;results=[];status="압축 후 파일별 무결성을 확인하고 있어요."
   let args=["-I","-S","-B",Bundle.main.path(forResource:"convert",ofType:"py")!,out]+files.map{$0.path}
   DispatchQueue.global().async {
     let proc=Process(),pipe=Pipe(),err=Pipe()
     proc.executableURL=URL(fileURLWithPath:Bundle.main.resourcePath!+"/runtime/bin/python3.13");proc.arguments=args
     proc.standardOutput=pipe;proc.standardError=err
     let group=DispatchGroup()
     let data=NSMutableData()
     do{
       try proc.run()
       group.enter()
       DispatchQueue.global().async {data.append(err.fileHandleForReading.readDataToEndOfFile());group.leave()}
       let output=String(decoding:pipe.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self)
       proc.waitUntilExit();group.wait()
       let urls=output.split(separator:"\0").map{URL(fileURLWithPath:String($0))}
       let msg=proc.terminationStatus==0 ? "" : String(decoding:data as Data,as:UTF8.self)
       DispatchQueue.main.async {
         self.busy=false; self.results=urls
         self.status=msg.isEmpty ? "검증 완료  ·  "+urls.map{$0.lastPathComponent}.joined(separator:", ") : msg
         if !originals.isEmpty && proc.terminationStatus==0 && urls.count >= originals.count {
           var moved=0
           for ((src,before),dest) in zip(originals,urls) {
             do {
               let after=try fm.attributesOfItem(atPath:src.path) as NSDictionary
               guard before==after, fm.fileExists(atPath:dest.path) else {continue}
               try fm.trashItem(at:src,resultingItemURL:nil)
               moved+=1
             } catch {continue}
           }
           self.status="검증 완료 · 원본 ZIP "+String(moved)+"개 휴지통 이동"
           if moved < originals.count {self.status+=" · "+String(originals.count-moved)+"개 유지"}
         }
       }
     }catch{DispatchQueue.main.async{self.busy=false;self.status=error.localizedDescription}}
   }
 }
 func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {busy ? .terminateCancel : .terminateNow}
}
func read(_ p:NSPasteboard)->[URL]{
 let urls=p.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL] ?? []
 return urls.isEmpty ? (p.propertyList(forType:NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] ?? []).map{URL(fileURLWithPath:$0)} : urls
}
class Zone:NSView {
 var m:Model!
 var hover:Binding<Bool>!
 override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {hover.wrappedValue = !m.busy;return m.busy ? [] : .copy}
 override func draggingExited(_ sender:NSDraggingInfo?){hover.wrappedValue=false}
 override func performDragOperation(_ sender:NSDraggingInfo)->Bool{
   hover.wrappedValue=false;let urls=read(sender.draggingPasteboard)
   DispatchQueue.main.async{self.m.start(urls)}
   return !urls.isEmpty
 }
 override func mouseDown(with event:NSEvent){if !m.busy{m.pick()}}
}
struct Drop:NSViewRepresentable{
 let m:Model
 @Binding var hover:Bool
 func makeNSView(context:Context)->Zone{let z=Zone();z.m=m;z.hover=$hover;z.registerForDraggedTypes([.fileURL]);return z}
 func updateNSView(_ view:Zone,context:Context){}
}
struct Home:View {
 @ObservedObject var m:Model
 @State var hover=false
 var body:some View{
 VStack(spacing:16){
 HStack(alignment:.firstTextBaseline){
 Text("온집").font(.system(size:27,weight:.bold))
 Text("OnZip  1.2.1").font(.title3.bold()).foregroundStyle(.indigo)
 Spacer()
 Label("내 Mac에서 처리",systemImage:"lock.fill").font(.caption).foregroundStyle(.secondary)
 }
 VStack(spacing:12){
 if m.busy {ProgressView()} else {Image(systemName:hover ? "arrow.down.circle.fill":"doc.zipper").font(.system(size:44)).foregroundStyle(.indigo)}
 Text(m.busy ? "윈도우용 ZIP 만드는 중" : hover ? "여기에 놓으세요" : "파일이나 폴더를 끌어다 놓으세요").font(.title3.bold())
 Text("일반 파일은 하나로 묶고, 기존 ZIP은 각각 변환해요.").foregroundStyle(.secondary)
 if !m.busy {Button("파일 · 폴더 선택"){m.pick()}.buttonStyle(.borderedProminent).tint(.indigo).controlSize(.large)}
 }.frame(maxWidth:.infinity).frame(height:210).background(.indigo.opacity(hover ? 0.17:0.055),in:RoundedRectangle(cornerRadius:18)).overlay(RoundedRectangle(cornerRadius:18).stroke(.indigo.opacity(0.5),style:StrokeStyle(lineWidth:1.5,dash:[6,4]))).overlay(Drop(m:m,hover:$hover))
 VStack(alignment:.leading,spacing:11){
 HStack{
 Label("저장 위치",systemImage:"folder").bold()
 Spacer()
 Text(m.beside ? "원본과 같은 폴더" : m.folder.isEmpty ? "처음 한 번 선택해 주세요" : m.folder).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).help(m.folder)
 Button(m.folder.isEmpty ? "폴더 선택":"변경"){m.choose()}.disabled(m.beside)
 }
 Toggle("원본 옆에 저장  ·  파일명_WIN.zip",isOn:$m.beside)
 Toggle("검증 후 원본 ZIP을 휴지통으로 이동 (해제할 때까지)",isOn:$m.trash)
 }.padding(15).background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:13)).disabled(m.busy)
 HStack{
 Text(m.status.isEmpty ? (m.trash ? "다음 작업에도 적용됩니다. 일반 파일과 폴더는 유지됩니다." : "원본은 그대로 두고 새 ZIP을 만듭니다.") : m.status).lineLimit(2).font(.callout).foregroundStyle(.secondary).help(m.status)
 Spacer()
 if !m.results.isEmpty {Button("Finder에서 보기"){NSWorkspace.shared.activateFileViewerSelecting(m.results)}}
 }.frame(height:38)
 }.padding(.horizontal,28).padding(.top,24).frame(width:540,height:530)
 }
}
let app=NSApplication.shared
let model=Model()
app.setActivationPolicy(.regular)
app.delegate=model
app.run()
