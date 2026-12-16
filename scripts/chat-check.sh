#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/modules
stage=$(mktemp -d "$PWD/build/chatcheck.XXXXXXXX")
cat > "$stage/Test.swift" <<'SWIFT'
import Foundation
@main struct Check {
    static func main() async {
        let path=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
        do {try await verify(GPT(card:path.appendingPathComponent("Resources/Connor.md"),keyFile:path.appendingPathComponent(".env.local")),live:CommandLine.arguments.contains("--live"))}
        catch {print((error as? ChatFailure)?.label ?? "测试未通过"); exit(1)}
    }
}
SWIFT
swiftc -module-cache-path "$PWD/build/modules" Sources/Conversation.swift Tests/Verify.swift "$stage/Test.swift" -o "$stage/verify"
"$stage/verify" "$@"
