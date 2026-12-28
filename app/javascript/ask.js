// The site's own question before a step that cannot be taken lightly (data-turbo-confirm), in place of the browser's:
// a phone that keeps the browser's question from showing left the button doing nothing (owner, 2026-12-25). The button
// that says yes has the words of the one pressed. Resolves true or false; Escape, the backdrop and a new page say no.
// data-ask-hold: yes is held down until it fills, for what is truly serious (owner, 2026-12-28); a keyboard or a screen
// reader, which cannot hold it, presses it as any other.
// It hangs from <html>, not <body>, so a page redrawn by someone else's change leaves it open.
const WAY_BACK = "meta[name=ask-back]";
const HOLD = 1500; // the filling's time (dialog.ask .ask-hold)
let open = null;

const wordsOf = (button) => {
  if (!button) return "";
  return (button.dataset.askYes || button.getAttribute("aria-label") || button.innerText || button.value || button.title || "").trim().split("\n")[0];
};

const held = (button, done) => {
  let timer = null;
  const stop = () => { clearTimeout(timer); button.removeAttribute("data-held"); };
  button.classList.add("ask-hold");
  button.addEventListener("pointerdown", (event) => {
    if (event.button !== 0) return;
    stop();
    // A finger belongs to the button it pressed until it is lifted: let go, sliding off it empties the button too.
    if (button.hasPointerCapture(event.pointerId)) button.releasePointerCapture(event.pointerId);
    button.setAttribute("data-held", "");
    timer = setTimeout(() => { stop(); done(); }, HOLD);
  });
  ["pointerup", "pointerleave", "pointercancel", "blur"].forEach((name) => button.addEventListener(name, stop));
  button.addEventListener("contextmenu", (event) => event.preventDefault());
  button.addEventListener("click", (event) => { if (event.detail === 0) done(); });
  return stop;
};

export function ask(message, button) {
  open?.close();
  const back = document.querySelector(WAY_BACK)?.content || "✕";
  const dialog = document.createElement("dialog");
  dialog.className = "ask";
  dialog.dataset.ask = "";
  dialog.setAttribute("aria-labelledby", "ask-text");
  const text = document.createElement("p");
  text.id = "ask-text";
  text.textContent = message;
  const row = document.createElement("div");
  const no = document.createElement("button");
  const yes = document.createElement("button");
  no.type = yes.type = "button";
  no.className = "btn ask-no";
  yes.className = "btn btn-primary ask-yes";
  no.textContent = back;
  yes.textContent = wordsOf(button) || "OK";
  yes.dataset.askYes = "";
  no.dataset.askNo = "";
  row.append(no, yes);
  dialog.append(text, row);
  document.documentElement.append(dialog);
  open = dialog;

  return new Promise((resolve) => {
    let answer = false;
    const agree = () => { answer = true; dialog.close(); };
    const letGo = button?.dataset?.askHold ? held(yes, agree) : yes.addEventListener("click", agree);
    no.addEventListener("click", () => dialog.close());
    dialog.addEventListener("click", (event) => { if (event.target === dialog) dialog.close(); });
    dialog.addEventListener("close", () => {
      letGo?.();
      dialog.remove();
      if (open === dialog) open = null;
      resolve(answer);
    });
    dialog.showModal();
    no.focus();
  });
}

document.addEventListener("turbo:before-cache", () => open?.close());
document.addEventListener("turbo:before-render", (event) => {
  if (!(event.detail.renderMethod === "morph" && window.grindinLiveRefresh?.())) open?.close();
});
