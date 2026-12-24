// One tab at a time works with what the computer keeps (Web Locks). A tab that finds another one says so, and may take
// its place: the other one stops at once. store.js refuses a second writer too, should both ever think they are the one.
const NAME = "no_internet"

// true when this tab is the one. lost: called when another tab takes over. steal: take over from another tab.
export function takeTab(lost, { steal = false } = {}) {
  return new Promise((resolve) => {
    navigator.locks.request(NAME, steal ? { steal: true } : { ifAvailable: true }, (lock) => {
      resolve(lock !== null)
      return lock ? new Promise(() => {}) : undefined // kept until the tab closes
    }).catch(lost)
  })
}
