#!/usr/bin/env python3
"""Sets up App Store signing. Run once, and again each year when the profiles expire. See RELEASE.md.

    python3 scripts/signing-setup.py

Reads ~/.emberkiln.env, or the file named in EMBERKILN_ENV. With the App Store Connect API key it:

1. registers the app's bundle ID, if it isn't yet;
2. creates an App Store profile for it, with the team's existing distribution certificate, and installs it;
3. checks that the signing keychain has a valid Apple Distribution identity;
4. says whether the app exists in App Store Connect. (It has to be created by hand, once.)

Prints no secrets. Needs only Python and openssl.
"""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

HOME = os.path.expanduser("~")
BUNDLE_ID = "tools.prathamesh.emberkiln"
TARGETS = (  # bundle ID, name in the developer portal (letters, digits and spaces), profile name (EK_PROFILE in Xcode)
    (BUNDLE_ID, "Emberkiln", "Emberkiln App Store"),
)
SIGN_DIR = os.path.join(HOME, ".appstoreconnect", "signing")
PROFILE_DIR = os.path.join(HOME, "Library", "MobileDevice", "Provisioning Profiles")
ENV_FILE = os.environ.get("EMBERKILN_ENV") or os.path.join(HOME, ".emberkiln.env")
REQUIRED = ("DEVELOPMENT_TEAM", "ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH", "SIGNING_KEYCHAIN")


def load_env():
    env = {}
    with open(ENV_FILE) as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                key, value = line.split("=", 1)
                env[key] = os.path.expandvars(value)
    env.update({k: v for k, v in os.environ.items() if k in REQUIRED})
    missing = [name for name in REQUIRED if not env.get(name)]
    if missing:
        raise SystemExit(f"signing-setup: missing from {ENV_FILE}: {', '.join(missing)}")
    return env


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def make_token(env):
    """An ES256 JWT for the App Store Connect API, signed with openssl."""
    now = int(time.time())
    head = b64url(json.dumps({"alg": "ES256", "kid": env["ASC_KEY_ID"], "typ": "JWT"}).encode())
    body = b64url(json.dumps({"iss": env["ASC_ISSUER_ID"], "iat": now, "exp": now + 900,
                              "aud": "appstoreconnect-v1"}).encode())
    message = head + b"." + body
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", env["ASC_KEY_PATH"]],
                         input=message, capture_output=True, check=True).stdout
    index = 2 if der[1] < 0x80 else 3
    parts = []
    for _ in range(2):
        length = der[index + 1]
        parts.append(der[index + 2:index + 2 + length].lstrip(b"\0").rjust(32, b"\0"))
        index += 2 + length
    return (message + b"." + b64url(parts[0] + parts[1])).decode()


def api(token, method, path, payload=None):
    data = json.dumps(payload).encode() if payload is not None else None
    request = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, data=data, method=method,
                                     headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            raw = response.read()  # DELETE answers 204 with an empty body
            return response.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or b"{}")


def fail(step, status, body):
    detail = (body.get("errors") or [{}])[0]
    raise SystemExit(f"signing-setup: {step} failed (HTTP {status}): {detail.get('title')} - {detail.get('detail')}")


def set_up(token, bundle_id, portal_name, profile_name):
    # 1. Bundle ID.
    status, body = api(token, "GET", f"/v1/bundleIds?filter[identifier]={bundle_id}")
    if status != 200:
        fail("looking up the bundle ID", status, body)
    ids = [d["id"] for d in body["data"] if d["attributes"]["identifier"] == bundle_id]
    if ids:
        print(f"signing-setup: bundle ID {bundle_id} already registered")
    else:
        status, body = api(token, "POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {
            "identifier": bundle_id, "name": portal_name, "platform": "IOS"}}})
        if status != 201:
            fail("registering the bundle ID", status, body)
        ids = [body["data"]["id"]]
        print(f"signing-setup: registered bundle ID {bundle_id}")

    # 2. Provisioning profile, with the team's existing distribution certificate.
    cert_file = os.path.join(SIGN_DIR, "distribution.id")
    if not os.path.exists(cert_file):
        raise SystemExit("signing-setup: no distribution certificate id at ~/.appstoreconnect/signing/distribution.id")
    cert_id = open(cert_file).read().strip()
    status, body = api(token, "GET", f"/v1/profiles?filter[name]={urllib.parse.quote(profile_name)}")
    if status != 200:
        fail("looking up the profile", status, body)
    for old in body["data"]:
        if old["attributes"]["name"] != profile_name:
            continue
        status, body = api(token, "DELETE", f"/v1/profiles/{old['id']}")  # replace, so re-runs install a fresh one
        if status != 204:
            fail("deleting the old profile", status, body)
    status, body = api(token, "POST", "/v1/profiles", {"data": {"type": "profiles",
        "attributes": {"name": profile_name, "profileType": "IOS_APP_STORE"},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": ids[0]}},
                          "certificates": {"data": [{"type": "certificates", "id": cert_id}]}}}})
    if status != 201:
        fail("creating the profile", status, body)
    attrs = body["data"]["attributes"]
    os.makedirs(PROFILE_DIR, exist_ok=True)
    with open(os.path.join(PROFILE_DIR, attrs["uuid"] + ".mobileprovision"), "wb") as f:
        f.write(base64.b64decode(attrs["profileContent"]))
    print(f"signing-setup: profile \"{profile_name}\" installed, expires {attrs['expirationDate']}")


def main():
    env = load_env()
    token = make_token(env)

    for bundle_id, portal_name, profile_name in TARGETS:
        set_up(token, bundle_id, portal_name, profile_name)

    # 3. Signing identity.
    out = subprocess.run(["security", "find-identity", "-v", "-p", "codesigning", env["SIGNING_KEYCHAIN"]],
                         capture_output=True, text=True).stdout
    if "Apple Distribution" not in out:
        raise SystemExit("signing-setup: the signing keychain has no valid Apple Distribution identity")
    print("signing-setup: signing keychain has a valid Apple Distribution identity")

    # 4. App Store Connect app record.
    status, body = api(token, "GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}")
    if status != 200:
        fail("looking up the app", status, body)
    apps = [a for a in body["data"] if a["attributes"]["bundleId"] == BUNDLE_ID]
    if apps:
        print(f"signing-setup: App Store Connect app record exists: \"{apps[0]['attributes']['name']}\"")
    else:
        print("signing-setup: the app isn't in App Store Connect yet. Create it by hand: see RELEASE.md")
        sys.exit(2)


if __name__ == "__main__":
    main()
