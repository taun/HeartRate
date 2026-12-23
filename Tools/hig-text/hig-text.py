#!/usr/bin/env python3
"""Print pages of Apple's Human Interface Guidelines as plain text.

    python3 -I Tools/hig-text/hig-text.py PAGE [PAGE ...]

PAGE is the page's name in its address, e.g. `lists-and-tables` for
https://developer.apple.com/design/human-interface-guidelines/lists-and-tables. The HTML pages show only their
titles to tools, so this reads each page's JSON form. With no PAGE, or `index`, it prints the index, whose
`## Pages` are its sections (getting-started, foundations, patterns, components, inputs, technologies). A
section's `## Pages` are its pages, except Components', which are groups (layout-and-organization and others),
each listing its pages. `--links PAGE` lists every page a page links to, apart from itself
and the pages above it. Exits 1 if a page can't be fetched or read.
"""
import json
import sys
import urllib.request

BASE = "https://developer.apple.com/tutorials/data/design/human-interface-guidelines"


def fetch(page):
    url = BASE + ".json" if page in ("", "index") else f"{BASE}/{page}.json"
    with urllib.request.urlopen(url, timeout=30) as response:
        return json.load(response)


def text(page):
    refs = page.get("references", {})
    out = []

    def walk(node):
        if isinstance(node, list):
            for item in node:
                walk(item)
            return
        if not isinstance(node, dict):
            return
        kind = node.get("type")
        if kind == "reference":
            # A link: its own wording if it has one, otherwise the linked page's title. Not its children, which
            # repeat the wording.
            out.append(node.get("overridingTitle") or refs.get(node.get("identifier"), {}).get("title", ""))
            return
        if kind == "text":
            out.append(node.get("text", ""))
        elif kind == "heading":
            out.append("\n## " + node.get("text", "") + "\n")
        elif kind == "codeVoice":
            out.append(node.get("code", ""))
        for value in node.values():
            if isinstance(value, (dict, list)):
                walk(value)
        if kind in ("paragraph", "listItem"):
            out.append("\n")

    walk(page.get("primaryContentSections", []))
    return "".join(out).strip()


PREFIX = "/design/human-interface-guidelines/"


def page_name(reference):
    """The page a reference's address names ("color#App-accent-colors" names "color"), or None if it isn't a page."""
    url = reference.get("url", "")
    return url[len(PREFIX):].split("#")[0] or None if url.startswith(PREFIX) else None


def contents(page):
    """The pages a section, group or the index lists, in its order."""
    refs = page.get("references", {})
    names = [page_name(refs.get(identifier, {})) for topic in page.get("topicSections", [])
             for identifier in topic.get("identifiers", [])]
    return "\n".join(dict.fromkeys(name for name in names if name))


def links(page, name):
    """Every page a page links to, apart from itself and the pages above it."""
    above = {identifier for path in page.get("hierarchy", {}).get("paths", []) for identifier in path}
    names = {page_name(reference) for identifier, reference in page.get("references", {}).items()
             if identifier not in above}
    return "\n".join(sorted(names - {None, name}))


def main(args):
    show_links = bool(args) and args[0] == "--links"
    # Names in the HIG's addresses are lowercase; the server takes any case, but links are compared by name.
    pages = [page.lower() for page in (args[1:] if show_links else args)] or ["index"]
    status = 0
    for name in pages:
        try:
            page = fetch(name)
        except Exception as error:  # network, 404, bad JSON
            print(f"hig-text: {name}: {error}", file=sys.stderr)
            status = 1
            continue
        title = page.get("metadata", {}).get("title", name)
        print(f"# {title} (https://developer.apple.com/design/human-interface-guidelines/{'' if name == 'index' else name})\n")
        if show_links:
            print(links(page, name))
        else:
            # The index, a section or a group ("components") lists its pages after what text it has.
            listed = contents(page)
            print("\n\n".join(part for part in (text(page), listed and "## Pages\n" + listed) if part))
        print()
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
