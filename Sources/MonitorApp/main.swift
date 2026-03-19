import AppKit

let launchConfiguration = LaunchConfiguration.fromCommandLine()
let application = NSApplication.shared
let delegate = AppDelegate(launchConfiguration: launchConfiguration)
application.delegate = delegate
application.setActivationPolicy(launchConfiguration.runsHeadless ? .prohibited : .regular)
application.run()
