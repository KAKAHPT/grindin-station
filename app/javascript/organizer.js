// Entry point of the organizer layout: the shared app plus Flowbite (tooltips, dropdowns, modals).
import "application";
import "flowbite";

// Come to from a public page without a reload: this file arrives after the turbo:load Flowbite waits for.
if (document.readyState === "complete") window.initFlowbite();
