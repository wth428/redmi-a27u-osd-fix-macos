import AppKit

let args = Array(CommandLine.arguments.dropFirst())
if args == ["--help"] || args == ["-h"] {
    print(
        "A27Recovery [--read-only]\nNo arguments: open the confirmation-based GUI. No command-line reset is available."
    )
    exit(0)
}
let readOnly = args == ["--read-only"]
if !readOnly && !args.allSatisfy({ $0.hasPrefix("-psn_") }) {
    fputs("Unsupported arguments. Use --help.\n", stderr)
    exit(64)
}
do {
    let svc = Recovery(storage: try History.local())
    if readOnly {
        let state = svc.read()
        print(state.report)
        exit(state.panel == nil ? 1 : 0)
    }
    let app = NSApplication.shared
    let ui = MenuUI(svc)
    app.setActivationPolicy(.regular)
    app.delegate = ui
    withExtendedLifetime(ui) { app.run() }
} catch {
    fputs("\(error)\n", stderr)
    exit(1)
}
