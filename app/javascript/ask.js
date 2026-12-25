// The site's own question before a step that cannot be taken lightly (data-turbo-confirm), in place of the browser's:
// a phone that keeps the browser's question from showing left the button doing nothing (owner, 2026-12-25). The button
// that says yes has the words of the one pressed. Resolves true or false; Escape, the backdrop and a new page say no.
// It hangs from <html>, not <body>, so a page redrawn by someone else's change leaves it open.
const WAY_BACK = "meta[name=ask-back]";
let open = null;

const wordsOf = (button) => {
  if (!button) return "";
  return (button.dataset.askYes || button.getAttribute("aria-label") || button.innerText || button.value || button.title || "").trim().split("\n")[0];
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
    yes.addEventListener("click", () => { answer = true; dialog.close(); });
    no.addEventListener("click", () => dialog.close());
    dialog.addEventListener("click", (event) => { if (event.target === dialog) dialog.close(); });
    dialog.addEventListener("close", () => {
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
