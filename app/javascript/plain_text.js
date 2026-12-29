const PLAIN = { ø: "o", ł: "l", đ: "d", ð: "d", ħ: "h", ı: "i" }

// A text as it is compared with what somebody types: small letters, no accents, single spaces.
export function plain(text) {
  return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[øłđðħı]/g, (letter) => PLAIN[letter]).replace(/\s+/g, " ").trim()
}
