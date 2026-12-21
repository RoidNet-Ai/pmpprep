#!/usr/bin/env python3
"""Certificate inventory proof for ios_publish.yml.

Usage:
  asc_cert_snapshot.py snapshot <file>   list certificate ids/types, save ids
  asc_cert_snapshot.py verify <file>     list again; exit 1 if the set changed

Proves a build created and revoked no certificates (Muhammad, 2026-12-16:
manual signing pinned to ZJCMV85R8V, never create/revoke in CI).
Auth from environment only: ASC_KEY_P8, ASC_KEY_ID, ASC_ISSUER_ID.
Only certificate ids/types/expiry are printed, never key material.
"""
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
PINNED = "ZJCMV85R8V"


def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900,
         "aud": "appstoreconnect-v1"}, os.environ["ASC_KEY_P8"],
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def certificates():
    out, url = [], API + "/v1/certificates?limit=200"
    while url:
        r = requests.get(url, headers={"Authorization": "Bearer " + token()},
                         timeout=60)
        if r.status_code >= 300:
            raise SystemExit(f"GET /v1/certificates -> {r.status_code} "
                             f"{r.text[:500]}")
        data = r.json()
        out += data.get("data", [])
        url = (data.get("links") or {}).get("next")
    return out


def main():
    mode, path = sys.argv[1], sys.argv[2]
    certs = certificates()
    ids = sorted(c["id"] for c in certs)
    for c in sorted(certs, key=lambda x: x["id"]):
        a = c["attributes"]
        print("CERT", c["id"], a.get("certificateType"),
              "expires", a.get("expirationDate"),
              "<- pinned" if c["id"] == PINNED else "")
    print("CERT_COUNT", len(ids))
    if PINNED not in ids:
        raise SystemExit(f"pinned certificate {PINNED} is absent; "
                         "fail closed, nothing will be created")
    if mode == "snapshot":
        with open(path, "w", encoding="utf-8") as fh:
            json.dump(ids, fh)
        print("snapshot saved to", path)
        return 0
    if mode == "verify":
        with open(path, encoding="utf-8") as fh:
            before = json.load(fh)
        if before != ids:
            print("CERT_SET_CHANGED before=", before, "after=", ids)
            return 1
        print("CERT_SET_UNCHANGED: no certificate created or revoked")
        return 0
    raise SystemExit("usage: asc_cert_snapshot.py snapshot|verify <file>")


if __name__ == "__main__":
    sys.exit(main())
