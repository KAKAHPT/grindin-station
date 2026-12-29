// A page made to be printed (layouts/print): its button opens the browser's own print window, where it is also saved as
// a PDF.
document.querySelector("[data-print-page]")?.addEventListener("click", () => window.print())
