"""Render the bundled Kebab policies as standalone HTML for a static host."""

import argparse
import json
from html import escape
from pathlib import Path
from shutil import copyfile

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "kebab/kebab/LegalPolicies.json"


def page(title, content, stylesheet):
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{escape(title)} · Kebab</title>
  <link rel="stylesheet" href="{stylesheet}">
</head>
<body>
  <main>{content}</main>
</body>
</html>
"""


def build(output):
    book = json.loads(SOURCE.read_text(encoding="utf-8"))
    policies = book["policies"]
    output.mkdir(parents=True, exist_ok=True)
    copyfile(HERE / "legal.css", output / "legal.css")
    links = []
    for slug in ("privacy", "terms"):
        policy = policies[slug]
        title = escape(policy["title"])
        links.append(f'<li><a href="{slug}/index.html">{title}</a></li>')
        parts = [
            '<nav aria-label="Legal"><a href="../index.html">Kebab legal</a></nav>',
            f'<article><h1>{title}</h1>',
            f'<p>{escape(book["notice"])}</p>',
        ]
        for section in policy["sections"]:
            parts.append(f'<h2>{escape(section["heading"])}</h2>')
            parts.extend(f'<p>{escape(text)}</p>' for text in section["paragraphs"])
        parts.append('</article>')
        directory = output / slug
        directory.mkdir(exist_ok=True)
        (directory / "index.html").write_text(
            page(policy["title"], "\n".join(parts), "../legal.css"), encoding="utf-8"
        )
    contents = '<h1>Kebab legal</h1><nav aria-label="Policies"><ul>' + "".join(links) + '</ul></nav>'
    (output / "index.html").write_text(page("Legal", contents, "legal.css"), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="destination for publishable files")
    build(parser.parse_args().output)
