import { useEffect, useState } from "react";

export type ThemePreference = "system" | "light" | "dark";

const STORAGE_KEY = "swimresults-theme";
const listeners = new Set<(pref: ThemePreference) => void>();

function readInitialTheme(): ThemePreference {
  try {
    const saved = window.localStorage.getItem(STORAGE_KEY);
    if (saved === "light" || saved === "dark" || saved === "system") return saved;
  } catch {
    // ignore storage errors
  }
  return "system";
}

function applyTheme(pref: ThemePreference) {
  const root = document.documentElement;
  if (pref === "system") {
    root.removeAttribute("data-theme");
  } else {
    root.setAttribute("data-theme", pref);
  }
}

let currentTheme: ThemePreference | null = null;

function setSharedTheme(pref: ThemePreference) {
  currentTheme = pref;
  applyTheme(pref);
  try {
    window.localStorage.setItem(STORAGE_KEY, pref);
  } catch {
    // ignore storage errors
  }
  for (const listener of listeners) listener(pref);
}

export function useThemePreference(): [ThemePreference, (pref: ThemePreference) => void] {
  const [theme, setTheme] = useState<ThemePreference>(() => {
    if (currentTheme === null) {
      currentTheme = readInitialTheme();
      applyTheme(currentTheme);
    }
    return currentTheme;
  });

  useEffect(() => {
    listeners.add(setTheme);
    return () => {
      listeners.delete(setTheme);
    };
  }, []);

  return [theme, setSharedTheme];
}

export function ThemeToggle() {
  const [theme, setTheme] = useThemePreference();

  const cycle = () => {
    setTheme(theme === "system" ? "dark" : theme === "dark" ? "light" : "system");
  };

  const label = theme === "system" ? "Auto" : theme === "dark" ? "Dark" : "Light";

  return (
    <button
      type="button"
      className="theme-toggle"
      onClick={cycle}
      title="Farbschema umschalten (Auto / Dark / Light)"
      aria-label={`Farbschema: ${label}`}
    >
      <span aria-hidden="true">{theme === "dark" ? "☾" : theme === "light" ? "☀" : "◐"}</span>
      <span>{label}</span>
    </button>
  );
}

export function ThemeSegmented() {
  const [theme, setTheme] = useThemePreference();
  const options: { value: ThemePreference; label: string }[] = [
    { value: "system", label: "Auto" },
    { value: "light", label: "Hell" },
    { value: "dark", label: "Dunkel" },
  ];

  return (
    <div className="sort-seg" role="group" aria-label="Farbschema">
      {options.map((opt) => (
        <button
          key={opt.value}
          type="button"
          aria-pressed={theme === opt.value}
          className={`sort-seg__btn${theme === opt.value ? " sort-seg__btn--active" : ""}`}
          onClick={() => setTheme(opt.value)}
        >
          {opt.label}
        </button>
      ))}
    </div>
  );
}
