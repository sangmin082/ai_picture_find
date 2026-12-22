#!/usr/bin/env python3
"""Create the Game Center leaderboards and the Remove Ads in-app purchase
through the App Store Connect API. Safe to rerun: existing items are kept.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (PEM text or base64 of it).
"""
import base64
import datetime
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

BUNDLE_ID = "com.aipicturefind.game"
BASE = "https://api.appstoreconnect.apple.com"
IAP_PRODUCT = BUNDLE_ID + ".removeads"
IAP_PRICE_TERRITORY = "KOR"
IAP_PRICE = 2200.0
LEADERBOARDS = [
    {
        "id": BUNDLE_ID + ".highscore",
        "ref": "High Score",
        "names": {"ko": "최고 점수", "en-US": "High Score"},
        "recurring": False,
    },
    {
        "id": BUNDLE_ID + ".daily",
        "ref": "Daily Challenge",
        "names": {"ko": "오늘의 도전", "en-US": "Daily Challenge"},
        "recurring": True,
    },
]
IAP_TEXT = {
    "ko": ("광고 제거", "배너와 전면 광고를 없애고 광고 없이 부활합니다."),
    "en-US": ("Remove Ads", "No banners or interstitials; revive without an ad."),
}


class ApiError(Exception):
    pass


def token():
    key = os.environ["ASC_KEY_P8"]
    if "BEGIN PRIVATE KEY" not in key:
        key = base64.b64decode(key).decode()
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
        key,
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"]},
    )


TOKEN = None


def call(method, path, body=None, params=None):
    global TOKEN
    TOKEN = TOKEN or token()
    url = path if path.startswith("http") else BASE + path
    if params:
        url += "?" + urllib.parse.urlencode(params)
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", "Bearer " + TOKEN)
    req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode(errors="replace")
        try:
            errs = json.loads(text).get("errors", [])
            text = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in errs) or text
        except ValueError:
            pass
        raise ApiError(f"{method} {path} -> {e.code} {text[:6000]}")


def rel(kind, ident):
    return {"data": {"type": kind, "id": ident}}


FAILED = []


def step(label, fn):
    try:
        out = fn()
        print(f"OK   {label}")
        return out
    except ApiError as e:
        print(f"FAIL {label}: {e}")
        FAILED.append(label)
        return None


def game_center(app_id):
    try:
        detail = call("GET", f"/v1/apps/{app_id}/gameCenterDetail")["data"]
    except ApiError:
        detail = None
    if not detail:
        detail = step("enable Game Center", lambda: call("POST", "/v1/gameCenterDetails", {
            "data": {"type": "gameCenterDetails", "relationships": {"app": rel("apps", app_id)}}}))
        if not detail:
            return
        detail = detail["data"]
    else:
        print("OK   Game Center already enabled")
    did = detail["id"]

    def enable_on_version():
        versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions", params={"limit": 10})["data"]
        editable = [v for v in versions if v["attributes"].get("appStoreState") in (
            "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")]
        if not editable:
            raise ApiError("no editable App Store version")
        vid = editable[0]["id"]
        try:
            cur = call("GET", f"/v1/appStoreVersions/{vid}/gameCenterAppVersion")
            if cur.get("data"):
                if not cur["data"]["attributes"].get("enabled"):
                    call("PATCH", f"/v1/gameCenterAppVersions/{cur['data']['id']}", {
                        "data": {"type": "gameCenterAppVersions", "id": cur["data"]["id"],
                                 "attributes": {"enabled": True}}})
                return
        except ApiError:
            pass
        call("POST", "/v1/gameCenterAppVersions", {
            "data": {"type": "gameCenterAppVersions",
                     "relationships": {"appStoreVersion": rel("appStoreVersions", vid)}}})

    step("enable Game Center on the app version", enable_on_version)

    existing = {}
    got = step("list leaderboards", lambda: call(
        "GET", f"/v1/gameCenterDetails/{did}/gameCenterLeaderboards", params={"limit": 200}))
    for item in (got or {}).get("data", []):
        existing[item["attributes"]["vendorIdentifier"]] = item["id"]

    start = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=1)).replace(
        hour=15, minute=0, second=0, microsecond=0)  # 00:00 KST
    for lb in LEADERBOARDS:
        lid = existing.get(lb["id"])
        if lid:
            print(f"OK   leaderboard {lb['id']} already exists")
        else:
            attrs = {
                "defaultFormatter": "INTEGER",
                "referenceName": lb["ref"],
                "vendorIdentifier": lb["id"],
                "submissionType": "BEST_SCORE",
                "scoreSortType": "DESC",
            }
            if lb["recurring"]:
                attrs.update({
                    "recurrenceStartDate": start.strftime("%Y-%m-%dT%H:%M:%SZ"),
                    "recurrenceDuration": "PT24H",
                    "recurrenceRule": "FREQ=DAILY;INTERVAL=1",
                })
            made = step(f"create leaderboard {lb['id']}", lambda: call("POST", "/v1/gameCenterLeaderboards", {
                "data": {"type": "gameCenterLeaderboards", "attributes": attrs,
                         "relationships": {"gameCenterDetail": rel("gameCenterDetails", did)}}}))
            if not made:
                continue
            lid = made["data"]["id"]

        locs = step(f"list localizations {lb['id']}", lambda: call(
            "GET", f"/v1/gameCenterLeaderboards/{lid}/localizations", params={"limit": 50}))
        have = {x["attributes"]["locale"] for x in (locs or {}).get("data", [])}
        for locale, name in lb["names"].items():
            if locale in have:
                continue
            step(f"localize {lb['id']} {locale}", lambda: call("POST", "/v1/gameCenterLeaderboardLocalizations", {
                "data": {"type": "gameCenterLeaderboardLocalizations",
                         "attributes": {"locale": locale, "name": name},
                         "relationships": {"gameCenterLeaderboard": rel("gameCenterLeaderboards", lid)}}}))

        rels = step(f"list releases {lb['id']}", lambda: call(
            "GET", f"/v1/gameCenterLeaderboards/{lid}/releases", params={"limit": 10}))
        if rels and rels.get("data"):
            continue
        step(f"add {lb['id']} to release", lambda: call("POST", "/v1/gameCenterLeaderboardReleases", {
            "data": {"type": "gameCenterLeaderboardReleases", "relationships": {
                "gameCenterDetail": rel("gameCenterDetails", did),
                "gameCenterLeaderboard": rel("gameCenterLeaderboards", lid)}}}))


def in_app_purchase(app_id):
    got = step("find in-app purchase", lambda: call(
        "GET", f"/v1/apps/{app_id}/inAppPurchasesV2", params={"filter[productId]": IAP_PRODUCT}))
    if got is None:
        return
    if got["data"]:
        iap = got["data"][0]
        print(f"OK   in-app purchase already exists (state {iap['attributes'].get('state')})")
    else:
        made = step("create in-app purchase", lambda: call("POST", "/v2/inAppPurchases", {
            "data": {"type": "inAppPurchases",
                     "attributes": {"name": "Remove Ads", "productId": IAP_PRODUCT,
                                    "inAppPurchaseType": "NON_CONSUMABLE",
                                    "reviewNote": "Removes interstitial ads. Buy it from Settings > Remove Ads."},
                     "relationships": {"app": rel("apps", app_id)}}}))
        if not made:
            return
        iap = made["data"]
    iid = iap["id"]

    locs = step("list IAP localizations", lambda: call(
        "GET", f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations", params={"limit": 50}))
    have = {x["attributes"]["locale"] for x in (locs or {}).get("data", [])}
    for locale, (name, desc) in IAP_TEXT.items():
        if locale in have:
            continue
        step(f"localize IAP {locale}", lambda: call("POST", "/v1/inAppPurchaseLocalizations", {
            "data": {"type": "inAppPurchaseLocalizations",
                     "attributes": {"locale": locale, "name": name, "description": desc},
                     "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid)}}}))

    def set_price():
        try:
            cur = call("GET", f"/v1/inAppPurchasePriceSchedules/{iid}/manualPrices", params={"limit": 1})
            if cur.get("data"):
                print("     price already set, left as is")
                return
        except ApiError as e:
            print(f"     could not read current price ({e})")
        points = call("GET", f"/v2/inAppPurchases/{iid}/pricePoints",
                      params={"filter[territory]": IAP_PRICE_TERRITORY, "limit": 8000})["data"]
        best = min(points, key=lambda p: abs(float(p["attributes"]["customerPrice"]) - IAP_PRICE))
        print(f"     price point {IAP_PRICE_TERRITORY} {best['attributes']['customerPrice']}")
        call("POST", "/v1/inAppPurchasePriceSchedules", {
            "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
                "inAppPurchase": rel("inAppPurchases", iid),
                "baseTerritory": rel("territories", IAP_PRICE_TERRITORY),
                "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p0}"}]}}},
            "included": [{"type": "inAppPurchasePrices", "id": "${p0}",
                          "attributes": {"startDate": None},
                          "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid),
                                            "inAppPurchasePricePoint": rel("inAppPurchasePricePoints", best["id"])}}]})

    step("set IAP price", set_price)

    def set_availability():
        terr = call("GET", "/v1/territories", params={"limit": 200})["data"]
        call("POST", "/v1/inAppPurchaseAvailabilities", {
            "data": {"type": "inAppPurchaseAvailabilities",
                     "attributes": {"availableInNewTerritories": True},
                     "relationships": {"inAppPurchase": rel("inAppPurchases", iid),
                                       "availableTerritories": {"data": [
                                           {"type": "territories", "id": t["id"]} for t in terr]}}}})

    step("set IAP availability", set_availability)
    def upload_screenshot():
        cur = call("GET", f"/v2/inAppPurchases/{iid}/appStoreReviewScreenshot")
        if cur.get("data"):
            print("     review screenshot already uploaded")
            return
        path = os.path.join(os.path.dirname(__file__), "..", "fastlane", "review", "iap-remove-ads.png")
        blob = open(path, "rb").read()
        made = call("POST", "/v1/inAppPurchaseAppStoreReviewScreenshots", {
            "data": {"type": "inAppPurchaseAppStoreReviewScreenshots",
                     "attributes": {"fileName": "iap-remove-ads.png", "fileSize": len(blob)},
                     "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid)}}})["data"]
        for op in made["attributes"]["uploadOperations"]:
            req = urllib.request.Request(op["url"], method=op["method"],
                                         data=blob[op["offset"]:op["offset"] + op["length"]])
            for h in op.get("requestHeaders", []):
                req.add_header(h["name"], h["value"])
            urllib.request.urlopen(req, timeout=120).read()
        call("PATCH", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{made['id']}", {
            "data": {"type": "inAppPurchaseAppStoreReviewScreenshots", "id": made["id"],
                     "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(blob).hexdigest()}}})

    step("upload IAP review screenshot", upload_screenshot)
    time.sleep(20)
    final = step("read IAP state", lambda: call("GET", f"/v2/inAppPurchases/{iid}"))
    if final:
        print(f"     IAP state: {final['data']['attributes'].get('state')}")


def main():
    apps = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE_ID})["data"]
    apps = [a for a in apps if a["attributes"]["bundleId"] == BUNDLE_ID]
    if not apps:
        sys.exit(f"No app record for {BUNDLE_ID}")
    app_id = apps[0]["id"]
    print(f"App {app_id}")
    game_center(app_id)
    in_app_purchase(app_id)
    if FAILED:
        sys.exit("Failed steps: " + ", ".join(FAILED))


if __name__ == "__main__":
    main()
