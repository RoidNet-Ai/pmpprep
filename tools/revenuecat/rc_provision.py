#!/usr/bin/env python3
"""Provision RevenueCat for pmpprep via API v2 (idempotent):
project, Play + App Store apps, store credentials from CI secrets,
6 products per platform, entitlement pro, default + discount
offerings with packages. Prints ids and flags only, never secrets.
The public SDK keys (goog_/appl_) are not exposed by API v2; they are
read once from the RevenueCat dashboard by the owner and stored as
repo secrets RC_ANDROID_KEY / RC_IOS_KEY."""
import json, os, sys, urllib.error, urllib.request

API = "https://api.revenuecat.com/v2"
PKG = "com.roidnet.pmpprep"
SUFFIXES = ["pro_weekly", "pro_monthly", "pro_yearly", "pro_lifetime",
            "pro_yearly_discount", "pro_lifetime_discount"]
TYPES = {s: ("non_consumable" if "lifetime" in s else "subscription")
         for s in SUFFIXES}
DEFAULT_PACKAGES = {"pro_weekly": "$rc_weekly", "pro_monthly": "$rc_monthly",
                    "pro_yearly": "$rc_yearly", "pro_lifetime": "$rc_lifetime"}
DISCOUNT_PACKAGES = {"pro_yearly_discount": "$rc_yearly",
                     "pro_lifetime_discount": "$rc_lifetime"}
FAIL = []
MODE = sys.argv[1] if len(sys.argv) > 1 else "inspect"
print("MODE", MODE)
print("SECRET_PRESENCE", {k: bool(os.environ.get(k)) for k in (
    "REVENUECAT_DEV_KEY", "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON", "ASC_KEY_P8",
    "ASC_SUBSCRIPTION_KEY_P8", "ASC_SUBSCRIPTION_KEY_ID",
    "ASC_SUBSCRIPTION_ISSUER_ID", "RC_ANDROID_KEY", "RC_IOS_KEY")})

def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method, headers={
        "Authorization": "Bearer " + os.environ["REVENUECAT_DEV_KEY"],
        "Content-Type": "application/json", "Accept": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            raw = resp.read().decode("utf-8", "replace")
            return resp.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        if e.code == 429:
            print("429 RATE LIMIT - HARD STOP", method, path); sys.exit(3)
        raw = e.read().decode("utf-8", "replace")
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {"raw": raw[:400]}

def list_all(path):
    items, url = [], path + ("&" if "?" in path else "?") + "limit=100"
    while url:
        status, data = call("GET", url.replace(API, "") if url.startswith(API) else url)
        if status >= 300:
            print("GET", url, "->", status, json.dumps(data)[:400]); FAIL.append(url); break
        items += data.get("items", [])
        nxt = data.get("next_page")
        url = nxt if nxt else None
    return items

def write(label, path, body):
    status, data = call("POST", path, body)
    print(label, "->", status, "" if status < 300 else json.dumps(data)[:400])
    if status >= 300:
        FAIL.append(label)
    return data

# Project
projects = list_all("/projects")
print("PROJECTS_TOTAL", len(projects),
      "pmpprep_like", [(p.get("id"), p.get("name")) for p in projects
                       if "pmp" in (p.get("name") or "").lower()])
project = next((p for p in projects if p["name"] == "pmpprep"), None)
if not project and MODE != "apply":
    print("PROJECT_MISSING pmpprep (inspect mode, nothing created)")
    sys.exit(0)
if not project:
    project = write("create project", "/projects", {"name": "pmpprep"})
PID = project.get("id")
print("PROJECT", PID, project.get("name"))
if not PID:
    sys.exit(1)

# Apps
apps = list_all(f"/projects/{PID}/apps")
def find_app(kind):
    return next((a for a in apps if a.get("type") == kind), None)
play = find_app("play_store")
if not play:
    play = write("create play app", f"/projects/{PID}/apps",
                 {"name": "pmpprep", "type": "play_store",
                  "play_store": {"package_name": PKG}})
ios = find_app("app_store")
if not ios:
    ios = write("create ios app", f"/projects/{PID}/apps",
                {"name": "pmpprep", "type": "app_store",
                 "app_store": {"bundle_id": PKG}})
print("APPS play=", play.get("id"), "ios=", ios.get("id"))

def flag_summary(app):
    out = {}
    for section in ("play_store", "app_store"):
        for k, v in (app.get(section) or {}).items():
            if k.endswith("_configured"):
                out[f"{section}.{k}"] = v
    return out

def dump_state(tag):
    print(f"== {tag} ==")
    apps2 = list_all(f"/projects/{PID}/apps")
    app_type = {a["id"]: a.get("type") for a in apps2}
    for a in apps2:
        ident = (a.get("play_store") or {}).get("package_name") or \
            (a.get("app_store") or {}).get("bundle_id")
        print(" APP", a["id"], a.get("type"), a.get("name"), ident,
              json.dumps(flag_summary(a)))
    products2 = list_all(f"/projects/{PID}/products")
    print(" PRODUCTS", len(products2))
    for pr in sorted(products2, key=lambda x: (str(app_type.get(x.get("app_id"))),
                                               x.get("store_identifier") or "")):
        print("  ", app_type.get(pr.get("app_id")), pr.get("store_identifier"),
              pr.get("type"), pr.get("state"), pr["id"])
    prod_by_id = {pr["id"]: pr for pr in products2}
    for e in list_all(f"/projects/{PID}/entitlements"):
        ids = [x["id"] for x in list_all(
            f"/projects/{PID}/entitlements/{e['id']}/products")]
        print(" ENTITLEMENT", e.get("lookup_key"), e["id"], "products", len(ids),
              sorted(f"{app_type.get(prod_by_id[i].get('app_id'))}:"
                     f"{prod_by_id[i].get('store_identifier')}"
                     for i in ids if i in prod_by_id))
    for o in list_all(f"/projects/{PID}/offerings"):
        print(" OFFERING", o.get("lookup_key"), o["id"],
              "current=", o.get("is_current"))
        for pkg2 in list_all(f"/projects/{PID}/offerings/{o['id']}/packages"):
            raw = list_all(f"/projects/{PID}/packages/{pkg2['id']}/products")
            attached = []
            for x in raw:
                pid2 = x.get("id") or x.get("product_id") or \
                    (x.get("product") or {}).get("id")
                if pid2:
                    attached.append(pid2)
                else:
                    print("   PKG_PRODUCT_SHAPE", sorted(x.keys()))
            print("   PKG", pkg2.get("lookup_key"), pkg2["id"], sorted(
                f"{app_type.get(prod_by_id[i].get('app_id'))}:"
                f"{prod_by_id[i].get('store_identifier')}"
                for i in attached if i in prod_by_id))

if MODE == "keys":
    # Print GitHub-secrets sealed-box ciphertexts of the public SDK
    # keys (safe in logs); the caller PUTs them as repo secrets
    # RC_ANDROID_KEY / RC_IOS_KEY. Key values never print.
    import base64
    from nacl import encoding, public
    pub = public.PublicKey(os.environ["GH_SECRETS_PUBLIC_KEY"],
                           encoding.Base64Encoder())
    box = public.SealedBox(pub)
    for a in list_all(f"/projects/{PID}/apps"):
        if a.get("type") not in ("play_store", "app_store"):
            continue
        st, d = call("GET", f"/projects/{PID}/apps/{a['id']}/public_api_keys")
        items = d.get("items", [])
        prod = [i for i in items if i.get("environment") == "production"] or items
        if not prod:
            print("KEY_MISSING", a.get("type")); continue
        key = prod[0]["key"]
        label = "ANDROID" if a["type"] == "play_store" else "IOS"
        print(f"KEY_PREFIX_{label}", key[:5], "len", len(key))
        print(f"ENCRYPTED_{label}",
              base64.b64encode(box.encrypt(key.encode())).decode())
    sys.exit(0)
if MODE != "apply":
    dump_state("INSPECT")
    # Probe whether API v2 exposes public SDK keys (field names only,
    # never values) so RC_ANDROID_KEY/RC_IOS_KEY can be wired by CI.
    for a in list_all(f"/projects/{PID}/apps"):
        if a.get("type") == "test_store":
            continue
        st, d = call("GET", f"/projects/{PID}/apps/{a['id']}")
        print("APP_DETAIL", a.get("type"), st, sorted(d.keys()))
        for suffix in ("public_api_keys", "api_keys"):
            st, d = call("GET", f"/projects/{PID}/apps/{a['id']}/{suffix}")
            items = d.get("items", []) if isinstance(d, dict) else []
            print("APP_KEYS_PROBE", a.get("type"), suffix, st,
                  "items", len(items),
                  [sorted(i.keys()) for i in items[:1]])
    sys.exit(0)

# Store credentials from CI secrets (flags only in output)
if os.environ.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON") and play.get("id"):
    write("push play credentials", f"/projects/{PID}/apps/{play['id']}",
          {"play_store": {"package_name": PKG,
                          "play_service_account_credentials_json":
                              os.environ["GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"]}})
if os.environ.get("ASC_KEY_P8") and ios.get("id"):
    write("push asc credentials", f"/projects/{PID}/apps/{ios['id']}",
          {"app_store": {
              "bundle_id": PKG,
              "app_store_connect_api_key": os.environ["ASC_KEY_P8"],
              "app_store_connect_api_key_id": os.environ["ASC_KEY_ID"],
              "app_store_connect_api_key_issuer": os.environ["ASC_ISSUER_ID"],
              "subscription_private_key": os.environ["ASC_SUBSCRIPTION_KEY_P8"],
              "subscription_key_id": os.environ["ASC_SUBSCRIPTION_KEY_ID"],
              "subscription_key_issuer": os.environ["ASC_SUBSCRIPTION_ISSUER_ID"],
              "app_store_connect_vendor_number": "91129713"}})

# Products: store id shape com.roidnet.pmpprep.<suffix> both platforms
products = list_all(f"/projects/{PID}/products")
by_key = {(p.get("app_id"), p.get("store_identifier")): p for p in products}
created = {}
for app in (play, ios):
    if not app.get("id"):
        continue
    for suf in SUFFIXES:
        # Play subscriptions need subscriptionId:basePlanId; the
        # qualified discount id is too long for Play, plain id used.
        if app.get("type") == "play_store" and "lifetime" not in suf:
            store_id = ("pro_yearly_discount:yearly-discount"
                        if suf == "pro_yearly_discount"
                        else f"{PKG}.{suf}:{suf[4:]}")
        elif app.get("type") == "app_store" and suf.endswith("_discount"):
            # Apple canonical discount ids are burned for pmpprep;
            # live Apple ids carry the _offer suffix (contains-match
            # in code still resolves the discount kinds).
            store_id = f"{PKG}.{suf}_offer"
        else:
            store_id = f"{PKG}.{suf}"
        existing = by_key.get((app["id"], store_id))
        if existing:
            created[(app["id"], suf)] = existing
        else:
            created[(app["id"], suf)] = write(
                f"create product {app.get('type')} {suf}",
                f"/projects/{PID}/products",
                {"store_identifier": store_id, "app_id": app["id"],
                 "type": TYPES[suf], "display_name": suf})
print("PRODUCTS", len([v for v in created.values() if v.get("id")]))

# Entitlement pro + attach all products
ents = list_all(f"/projects/{PID}/entitlements")
ent = next((e for e in ents if e.get("lookup_key") == "pro"), None)
if not ent:
    ent = write("create entitlement", f"/projects/{PID}/entitlements",
                {"lookup_key": "pro", "display_name": "Pro"})
if ent.get("id"):
    attached = {p["id"] for p in list_all(f"/projects/{PID}/entitlements/{ent['id']}/products")}
    missing = [v["id"] for v in created.values() if v.get("id") and v["id"] not in attached]
    if missing:
        write("attach products to entitlement",
              f"/projects/{PID}/entitlements/{ent['id']}/actions/attach_products",
              {"product_ids": missing})
    print("ENTITLEMENT", ent["id"], "attached total",
          len(attached) + len(missing))

# Offerings default + discount, packages with both platform products
offerings = list_all(f"/projects/{PID}/offerings")
def ensure_offering(lookup, packages_map):
    off = next((o for o in list_all(f"/projects/{PID}/offerings") if o.get("lookup_key") == lookup), None)
    if not off:
        off = write(f"create offering {lookup}", f"/projects/{PID}/offerings",
                    {"lookup_key": lookup, "display_name": lookup})
    if not off.get("id"):
        return
    if lookup == "default" and not off.get("is_current"):
        write("set default offering current",
              f"/projects/{PID}/offerings/{off['id']}",
              {"is_current": True})
    pkgs = list_all(f"/projects/{PID}/offerings/{off['id']}/packages")
    for suf, lookup_key in packages_map.items():
        pkg = next((p for p in pkgs if p.get("lookup_key") == lookup_key), None)
        if not pkg:
            pkg = write(f"create package {lookup}/{lookup_key}",
                        f"/projects/{PID}/offerings/{off['id']}/packages",
                        {"lookup_key": lookup_key, "display_name": suf})
        if not pkg.get("id"):
            continue
        attached = {p["id"] for p in list_all(f"/projects/{PID}/packages/{pkg['id']}/products")}
        want = [created[(a["id"], suf)]["id"] for a in (play, ios)
                if a.get("id") and created.get((a["id"], suf), {}).get("id")]
        missing = [w for w in want if w not in attached]
        if missing:
            write(f"attach {suf} to {lookup}/{lookup_key}",
                  f"/projects/{PID}/packages/{pkg['id']}/actions/attach_products",
                  {"products": [{"product_id": m,
                                  "eligibility_criteria": "all"}
                                 for m in missing]})
    print("OFFERING", lookup, off["id"])

ensure_offering("default", DEFAULT_PACKAGES)
ensure_offering("welcome", DISCOUNT_PACKAGES)
ensure_offering("discount", DISCOUNT_PACKAGES)
dump_state("AFTER")
print("FAILURES", FAIL)
sys.exit(1 if FAIL else 0)


