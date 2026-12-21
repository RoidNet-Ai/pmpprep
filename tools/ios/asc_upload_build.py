#!/usr/bin/env python3
"""Upload an .ipa to App Store Connect / TestFlight for migrainediary.

Upload only: the build is uploaded, waited for until VALID, and attached
to the target version (1.0) so it is ready; releaseType is forced AFTER_APPROVAL (automatic, Muhammad 2026-12-21).
It NEVER submits for review and never touches metadata/screenshots
(store_prepare.yml owns those). Idempotent: a build number ASC already
has for this version is not uploaded again.

Adapted from travel-packinglist sibling tools/ios/asc_publish.py (build
half). Auth from environment only: ASC_KEY_P8, ASC_KEY_ID, ASC_ISSUER_ID,
BUNDLE_ID. Usage: asc_upload_build.py --ipa path [--short-version 1.0]
"""
import argparse
import json
import os
import plistlib
import sys
import time
import zipfile

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"


class Client:
    def __init__(self, key_p8, key_id, issuer_id):
        self.key, self.kid, self.iss = key_p8, key_id, issuer_id
        self._tok, self._exp = None, 0

    def token(self):
        now = int(time.time())
        if self._tok and now < self._exp - 60:
            return self._tok
        self._exp = now + 780
        self._tok = jwt.encode(
            {"iss": self.iss, "iat": now, "exp": self._exp,
             "aud": "appstoreconnect-v1"}, self.key, algorithm="ES256",
            headers={"kid": self.kid, "typ": "JWT"})
        return self._tok

    def call(self, method, path, body=None, **params):
        headers = {"Authorization": "Bearer " + self.token()}
        if body is not None:
            headers["Content-Type"] = "application/json"
        r = requests.request(method, API + path, headers=headers,
                             params=params or None,
                             data=None if body is None else json.dumps(body),
                             timeout=120)
        print(method, path, "->", r.status_code, flush=True)
        if r.status_code >= 300:
            raise RuntimeError("%s %s -> %s %s"
                               % (method, path, r.status_code, r.text[:800]))
        return r.json() if r.content else {}

    def all(self, path, **params):
        out, url, first = [], path, True
        while url:
            if first:
                body = self.call("GET", url, **params)
                first = False
            else:
                body = requests.get(
                    url, headers={"Authorization": "Bearer " + self.token()},
                    timeout=120).json()
            out += body.get("data", [])
            url = (body.get("links") or {}).get("next")
        return out


def ipa_version(ipa):
    with zipfile.ZipFile(ipa) as z:
        names = [n for n in z.namelist()
                 if n.startswith("Payload/") and n.endswith(".app/Info.plist")]
        if not names:
            raise SystemExit(f"no Payload/*.app/Info.plist in {ipa}")
        info = plistlib.loads(z.read(names[0]))
    return (info.get("CFBundleShortVersionString"),
            info.get("CFBundleVersion"), info.get("CFBundleIdentifier"))


def find_build(c, app, short_version, build_number):
    for b in c.all("/v1/builds", **{"filter[app]": app, "limit": 100,
                                    "sort": "-uploadedDate"}):
        if b["attributes"].get("version") != build_number:
            continue
        pre = c.call("GET", f"/v1/builds/{b['id']}/preReleaseVersion") \
            .get("data") or {}
        if (pre.get("attributes") or {}).get("version") == short_version:
            return b
    return None


def wait_for_build(c, app, short_version, build_number, timeout=1800):
    deadline = time.time() + timeout
    while time.time() < deadline:
        b = find_build(c, app, short_version, build_number)
        state = b and b["attributes"].get("processingState")
        print("build", build_number, "processingState=", state, flush=True)
        if not b:
            ups = c.all(f"/v1/apps/{app}/buildUploads", **{"limit": 5})
            for u in ups:
                ua = u["attributes"]
                if ua.get("cfBundleVersion") == build_number:
                    errs = (ua.get("state") or {}).get("errors") or []
                    if errs:
                        raise SystemExit(f"Apple upload errors for build {build_number}: {errs}")
        if state == "VALID":
            return b
        if state == "INVALID":
            raise SystemExit(f"Apple rejected build {build_number} as "
                             "INVALID; check ASC/TestFlight for the reason")
        time.sleep(20)
    raise SystemExit(f"build {build_number} did not finish processing in "
                     f"{timeout // 60} minutes")


def upload_build(c, app, short_version, build_number, ipa):
    size = os.path.getsize(ipa)
    body = c.call("POST", "/v1/buildUploads", {"data": {
        "type": "buildUploads",
        "attributes": {"cfBundleShortVersionString": short_version,
                       "cfBundleVersion": build_number, "platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})
    upload_id = body["data"]["id"]
    body = c.call("POST", "/v1/buildUploadFiles", {"data": {
        "type": "buildUploadFiles",
        "attributes": {"fileName": os.path.basename(ipa), "fileSize": size,
                       "assetType": "ASSET", "uti": "com.apple.ipa"},
        "relationships": {"buildUpload": {
            "data": {"type": "buildUploads", "id": upload_id}}}}})
    file_id = body["data"]["id"]
    with open(ipa, "rb") as fh:
        data = fh.read()
    for op in body["data"]["attributes"]["uploadOperations"]:
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
        r = requests.request(op["method"], op["url"], headers=headers,
                             data=data[op["offset"]:op["offset"] + op["length"]],
                             timeout=600)
        print("ipa chunk", op["offset"], op["length"], "->", r.status_code,
              flush=True)
        if r.status_code >= 300:
            raise RuntimeError("ipa part failed: %s %s"
                               % (r.status_code, r.text[:300]))
    c.call("PATCH", f"/v1/buildUploadFiles/{file_id}", {"data": {
        "type": "buildUploadFiles", "id": file_id,
        "attributes": {"uploaded": True}}})
    print("uploaded", ipa, size, "bytes", flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ipa", required=True)
    ap.add_argument("--short-version", default="1.0")
    args = ap.parse_args()
    missing = [n for n in ("ASC_KEY_P8", "ASC_KEY_ID", "ASC_ISSUER_ID",
                           "BUNDLE_ID") if not os.environ.get(n)]
    if missing:
        raise SystemExit(f"missing environment: {', '.join(missing)}")
    if not os.path.isfile(args.ipa):
        raise SystemExit(f"no .ipa at {args.ipa}")
    short, number, bundle = ipa_version(args.ipa)
    print("ipa", args.ipa, "bundle=", bundle, "version=", f"{short}+{number}",
          flush=True)
    if bundle != os.environ["BUNDLE_ID"]:
        raise SystemExit(f"IPA bundle id {bundle} != {os.environ['BUNDLE_ID']}")
    if short != args.short_version:
        raise SystemExit(
            f"IPA short version {short} != target ASC version "
            f"{args.short_version}; Apple will not attach this build. "
            "Rebuild with matching --build-name.")
    c = Client(os.environ["ASC_KEY_P8"], os.environ["ASC_KEY_ID"],
               os.environ["ASC_ISSUER_ID"])
    apps = c.all("/v1/apps", **{"filter[bundleId]": bundle, "limit": 5})
    if not apps:
        raise SystemExit(f"no ASC app with bundle id {bundle}")
    app = apps[0]["id"]
    print("app", bundle, "->", app, flush=True)
    versions = c.all(f"/v1/apps/{app}/appStoreVersions",
                     **{"filter[platform]": "IOS", "limit": 50})
    ver = next((v for v in versions
                if v["attributes"].get("versionString") == short), None)
    if ver is None:
        raise SystemExit(f"ASC version {short} not found; not creating one")
    print("version", short, ver["attributes"].get("appStoreState"),
          "releaseType=", ver["attributes"].get("releaseType"), flush=True)
    if ver["attributes"].get("releaseType") != "AFTER_APPROVAL":
        c.call("PATCH", f"/v1/appStoreVersions/{ver['id']}", {"data": {
            "type": "appStoreVersions", "id": ver["id"],
            "attributes": {"releaseType": "AFTER_APPROVAL"}}})
        print("releaseType set AFTER_APPROVAL", flush=True)

    existing = find_build(c, app, short, number)
    if existing and existing["attributes"].get("processingState") == "VALID":
        build = existing
        print("ASC already has VALID build", number, "; not re-uploading",
              flush=True)
    elif existing:
        build = wait_for_build(c, app, short, number)
    else:
        upload_build(c, app, short, number, args.ipa)
        build = wait_for_build(c, app, short, number)

    current = c.call("GET", f"/v1/appStoreVersions/{ver['id']}/build") \
        .get("data")
    if current and current["id"] == build["id"]:
        print("build already attached to version", short, flush=True)
    else:
        c.call("PATCH", f"/v1/appStoreVersions/{ver['id']}/relationships/build",
               {"data": {"type": "builds", "id": build["id"]}})
        print("build", number, "attached to version", short, flush=True)
    if build["attributes"].get("usesNonExemptEncryption") is not False:
        c.call("PATCH", f"/v1/builds/{build['id']}", {"data": {
            "type": "builds", "id": build["id"],
            "attributes": {"usesNonExemptEncryption": False}}})
        print("export compliance usesNonExemptEncryption=false set",
              flush=True)
    back = c.call("GET", f"/v1/appStoreVersions/{ver['id']}")["data"]
    print("VERIFY version", back["attributes"].get("versionString"),
          back["attributes"].get("appStoreState"),
          "releaseType=", back["attributes"].get("releaseType"), flush=True)
    print("RESULT build uploaded to ASC/TestFlight and attached; "
          "NOT submitted for review")
    return 0


if __name__ == "__main__":
    sys.exit(main())
