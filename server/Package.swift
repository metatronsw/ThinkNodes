// swift-tools-version: 6.0
import PackageDescription

// Csomagverziók: a szerveren (Fedora, mindig a legújabb Swift) a legújabb kompatibilis kiadás, a build.sh Linuxon
// `swift package update`-tel frissít. A fejlesztőgépen (macOS 13, Swift 6.0.x) az újabb Vapor / swift-nio már nem
// fordul, ott a kipróbált, rögzített verziók és a gitben lévő Package.resolved érvényes.
#if compiler(>=6.1)
let vapor: Package.Dependency = .package(url: "https://github.com/vapor/vapor.git", from: "4.122.4")
let cmark: Package.Dependency = .package(url: "https://github.com/swiftlang/swift-cmark.git", from: "0.6.0")
#else
let vapor: Package.Dependency = .package(url: "https://github.com/vapor/vapor.git", exact: "4.122.4")
let cmark: Package.Dependency = .package(url: "https://github.com/swiftlang/swift-cmark.git", exact: "0.6.0")
#endif

let package = Package(
    name: "ThinkNodes",
    platforms: [.macOS(.v13)],
    products: [
        // A szerver binárisa mindig kisbetűs: thinknodes.
        .executable(name: "thinknodes", targets: ["ThinkNodes"])
    ],
    dependencies: [
        vapor,
        .package(url: "https://github.com/apple/swift-nio-ssl.git", from: "2.36.1"),
        cmark,
        .package(url: "https://github.com/apple/swift-crypto.git", "3.8.0"..<"5.0.0"),
        // Beépített LAN-tanúsítvány (HTTPS openssl nélkül).
        .package(url: "https://github.com/apple/swift-certificates.git", from: "1.18.0"),
        .package(url: "https://github.com/apple/swift-asn1.git", from: "1.6.0")
    ],
    targets: [
        // Táblázat doboz (docs/EXCEL.md): Vapor-független modul, a natív kliens is használhatja.
        .target(name: "ThinkTable"),
        // Kódszínezés (docs/node-types.md, code): Vapor-független modul; nyelvenként egy fájl.
        .target(name: "ThinkHighlight"),
        // Napló / hibakövető: csak Foundation-függő, más rendszerbe is átvihető.
        .target(name: "ThinkTrack"),
        // Rajzmag: rajzmodell, témák, geometria, szöveg-elrendezés, SVG-rajzoló – Vapor nélkül,
        // hogy a szerver és később a natív (iOS) kliens ugyanebből rajzoljon.
        .target(
            name: "ThinkRender",
            dependencies: [
                "ThinkTable",
                "ThinkHighlight",
                "ThinkTrack",
                .product(name: "cmark-gfm", package: "swift-cmark"),
                .product(name: "cmark-gfm-extensions", package: "swift-cmark")
            ]
        ),
        // Mag: munkalap-modell és tároló, renderelés, témák, prezentációk, csomagok. A modulhatáron átlátszó
        // deklarációk `package` láthatóságúak. Külön modul, hogy a szerverréteg módosításakor a release build
        // ne fordítsa újra (lásd README, „Szkriptek”).
        .target(
            name: "ThinkCore",
            dependencies: [
                "ThinkRender",
                "ThinkTable",
                "ThinkHighlight",
                "ThinkTrack",
                .product(name: "Vapor", package: "vapor"),
                .product(name: "cmark-gfm", package: "swift-cmark"),
                .product(name: "cmark-gfm-extensions", package: "swift-cmark"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "_CryptoExtras", package: "swift-crypto")
            ]
        ),
        // MCP-végpont (külső AI): eszközök, vázlat és elrendezés, ellenőrzés, átvitel, tokenek. Külön modul, hogy az MCP
        // módosításakor a szerverréteg ne forduljon újra (és fordítva); a közös szerkesztést a `McpLive` protokollon át éri el.
        .target(
            name: "ThinkMcp",
            dependencies: [
                "ThinkCore",
                "ThinkRender",
                "ThinkTable",
                "ThinkTrack",
                .product(name: "Vapor", package: "vapor")
            ]
        ),
        // Szerver: útvonalak, közös szerkesztés, linkelőnézet, indítás, LAN-tanúsítvány.
        .executableTarget(
            name: "ThinkNodes",
            dependencies: [
                "ThinkMcp",
                "ThinkCore",
                "ThinkRender",
                "ThinkTable",
                "ThinkTrack",
                .product(name: "Vapor", package: "vapor"),
                .product(name: "NIOSSL", package: "swift-nio-ssl"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "_CryptoExtras", package: "swift-crypto"),
                .product(name: "X509", package: "swift-certificates"),
                .product(name: "SwiftASN1", package: "swift-asn1")
            ]
        ),
        .testTarget(
            name: "ThinkNodesTests",
            dependencies: ["ThinkNodes", "ThinkMcp", "ThinkCore", "ThinkRender", "ThinkTrack", .product(name: "VaporTesting", package: "vapor")]
        ),
        .testTarget(name: "ThinkTableTests", dependencies: ["ThinkTable"]),
        .testTarget(name: "ThinkHighlightTests", dependencies: ["ThinkHighlight"]),
        .testTarget(name: "ThinkTrackTests", dependencies: ["ThinkTrack"])
    ]
)
