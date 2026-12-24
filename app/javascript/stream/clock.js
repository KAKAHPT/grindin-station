// Times come from the server as milliseconds. The computer's own clock may be minutes off, so every time is read against
// the server's: how far apart they are is measured at each answer (the answer that came back fastest wins).
let apart = 0
let best = Infinity

export const setServerTime = (now, sentAt, receivedAt = Date.now()) => {
  const trip = receivedAt - sentAt
  best += 50 // a better measure gets old
  if (trip > best) return
  best = trip
  apart = now + trip / 2 - receivedAt
}

export const serverNow = () => Date.now() + apart

const two = (number) => String(number).padStart(2, "0")

// 75:00, 08:20; a final's clock counts up: 1:12:05 after the first hour.
export const minutes = (ms, up = false) => {
  const seconds = Math.max(0, up ? Math.floor(ms / 1000) : Math.ceil(ms / 1000))
  if (up && seconds >= 3600) return `${Math.floor(seconds / 3600)}:${two(Math.floor(seconds / 60) % 60)}:${two(seconds % 60)}`
  return `${two(Math.floor(seconds / 60))}:${two(seconds % 60)}`
}

// A clock from the server: {kind: "down", ends_at}, {kind: "up", started_at} or {kind: "still", left}.
export const reading = (clock) => {
  if (!clock || clock.kind === "none") return ""
  if (clock.kind === "still") return minutes(clock.left)
  return clock.kind === "up" ? minutes(serverNow() - clock.started_at, true) : minutes(clock.ends_at - serverNow())
}

// A countdown of the Starting and Break screens: {ends_at} running, {left} stopped, {} not set.
export const leftOf = (countdown) => {
  if (!countdown) return null
  if (countdown.left !== undefined && countdown.left !== null) return countdown.left
  return countdown.ends_at ? Math.max(0, countdown.ends_at - serverNow()) : null
}
