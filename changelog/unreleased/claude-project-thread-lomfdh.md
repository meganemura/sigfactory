- `sigfactory rbs`, `check`, and `init` stop with exit 2 when `sig/sigfactory/` holds a file that sigfactory did not write, and name the file and where to move it. They removed or replaced it, and `check` did so without a word. Your own signature files belong elsewhere under `sig/`, where sigfactory only reads them.
- `sigfactory untyped` no longer says "update sigfactory" where the app or another gem defines a library's method again.
  An update does not bring the type back there, so the fix now says to leave the method to the gem, or to declare it in the app's own signature files.
