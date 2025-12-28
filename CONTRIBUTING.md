# Contributing to WinCoreUtils

First off: thank you for your interest.

WinCoreUtils is a collection of **small, focused, Windows-native command-line tools**
inspired by GNU core utilities. Each tool is intentionally simple, standalone, and
written with clarity over cleverness.

This is not a framework. It’s a toolbox.

---

## Philosophy

Before contributing, please understand the guiding principles:

- Each utility is **one executable**
- Each tool does **one thing well**
- No unnecessary dependencies
- No frameworks
- No background services
- WinAPI-first, Windows-native behavior

If a contribution moves away from these ideas, it probably doesn’t belong here.

---

## What Makes a Good Contribution

Good contributions include:

- New utilities inspired by GNU / Unix core tools
- Improvements that make existing tools clearer or more reliable
- Bug fixes that simplify logic rather than complicate it
- Better output formatting or usability improvements

Excellent contributions:
- Add value **without increasing complexity**
- Respect Windows conventions where appropriate
- Keep binaries small and fast

---

## What This Project Is *Not*

Please don’t submit PRs that:

- Rewrite tools using heavy abstractions
- Add cross-platform frameworks
- Introduce background daemons or services
- Replace WinAPI with layers of indirection
- Turn tools into “mini-applications”

This project intentionally favors **explicit code over clever code**.

---

## Code Style

- Delphi console applications
- Clear, readable procedures
- Minimal globals
- Prefer WinAPI calls over wrappers
- Comments welcome when they add clarity

If you’re unsure whether something fits, keep it simple.

---

## Adding a New Tool

1. Create a new folder at the repo root
2. Add a Delphi console project (`.dpr` + `.dproj`)
3. Add it to the group project
4. Keep it standalone
5. Document usage in the README

That’s it.

---

## License

All contributions are accepted under the **MIT License**.

By contributing, you agree that your code can be used, modified, and redistributed
freely, without restriction.

---

## Final Note

WinCoreUtils exists because building small tools is fun.

If you enjoy writing utilities that do exactly what they say — and nothing more —
you’re in the right place.

Happy coding.
