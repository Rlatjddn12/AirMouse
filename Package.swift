// swift-tools-version: 5.9
// AirMouse — 에어팟 케이스를 손에 들고 쓰는 맥 에어마우스
//
// 구조
// - AirMouseCore : 순수 로직(보정·매핑·제스처·파이프라인). Foundation만 써서 리눅스에서도 테스트가 돈다.
// - AirMouse     : 맥 앱(메뉴바, CoreMotion, 커서 이벤트). macOS에서만 빌드한다.
import PackageDescription

var products: [Product] = [
    .library(name: "AirMouseCore", targets: ["AirMouseCore"]),
]

var targets: [Target] = [
    .target(name: "AirMouseCore", path: "Sources/AirMouseCore"),
    .testTarget(
        name: "AirMouseCoreTests",
        dependencies: ["AirMouseCore"],
        path: "Tests/AirMouseCoreTests",
        resources: [.copy("Fixtures")]
    ),
]

#if os(macOS)
products.append(.executable(name: "AirMouse", targets: ["AirMouse"]))
targets.append(.executableTarget(name: "AirMouse", dependencies: ["AirMouseCore"], path: "Sources/AirMouse"))
#endif

let package = Package(
    name: "AirMouse",
    platforms: [.macOS(.v14)],
    products: products,
    targets: targets
)
