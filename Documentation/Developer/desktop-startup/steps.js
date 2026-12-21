"use strict";

for (const figure of document.querySelectorAll("[data-steps]")) {
  const steps = Array.from(figure.querySelectorAll(".flow > li"));
  const controls = figure.querySelector(".controls");
  const scrub = controls.querySelector("input");
  const previous = controls.querySelector("[data-previous]");
  const next = controls.querySelector("[data-next]");
  const play = controls.querySelector("[data-play]");
  const motion = matchMedia("(prefers-reduced-motion: reduce)");
  let current = -1;
  let timer;

  function pause() {
    clearInterval(timer);
    timer = undefined;
    play.textContent = "Play";
  }

  function show(index) {
    current = Math.min(steps.length - 1, Math.max(0, index));
    steps.forEach((step, position) => {
      if (position === current) step.setAttribute("aria-current", "step");
      else step.removeAttribute("aria-current");
    });
    scrub.value = current + 1;
    scrub.setAttribute("aria-valuetext", scrub.value + " of " + steps.length);
  }

  scrub.max = steps.length;
  previous.addEventListener("click", () => { pause(); show(current - 1); });
  next.addEventListener("click", () => { pause(); show(current + 1); });
  scrub.addEventListener("input", () => { pause(); show(Number(scrub.value) - 1); });
  play.addEventListener("click", () => {
    if (timer !== undefined || motion.matches) {
      pause();
      return;
    }
    if (current < 0 || current === steps.length - 1) show(0);
    play.textContent = "Pause";
    timer = setInterval(() => {
      show(current + 1);
      if (current === steps.length - 1) pause();
    }, 2400);
  });
  function applyMotionPreference() {
    if (motion.matches) pause();
    play.disabled = motion.matches;
  }
  motion.addEventListener("change", applyMotionPreference);
  applyMotionPreference();
  controls.hidden = false;
}
