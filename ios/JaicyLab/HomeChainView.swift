import SceneKit
import SwiftUI

/// 홈 첫 장 뒤에서 천천히 도는 유리빛 사슬 — 기기가 직접 그리는 3D(예전에는 웹 3D 화면을 띄웠다).
/// 화면에서 벗어나거나 '동작 줄이기'면 멈춘다.
struct HomeChainView: UIViewRepresentable {
    var playing: Bool

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 30
        v.isUserInteractionEnabled = false
        v.isAccessibilityElement = false
        // 모양·재질 준비는 뒤에서(처음 깐 직후 첫 화면이 멈칫하지 않게) → 다 되면 스르르 나타난다
        v.alpha = 0
        DispatchQueue.global(qos: .userInitiated).async {
            let scene = Self.scene()
            DispatchQueue.main.async { [weak v] in
                guard let v else { return }
                v.prepare([scene]) { [weak v] _ in
                    DispatchQueue.main.async {
                        guard let v, !context.coordinator.gone else { return }
                        v.scene = scene
                        context.coordinator.apply(v)
                        UIView.animate(withDuration: 0.7) { v.alpha = 1 }
                    }
                }
            }
        }
        return v
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var playing = false
        var gone = false

        func apply(_ v: SCNView) {
            let run = playing && !UIAccessibility.isReduceMotionEnabled
            v.scene?.isPaused = !run
            v.isPlaying = run
        }
    }

    func updateUIView(_ v: SCNView, context: Context) {
        context.coordinator.playing = playing
        context.coordinator.apply(v)
    }

    static func dismantleUIView(_ v: SCNView, coordinator: Coordinator) {
        coordinator.gone = true
        v.isPlaying = false
        v.scene = nil
    }

    private static func scene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = environment()
        scene.lightingEnvironment.intensity = 1.35

        let metal = SCNMaterial()
        metal.lightingModel = .physicallyBased
        metal.diffuse.contents = UIColor(red: 0.80, green: 0.84, blue: 0.96, alpha: 1)   // 금속은 이 색이 곧 비침의 세기
        metal.metalness.contents = 1.0
        metal.roughness.contents = 0.1
        // 보는 각도에 따라 도는 무지갯빛(비스듬한 면일수록 진하게)
        metal.shaderModifiers = [.fragment: """
        float edge = 1.0 - saturate(dot(normalize(_surface.normal), normalize(_surface.view)));
        float3 band = 0.5 + 0.5 * cos(6.2831 * (edge * 1.35 + float3(0.62, 0.42, 0.18)));
        float light = dot(_output.color.rgb, float3(0.3, 0.59, 0.11));
        _output.color.rgb = _output.color.rgb * (0.62 + 0.62 * band) + band * float3(0.16, 0.20, 0.48) * pow(edge, 1.8) * (0.25 + light);
        """]

        let link = linkGeometry()
        link.materials = [metal]
        let chain = SCNNode()
        for i in -2...2 {
            let node = SCNNode(geometry: link)
            node.position = SCNVector3(0, Float(i) * 2.62, 0)
            node.eulerAngles.y = i % 2 == 0 ? 0.35 : .pi / 2 + 0.35
            chain.addChildNode(node)
        }
        chain.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 38)))
        let tilt = SCNNode()
        tilt.eulerAngles = SCNVector3(0.22, 0, -0.34)
        tilt.addChildNode(chain)
        scene.rootNode.addChildNode(tilt)

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 38
        camera.camera?.wantsHDR = true
        camera.camera?.bloomIntensity = 0.35
        camera.camera?.bloomThreshold = 0.8
        camera.camera?.bloomBlurRadius = 10
        camera.position = SCNVector3(0, 0, 9.2)
        scene.rootNode.addChildNode(camera)
        return scene
    }

    /// 납작한 띠를 길쭉한 고리(운동장 모양)로 돌린 사슬 한 칸
    private static func linkGeometry() -> SCNGeometry {
        let straight: Float = 1.15, radius: Float = 1.0          // 곧은 부분 절반 길이 · 반원 반지름
        let halfThick: Float = 0.17, halfWide: Float = 0.34, corner: Float = 0.12
        let around = 160, section = 36

        // 단면: 모서리 둥근 네모 (x = 고리 바깥쪽, y = 앞뒤)
        var ring: [(p: SIMD2<Float>, n: SIMD2<Float>)] = []
        for i in 0..<section {
            let a = Float(i) / Float(section) * 2 * .pi
            let n = SIMD2(cos(a), sin(a))
            let c = SIMD2(halfThick - corner, halfWide - corner)
            let sx: Float = n.x >= 0 ? 1 : -1, sy: Float = n.y >= 0 ? 1 : -1
            ring.append((SIMD2(c.x * sx, c.y * sy) + n * corner, n))
        }
        // 길: 곧은 두 변 + 위아래 반원, 길이로 고르게 나눈다
        let half = Float.pi * radius, side = straight * 2, whole = (half + side) * 2
        func path(_ t: Float) -> (p: SIMD2<Float>, out: SIMD2<Float>) {
            var d = t * whole
            if d < side { return (SIMD2(radius, -straight + d), SIMD2(1, 0)) }
            d -= side
            if d < half { let a = d / radius; return (SIMD2(cos(a) * radius, straight + sin(a) * radius), SIMD2(cos(a), sin(a))) }
            d -= half
            if d < side { return (SIMD2(-radius, straight - d), SIMD2(-1, 0)) }
            d -= side
            let a = .pi + d / radius
            return (SIMD2(cos(a) * radius, -straight + sin(a) * radius), SIMD2(cos(a), sin(a)))
        }

        var points: [SCNVector3] = [], normals: [SCNVector3] = [], index: [Int32] = []
        for i in 0...around {
            let (p, out) = path(Float(i % around) / Float(around))
            for s in ring {
                points.append(SCNVector3(p.x + out.x * s.p.x, p.y + out.y * s.p.x, s.p.y))
                normals.append(SCNVector3(out.x * s.n.x, out.y * s.n.x, s.n.y))
            }
        }
        for i in 0..<around {
            for j in 0..<section {
                let a = Int32(i * section + j), b = Int32(i * section + (j + 1) % section)
                let c = a + Int32(section), d = b + Int32(section)
                index += [a, c, b, b, c, d]
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals)],
                           elements: [SCNGeometryElement(indices: index, primitiveType: .triangles)])
    }

    /// 비칠 주변 그림: 어두운 바탕에 하얀 조명 띠와 푸른·보랏빛 띠
    private static func environment() -> UIImage {
        let size = CGSize(width: 1024, height: 512)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let g = ctx.cgContext
            UIColor(red: 0.01, green: 0.012, blue: 0.03, alpha: 1).setFill()
            g.fill(CGRect(origin: .zero, size: size))
            func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: UIColor) {
                let colors = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
                guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
                for dx in [-size.width, 0, size.width] {
                    g.drawRadialGradient(gradient, startCenter: CGPoint(x: x + dx, y: y), startRadius: 0, endCenter: CGPoint(x: x + dx, y: y), endRadius: r, options: [])
                }
            }
            glow(150, 260, 230, UIColor(red: 0.08, green: 0.22, blue: 0.85, alpha: 0.75))
            glow(620, 200, 210, UIColor(red: 0.10, green: 0.36, blue: 0.95, alpha: 0.65))
            glow(880, 330, 170, UIColor(red: 0.45, green: 0.16, blue: 0.80, alpha: 0.55))
            glow(400, 380, 120, UIColor(red: 0.95, green: 0.35, blue: 0.25, alpha: 0.35))
            func strip(_ x: CGFloat, _ width: CGFloat, _ top: CGFloat, _ bottom: CGFloat, _ colors: [UIColor]) {
                let locations = colors.indices.map { CGFloat($0) / CGFloat(colors.count - 1) }
                guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: locations) else { return }
                g.saveGState()
                g.clip(to: CGRect(x: x, y: top, width: width, height: bottom - top))
                g.drawLinearGradient(gradient, start: CGPoint(x: x, y: 0), end: CGPoint(x: x + width, y: 0), options: [])
                g.restoreGState()
            }
            let clear = UIColor.white.withAlphaComponent(0)
            strip(250, 60, 40, 420, [clear, .white, .white, clear])
            strip(318, 34, 60, 400, [.systemOrange.withAlphaComponent(0.9), .systemPink.withAlphaComponent(0.7), .systemPurple.withAlphaComponent(0.1)])
            strip(700, 40, 70, 460, [clear, .white, clear])
            strip(744, 30, 90, 430, [.systemTeal.withAlphaComponent(0.8), .systemGreen.withAlphaComponent(0.45), clear])
            strip(30, 26, 100, 360, [clear, UIColor(red: 0.7, green: 0.85, blue: 1, alpha: 0.9), clear])
            strip(960, 22, 30, 300, [clear, .white.withAlphaComponent(0.8), clear])
        }
    }
}
