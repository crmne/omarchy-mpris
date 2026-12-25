import QtQuick
import "Bridge.js" as Bridge

// Omarchy only hands the trusted built-in bar its plugin services. Custom and
// cloned bars get a restricted shell whose serviceFor() returns null, so the
// widget would never render there. Follow the service the shell runs for the
// plugin, which publishes itself in Bridge.js, and fall back to a private
// instance only when there is none.
Item {
  id: root

  property var bar: null
  property string serviceId: ""
  property Component fallback: null

  readonly property var hostedService: bar && bar.shell && typeof bar.shell.serviceFor === "function"
    ? bar.shell.serviceFor(serviceId) || null : null
  // Set by Bridge.js whenever the published service changes.
  property var publishedService: Bridge.current()
  readonly property var service: hostedService || publishedService || fallbackLoader.item || null

  Component.onCompleted: Bridge.follow(root)
  Component.onDestruction: Bridge.unfollow(root)

  Loader {
    id: fallbackLoader
    active: !!root.bar && !root.hostedService && !root.publishedService && root.fallback !== null
    sourceComponent: root.fallback
  }
}
