.pragma library

// Seconds the seek buttons move the playhead.
var SEEK_STEP = 10

// Seek only players that advertise it, and only by a real, nonzero offset.
// Returns whether the seek was sent; the player clamps at either end.
function seekBy(player, seconds) {
  var offset = Number(seconds)
  if (!player || !player.canSeek || !isFinite(offset) || offset === 0) return false
  player.seek(offset)
  return true
}

function playerKey(player) {
  if (!player) return ""
  return String(player.dbusName || player.desktopEntry || player.identity || player.uniqueId || "")
}

function isProxy(player) {
  if (!player) return false
  var dbus = String(player.dbusName || "").toLowerCase()
  var desktop = String(player.desktopEntry || "").toLowerCase()
  return dbus.indexOf("playerctld") !== -1 || desktop === "playerctld"
}

// The players to offer when there is more than one to follow. playerctld only
// repeats the player it follows, so it is never a choice of its own.
function choices(players) {
  var real = players.filter(function(player) { return !isProxy(player) })
  return real.length > 1 ? real : []
}

function byKey(players, key) {
  if (!key) return null
  return players.find(function(player) { return playerKey(player) === key }) || null
}

function choosePlayer(players, selectedKey, preferredKey) {
  var selected = byKey(players, selectedKey)
  if (selected) return selected
  var preferred = byKey(players, preferredKey)
  if (preferred && preferred.isPlaying) return preferred

  function first(playing, proxy) {
    return players.find(function(player) {
      return !!player.isPlaying === playing && isProxy(player) === proxy
    })
  }
  return first(true, false) || first(true, true) || preferred
    || first(false, false) || first(false, true) || null
}
