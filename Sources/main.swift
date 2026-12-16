import AppKit

if CommandLine.arguments.contains("--check") {
    verifyPet()
} else if CommandLine.arguments.contains("--movie") {
    try desktopDemo()
} else {
    let app=NSApplication.shared
    app.setActivationPolicy(.accessory)
    let desktop=Desktop()
    app.delegate=desktop
    app.run()
}
