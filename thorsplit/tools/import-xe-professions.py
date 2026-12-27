#!/usr/bin/env python3
"""Build a local guide-only addon from an XE QoL release ZIP."""

import argparse
from pathlib import Path
from zipfile import ZIP_DEFLATED, BadZipFile, ZipFile

ADDON = "ThorCompanionXEProfessions"
DATA = "XE_Economy/Data/Professions.lua"
TOC = "XE_Economy/XE_Economy.toc"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Downloaded XE QoL release ZIP")
    parser.add_argument("output", type=Path, help="New guide-only ZIP for Interface/AddOns")
    args = parser.parse_args()
    try:
        with ZipFile(args.source) as source:
            data = source.read(DATA).decode("utf-8-sig")
            metadata = source.read(TOC).decode("utf-8-sig").splitlines()
            notice = source.read("XE/NOTICE.txt")
        if "NS.ProfData =" not in data:
            parser.error("unrecognized XE profession data format")
        headers = [line for line in metadata if line.startswith(("## Interface:", "## Version:"))]
        if len(headers) != 2:
            parser.error("missing interface or version metadata in XE Economy")
        toc = "\n".join([
            *headers,
            "## Title: ThorCompanion - XE Profession Guides",
            "## Notes: Profession route data imported from a local XE QoL archive.",
            "## Author: XE (guide data)",
            "Routes.lua",
            "",
        ])
        routes = (
            "local _, namespace = ...\n"
            "local function loadRoutes(...)\n"
            + data.rstrip()
            + '\nend\nloadRoutes("XE", namespace)\n'
            "_G.ThorCompanionXEProfessionData = namespace.ProfData\n"
        )
        with ZipFile(args.output, "x", ZIP_DEFLATED) as output:
            output.writestr(f"{ADDON}/{ADDON}.toc", toc)
            output.writestr(f"{ADDON}/Routes.lua", routes)
            output.writestr(f"{ADDON}/NOTICE.txt", notice)
    except (OSError, KeyError, BadZipFile, UnicodeError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
