"""Check paired, trusted Rails option fragments in isolated single-select forms."""

import argparse
import json
from pathlib import Path

from playwright.sync_api import sync_playwright


def observe(html, executable):
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=executable, chromium_sandbox=True)
        try:
            page = browser.new_page(offline=True)
            page.set_content(html, wait_until="domcontentloaded")
            values = page.evaluate("""() => Array.from(document.forms, (form, i) => {
              const select = form.elements.chosen;
              const index = select.selectedIndex;
              const initial = new FormData(form).get("chosen");
              select.selectedIndex = Math.floor(i / 2);
              return [index, initial, new FormData(form).get("chosen")];
            })""")
            return browser.version, values
        finally:
            browser.close()


def compare(rows, values):
    if not rows or len(values) != 2 * len(rows):
        raise ValueError("incomplete observation")
    first = rows[0]
    for i, row in enumerate(rows):
        if values[2 * i] != [i, row["oldValue"], row["oldValue"]]:
            raise ValueError("unexpected original selection")
        if values[2 * i + 1] != [0, first["newValue"], row["newValue"]]:
            raise ValueError("unexpected shifted selection")
    return sum(row["oldSql"] != first["newSql"] for row in rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rows", type=Path)
    parser.add_argument("forms", type=Path)
    parser.add_argument("--chromium", default="/usr/bin/chromium")
    args = parser.parse_args()
    data = json.loads(args.rows.read_text())
    version, observed = observe(args.forms.read_text(), args.chromium)
    print(version, len(data), compare(data, observed))
