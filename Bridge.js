.pragma library

// Custom and cloned bars give the widget a shell whose serviceFor() returns
// null, so the shell's own service publishes itself here and every widget
// follows it: one chosen player, shared with the IPC target. Service.qml and
// ServiceSource.qml sit beside this file, so both load the same copy.
var published = null
var followers = []

function publish(service) {
  published = service
  followers.forEach(function(follower) { follower.publishedService = service })
}

function current() { return published }

// A retired service must not clear a replacement published during a reload.
function clear(service) {
  if (published === service) publish(null)
}

function follow(follower) {
  followers = followers.concat([follower])
  follower.publishedService = published
}

function unfollow(follower) {
  followers = followers.filter(function(other) { return other !== follower })
}
