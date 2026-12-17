import AppKit

if CommandLine.arguments.contains("--check") {
    verifyPet()
    verifyTimeRitual()
} else if CommandLine.arguments.contains("--showcase") {
    try interactionMovie(showcase:true)
} else if CommandLine.arguments.contains("--interactions") {
    try interactionMovie()
} else if CommandLine.arguments.contains("--movie") {
    try desktopDemo()
} else {
    let app=NSApplication.shared
    app.setActivationPolicy(.accessory)
    let desktop=MainActor.assumeIsolated { Desktop() }
    app.delegate=desktop
    app.run()
}
