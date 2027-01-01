import json,sys,tok
R=sys.argv[1]
px=lambda v:{"$type":"dimension","$value":{"value":v,"unit":"px"}}
def col(h,d=''): return {"$type":"color","$value":{"colorSpace":"srgb","components":[round(int(h[i:i+2],16)/255,4) for i in(1,3,5)],"hex":h.lower()},**({"$description":d} if d else {})}
D=lambda o,d:{**o,"$description":d}
def shadow(a): return {"$type":"shadow","$value":[{"color":{"colorSpace":"srgb","components":[.0784,.0471,.0157],"alpha":al},"offsetX":{"value":0,"unit":"px"},"offsetY":{"value":y,"unit":"px"},"blur":{"value":b,"unit":"px"},"spread":{"value":0,"unit":"px"}} for y,b,al in((a[1],a[2],a[3]),(a[4],a[5],a[6]))],"$description":a[7]}
J={"$description":"Design tokens. 1 px here is 1 pt on iPhone. The app name and logo are not decided: see brand.",
"brand":{"$description":"Not decided yet. Nothing else depends on these.","$extensions":{"app":{"name":None,"logo":None,"ornament":"ampersand, temporary"}}},
"space":{k:D(px(v),f'{a}. {b}.') for k,v,a,b in tok.SPACE},"radius":{k:D(px(v),d) for k,v,d in tok.RAD},"size":{k:D(px(v),d) for k,v,d in tok.SIZE},
"color":{"light":{k:col(l,d) for k,l,_,d in tok.COLOR},"dark":{k:col(x,d) for k,_,x,d in tok.COLOR}},
"ink":{k:col(c) for k,c in tok.INK},"paper":{k:{"top":col(a),"bottom":col(b)} for k,a,b in tok.PAPER},"highlighter":{k:col(c,"Drawn under the ink, multiplied with the paper") for k,c in tok.HIGHLIGHTER},"cloth":{k:{"light":col(a),"shade":col(b)} for k,a,b in tok.CLOTH},"material":{k:col(c) for k,c in tok.METAL},
"type":{t[0]:{"$description":t[7],"$extensions":{"app":{"design":"New York" if t[1]=='serif' else "SF Pro","textStyle":t[6],"italic":bool(t[5])}},"$type":"typography","$value":{"fontFamily":"New York" if t[1]=='serif' else "SF Pro","fontSize":{"value":t[2],"unit":"px"},"fontWeight":t[4],"letterSpacing":{"value":0,"unit":"px"},"lineHeight":round(t[3]/t[2],3)}} for t in tok.TYPE},
"depth":{d[0]:shadow(d) for d in tok.DEPTH},"motion":{k:{"$type":"duration","$value":{"value":v,"unit":"s"},"$description":d} for k,v,d in tok.MOTION}}
json.dump(J,open(R+'/tokens.json','w'),indent=2,ensure_ascii=False)
h=lambda c:'0x'+c[1:]
o='''// Made from design/tokens.json. Change the tokens there, not here.
import SwiftUI

/// The design tokens. The app name and logo are not decided, so they are not here.
enum Brand {
    /// Multiples of 4, named by how two things relate.
    enum Space {
'''
o+=''.join(f'        /// {a}. {b}.\n        static let {k}: CGFloat = {v}\n' for k,v,a,b in tok.SPACE)+'    }\n\n    enum Radius {\n'
o+=''.join(f'        /// {d}.\n        static let {k}: CGFloat = {v}\n' for k,v,d in tok.RAD)+'    }\n\n    enum Size {\n'
o+=''.join(f'        /// {d}.\n        static let {k}: CGFloat = {v}\n' for k,v,d in tok.SIZE)+'    }\n\n    enum Colors {\n'
o+=''.join(f'        /// {d}.\n        static let {k} = Color(light: {h(l)}, dark: {h(x)})\n' for k,l,x,d in tok.COLOR)+'    }\n\n    enum Inks {\n'
o+=''.join(f'        static let {k} = Color(hex: {h(c)})\n' for k,c in tok.INK)+'    }\n\n    /// Top and bottom of each sheet of paper.\n    enum Papers {\n'
o+=''.join(f'        static let {k} = [Color(hex: {h(a)}), Color(hex: {h(b)})]\n' for k,a,b in tok.PAPER)+'    }\n\n    /// Drawn under the ink and multiplied with the paper.\n    nonisolated enum Highlighters {\n'
o+=''.join(f'        static let {k} = Color(hex: {h(c)})\n' for k,c in tok.HIGHLIGHTER)+'    }\n\n    /// Lit and shaded cloth behind an occasion.\n    enum Cloths {\n'
o+=''.join(f'        static let {k} = [Color(hex: {h(a)}), Color(hex: {h(b)})]\n' for k,a,b in tok.CLOTH)+'    }\n\n    enum Materials {\n'
o+=''.join(f'        static let {k} = Color(hex: {h(c)})\n' for k,c in tok.METAL)+'    }\n\n    enum Motion {\n'
o+=''.join(f'        /// {d}.\n        static let {k} = Animation.smooth(duration: {v})\n' for k,v,d in tok.MOTION)+'        /// Used instead of all of the above when Reduce Motion is on.\n        static let reduced = Animation.easeOut(duration: 0.2)\n    }\n\n    enum Depth {\n'
o+=''.join(f'        /// {d[7]}.\n        case {d[0]}\n' for d in tok.DEPTH)
o+='''
        /// Shadow radius is half the drawn blur.
        fileprivate var near: (y: CGFloat, radius: CGFloat, opacity: Double) {
            switch self {
'''+''.join(f'            case .{d[0]}: ({d[1]}, {d[2]/2:g}, {d[3]})\n' for d in tok.DEPTH)+'''            }
        }
        fileprivate var far: (y: CGFloat, radius: CGFloat, opacity: Double) {
            switch self {
'''+''.join(f'            case .{d[0]}: ({d[4]}, {d[5]/2:g}, {d[6]})\n' for d in tok.DEPTH)+'''            }
        }
    }

    enum Type: CaseIterable {
'''+''.join(f'        /// {t[7]}.\n        case {t[0]}\n' for t in tok.TYPE)+'''
        /// Every size grows with the reader's text size.
        var font: Font {
            switch self {
'''
wt={400:'.regular',600:'.semibold',700:'.bold'}
for t in tok.TYPE:
    if t[0]=='display': continue
    o+=f'            case .{t[0]}: .system(.{t[6]}, design: {".serif" if t[1]=="serif" else ".default"}, weight: {wt[t[4]]}){".italic()" if t[5] else ""}\n'
o+='''            case .display: .system(.largeTitle, weight: .bold) // BrandType draws it at 34 points
            }
        }
    }
}

private struct BrandType: ViewModifier {
    let type: Brand.Type
    @ScaledMetric(relativeTo: .largeTitle) private var display: CGFloat = 34

    func body(content: Content) -> some View {
        content.font(type == .display ? .system(size: display, weight: .bold) : type.font)
    }
}

extension View {
    func brandType(_ type: Brand.Type) -> some View { modifier(BrandType(type: type)) }

    func brandDepth(_ depth: Brand.Depth) -> some View {
        let shade = Color(hex: 0x140C04)
        return shadow(color: shade.opacity(depth.near.opacity), radius: depth.near.radius, y: depth.near.y)
            .shadow(color: shade.opacity(depth.far.opacity), radius: depth.far.radius, y: depth.far.y)
    }
}

nonisolated extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

nonisolated private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
'''
o=o.replace('enum Type:','enum Text:').replace('Brand.Type','Brand.Text')
open(sys.argv[2],'w').write(o)
