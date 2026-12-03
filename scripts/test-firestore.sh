#!/bin/bash
# Created by Sébastien DAGUIN
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/noctis-firestore-tests-XXXXXX")
trap 'rm -rf "$scratch"' EXIT
cd "$root"
xcrun swift tests/FirestoreRulesTests.swift

version=$(python3 -c '
import json
pins = json.load(open("fullmoon.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"))["pins"]
print(next(p["state"]["version"] for p in pins if p["identity"] == "firebase-ios-sdk"))
')
mkdir -p "$scratch/Sources/ClientTests"
cp fullmoon/Feedback/{FeedbackDraft,FirestoreFeedbackRepository}.swift tests/FirestoreClientTests.swift \
    "$scratch/Sources/ClientTests/"
cat > "$scratch/Package.swift" <<MANIFEST
// swift-tools-version: 6.2
// Created by Sébastien DAGUIN
import PackageDescription

let package = Package(
    name: "ClientTests",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/firebase/firebase-ios-sdk", exact: "$version")],
    targets: [.executableTarget(name: "ClientTests", dependencies: [
        .product(name: "FirebaseCore", package: "firebase-ios-sdk"),
        .product(name: "FirebaseFirestore", package: "firebase-ios-sdk")
    ])]
)
MANIFEST
sleep 3
xcrun swift run --package-path "$scratch" ClientTests
