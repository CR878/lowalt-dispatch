import { useEffect, useRef } from "react";

/** Reveal individual content items once they enter the viewport. */
export function useLandingMotion() {
  const root = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const element = root.current;
    if (!element) return;
    const preference = matchMedia("(prefers-reduced-motion: reduce)");
    let observer: IntersectionObserver | undefined;
    const items = element.querySelectorAll<HTMLElement>("[data-reveal-item]");
    const revealed = new WeakSet<Element>();
    const reveal = (item: Element) => {
      revealed.add(item);
      item.classList.remove("reveal-pending");
      observer?.unobserve(item);
    };
    const revealFocus = (event: FocusEvent) => {
      if (event.target instanceof Element) {
        const item = event.target.closest("[data-reveal-item]");
        if (item) reveal(item);
      }
    };
    const configure = () => {
      observer?.disconnect();
      let reduced = preference.matches;
      try {
        reduced ||= localStorage.getItem("aeris-motion") === "reduced";
      } catch {
        /* Use OS preference when storage is unavailable. */
      }
      element.dataset.motion = reduced ? "reduced" : "full";
      items.forEach((item) => item.classList.remove("reveal-pending"));
      if (reduced || !("IntersectionObserver" in window)) return;
      observer = new IntersectionObserver(
        (entries) => {
          entries.forEach((entry) => {
            if (entry.isIntersecting) reveal(entry.target);
          });
        },
        { threshold: 0, rootMargin: "0px 0px -36px" },
      );
      items.forEach((item) => {
        const isBelowFold = item.getBoundingClientRect().top >= innerHeight;
        if (!isBelowFold || item.contains(document.activeElement)) {
          revealed.add(item);
          return;
        }
        if (revealed.has(item)) return;
        item.classList.add("reveal-pending");
        observer?.observe(item);
      });
    };
    const onStorage = (event: StorageEvent) => {
      if (event.key === null || event.key === "aeris-motion") configure();
    };
    configure();
    element.addEventListener("focusin", revealFocus);
    preference.addEventListener("change", configure);
    window.addEventListener("storage", onStorage);
    return () => {
      observer?.disconnect();
      items.forEach((item) => item.classList.remove("reveal-pending"));
      element.removeEventListener("focusin", revealFocus);
      preference.removeEventListener("change", configure);
      window.removeEventListener("storage", onStorage);
    };
  }, []);
  return root;
}
