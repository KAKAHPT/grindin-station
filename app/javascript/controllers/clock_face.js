// What a round clock shows, the same as RoundsHelper#clock_text: the time left; once it is gone, the table's extra time
// while it has some; then Overtime, counting up (owner, 2026-12-28: only a sign, nothing stops).
const LAST = 99 * 60 + 59 // a round nobody closed keeps the clock's size

export const digits = (seconds) => `${String(Math.floor(seconds / 60)).padStart(2, "0")}:${String(seconds % 60).padStart(2, "0")}`;

// {phase: "round", "extra" or "over", seconds: to show}. left: seconds left of the round, negative once it is over.
export const faceOf = (left, extra = 0) => {
  if (left >= 0) return { phase: "round", seconds: left };
  if (left + extra >= 0) return { phase: "extra", seconds: left + extra };
  return { phase: "over", seconds: Math.min(-(left + extra), LAST) };
};

export const drawFace = (element, { phase, seconds }, words) => {
  const time = digits(seconds);
  if (phase === "round") return void (element.textContent = time);
  const face = document.createElement("span"), word = document.createElement("span");
  face.className = `clk clk-${phase}`;
  word.className = "clk-word";
  word.textContent = words[phase];
  face.append(word, ` ${time}`);
  element.replaceChildren(face);
};
