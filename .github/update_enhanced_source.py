#!/usr/bin/env python3
"""Adds a release to apps_enhanced.json (AltStore/SideStore source for the Enhanced Edition).

Env: VERSION, TAG, IPA_URL, IPA_SIZE, IPA_SHA256, COMMIT, REPO
"""
import json
import os
from datetime import datetime, timezone

PATH = "apps_enhanced.json"


def upstream_permissions():
    with open(".github/apps_ss_lc.json") as f:
        return json.load(f)["apps"][0]["appPermissions"]

KEEP = 15

repo = os.environ.get("REPO", "SnoopyTools/LiveContainer")
raw = f"https://raw.githubusercontent.com/{repo}/main"
upstream_raw = "https://raw.githubusercontent.com/LiveContainer/LiveContainer/main"

version = os.environ["VERSION"]
tag = os.environ["TAG"]
entry = {
    "version": version,
    "buildVersion": version,
    "date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "localizedDescription": (
        f"Enhanced Edition build {tag} (commit {os.environ.get('COMMIT', '')[:7]}).\n"
        "Adds app folders, seamless app switching (three-finger gesture / floating Home button), "
        "a running-app switcher and fullscreen multitasking.\n"
        f"Release notes: https://github.com/{repo}/releases/tag/{tag}"
    ),
    "downloadURL": os.environ["IPA_URL"],
    "size": int(os.environ["IPA_SIZE"]),
    "minOSVersion": "15.0",
}

if os.path.exists(PATH):
    with open(PATH) as f:
        source = json.load(f)
else:
    source = {}

source.update({
    "name": "LiveContainer Enhanced",
    "identifier": "com.snoopytools.livecontainer.enhanced",
    "subtitle": "LiveContainer + SideStore with folders and seamless app switching.",
    "description": "Unofficial Enhanced Edition of LiveContainer + integrated SideStore. "
                   f"Source code (AGPL-3.0): https://github.com/{repo}",
    "website": f"https://github.com/{repo}",
    "tintColor": "#0784FC",
    "iconURL": f"{raw}/screenshots/AppIcon1024.png",
    "headerURL": f"{raw}/screenshots/header.png",
    "news": source.get("news", []),
})

apps = source.get("apps") or [{}]
app = apps[0]
if os.environ.get("IPA_SHA256"):
    entry["sha256"] = os.environ["IPA_SHA256"]

versions = [v for v in app.get("versions", []) if v.get("version") != version]
versions.insert(0, entry)
versions = versions[:KEEP]

app.update({
    "name": "LiveContainer Enhanced",
    "bundleIdentifier": "com.kdt.livecontainer",
    "developerName": "SnoopyTools (based on LiveContainer Team)",
    "subtitle": "Run iOS apps without installing them — now with folders and app switching.",
    "localizedDescription": "LiveContainer + built-in SideStore, Enhanced Edition: iOS-style app folders, "
                            "return to LiveContainer with a three-finger swipe or floating Home button, "
                            "switch between running apps without restarting them.",
    "iconURL": f"{raw}/screenshots/AppIcon1024.png",
    "tintColor": "#0784FC",
    "category": "utilities",
    "screenshotURLs": [f"{raw}/screenshots/1.png"],
    "beta": False,
    # Legacy (AltStore 1.x style) fields mirror the newest version
    "version": entry["version"],
    "versionDate": entry["date"],
    "versionDescription": entry["localizedDescription"],
    "downloadURL": entry["downloadURL"],
    "size": entry["size"],
    "versions": versions,
    # Same permissions upstream declares for LiveContainer + SideStore (identical entitlements).
    "appPermissions": upstream_permissions(),
})
source["apps"] = [app]

with open(PATH, "w") as f:
    json.dump(source, f, indent=2, ensure_ascii=False)
    f.write("\n")
print(f"{PATH}: added {version} ({tag}), {len(versions)} versions")
