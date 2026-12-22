import { Controller } from "@hotwired/stimulus"

// Message players (organizer/event_messages/_composer): who gets the message. Typing a name lists the roster's players
// that match (accents and capitals ignored); a click moves one to the chosen chips, each a hidden recipient_ids field.
// With nobody chosen the message goes to everyone; the lead line and the send button say which.
// listAll (Message the team, a handful of people): every one not chosen is listed while the search is empty.
export default class extends Controller {
  static targets = ["search", "option", "chosen", "none", "lead", "send"]
  static values = {
    allLead: String, oneLead: String, otherLead: String,
    allSend: String, oneSend: String, otherSend: String, remove: String, listAll: Boolean
  }

  filter() {
    const words = this.plain(this.searchTarget.value)
    let shown = 0
    this.optionTargets.forEach((option) => {
      const named = words === "" ? this.listAllValue : this.plain(option.dataset.search || option.dataset.name).includes(words)
      const match = named && !this.picked(option.dataset.id)
      option.hidden = !match
      if (match) shown += 1
    })
    this.noneTarget.hidden = words === "" || shown > 0
  }

  // Enter in the search box picks the first match instead of sending the message; with nothing typed it picks nobody
  // (Message the team lists everyone then, and a silent pick would send to one person only).
  first(event) {
    event.preventDefault()
    if (this.plain(this.searchTarget.value) === "") return
    this.optionTargets.find((option) => !option.hidden)?.click()
  }

  choose({ currentTarget: option }) {
    const chip = document.createElement("span")
    chip.className = "message-chosen inline-flex h-7 items-center gap-1 rounded-full ps-2.5 pe-1 text-[12px] font-semibold"
    chip.dataset.messageChosen = option.dataset.id
    chip.append(option.dataset.name)

    const field = document.createElement("input")
    field.type = "hidden"
    field.name = "message[recipient_ids][]"
    field.value = option.dataset.id

    const remove = document.createElement("button")
    remove.type = "button"
    remove.textContent = "×"
    remove.className = "grid h-5 w-5 place-items-center rounded-full text-[14px] leading-none"
    remove.setAttribute("aria-label", this.removeValue.replace("{name}", option.dataset.name))
    remove.addEventListener("click", () => { chip.remove(); this.refresh() })

    chip.append(field, remove)
    this.chosenTarget.append(chip)
    this.searchTarget.value = ""
    this.searchTarget.focus()
    this.refresh()
  }

  // The message went (the answer comes as a turbo stream, the page stays): close the dialog and empty it for the next.
  sent({ detail: { success }, target: form }) {
    if (!success) return
    form.reset()
    this.chosenTarget.replaceChildren()
    this.refresh()
    this.element.querySelector("dialog")?.close()
  }

  refresh() {
    const count = this.chosenTarget.children.length
    const pick = (all, one, other) => (count === 0 ? all : count === 1 ? one : other.replace("{n}", count))
    this.leadTarget.textContent = pick(this.allLeadValue, this.oneLeadValue, this.otherLeadValue)
    this.sendTarget.value = pick(this.allSendValue, this.oneSendValue, this.otherSendValue)
    this.filter()
  }

  picked(id) {
    return [...this.chosenTarget.children].some((chip) => chip.dataset.messageChosen === id)
  }

  plain(text) {
    return text.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase().trim()
  }
}
