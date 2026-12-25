#!/usr/bin/env python3
"""Says how the latest uploads are doing on TestFlight. Prints no secrets or testers' details.

Only reads, unless it is run with --notes: then Config/WhatToTest.txt becomes the latest build's "What to Test".
"""
import importlib.util
import os
import sys

spec = importlib.util.spec_from_file_location("setup", os.path.join(os.path.dirname(os.path.abspath(__file__)), "signing-setup.py"))
setup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(setup)


def get(token, path):
    status, body = setup.api(token, "GET", path)
    if status != 200:
        setup.fail("reading " + path.split("?")[0], status, body)
    return body


token = setup.make_token(setup.load_env())
apps = [a for a in get(token, f"/v1/apps?filter[bundleId]={setup.BUNDLE_ID}")["data"]
        if a["attributes"]["bundleId"] == setup.BUNDLE_ID]
if not apps:
    raise SystemExit("The app isn't in App Store Connect.")
app = apps[0]
print("App:", app["attributes"]["name"])
builds = get(token, f"/v1/builds?filter[app]={app['id']}&sort=-uploadedDate&limit=3&include=buildBetaDetail")
details = {d["id"]: d["attributes"] for d in builds.get("included", [])}
for build in builds["data"]:
    a = build["attributes"]
    detail = details.get(((build["relationships"].get("buildBetaDetail") or {}).get("data") or {}).get("id"), {})
    print(f"Build {a['version']}: {a['processingState']}, internal testing: {detail.get('internalBuildState', 'not yet')}")
if not builds["data"]:
    print("No builds yet. Apple may still be receiving the upload.")
for group in get(token, f"/v1/betaGroups?filter[app]={app['id']}")["data"]:
    a = group["attributes"]
    testers = get(token, f"/v1/betaGroups/{group['id']}/betaTesters?limit=200")["data"]
    kind = "internal" if a["isInternalGroup"] else "external"
    print(f"Group \"{a['name']}\" ({kind}): {len(testers)} testers, gets every build: {a.get('hasAccessToAllBuilds')}")

if "--notes" in sys.argv[1:] and builds["data"]:
    build = builds["data"][0]
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    with open(os.path.join(root, "Config", "WhatToTest.txt"), encoding="utf-8") as file:
        notes = {"whatsNew": file.read().strip()}
    texts = get(token, f"/v1/builds/{build['id']}/betaBuildLocalizations")["data"]
    mine = next((t for t in texts if t["attributes"]["locale"] == "en-US"), None)
    if mine:
        status, body = setup.api(token, "PATCH", f"/v1/betaBuildLocalizations/{mine['id']}", {
            "data": {"type": "betaBuildLocalizations", "id": mine["id"], "attributes": notes}})
    else:
        status, body = setup.api(token, "POST", "/v1/betaBuildLocalizations", {
            "data": {"type": "betaBuildLocalizations", "attributes": {"locale": "en-US", **notes},
                     "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}}}})
    if status not in (200, 201):
        setup.fail("saving the notes", status, body)
    print(f"Saved the notes for build {build['attributes']['version']}.")
