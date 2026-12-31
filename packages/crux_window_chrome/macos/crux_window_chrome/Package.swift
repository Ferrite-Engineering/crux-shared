// swift-tools-version: 5.9
// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// The macOS side of crux_window_chrome, as a Swift package: Flutter's Swift
// Package Manager integration links it into the app and its generated
// registrant registers `CruxWindowChromePlugin`. No runner registers it by
// hand.

import PackageDescription

let package = Package(
  name: "crux_window_chrome",
  platforms: [
    .macOS("12.0")
  ],
  products: [
    .library(name: "crux-window-chrome", targets: ["crux_window_chrome"])
  ],
  dependencies: [
    .package(name: "FlutterFramework", path: "../FlutterFramework")
  ],
  targets: [
    .target(
      name: "crux_window_chrome",
      dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework")
      ]
    )
  ]
)
