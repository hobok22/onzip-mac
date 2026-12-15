import AppKit
let img=NSImage(size:NSSize(width:1024,height:1024))
img.lockFocus()
let r=NSRect(x:62,y:62,width:900,height:900)
NSGradient(starting:NSColor.systemIndigo,ending:NSColor.systemBlue)!.draw(in:NSBezierPath(roundedRect:r,xRadius:210,yRadius:210),angle:45)
NSColor.white.setStroke()
let box=NSBezierPath(roundedRect:NSRect(x:265,y:230,width:494,height:564),xRadius:92,yRadius:92);box.lineWidth=49;box.stroke()
NSColor.white.setFill()
for i in 0..<7 {NSBezierPath(roundedRect:NSRect(x: i%2==0 ? 448:510,y:738-i*40,width:66,height:32),xRadius:7,yRadius:7).fill()}
let pull=NSBezierPath(roundedRect:NSRect(x:454,y:345,width:116,height:112),xRadius:38,yRadius:38);pull.lineWidth=38;pull.stroke()
img.unlockFocus()
try! NSBitmapImageRep(data:img.tiffRepresentation!)!.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"work/icon.png"))
