#!/usr/bin/env python3
"""Fill in the App Store listing for version 1.0 through the App Store Connect API:
names and descriptions, screenshots, category, age rating, price, territories,
copyright, review notes and the build. It does NOT submit the app for review.
Safe to rerun: existing values are overwritten with the files in this repository.

Still done by hand in App Store Connect (the API has no endpoint, or it is personal):
  - App Privacy answers
  - review contact name, phone and e-mail
  - adding the in-app purchase to the version, and "Add for Review"

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (PEM text or base64 of it).
     REVIEW_PHONE (optional, "+82 10 ..."): sets the review contact; REVIEW_EMAIL (optional)
     overrides the account holder's address.
"""
import hashlib
import os
import re
import sys
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import asc_setup  # noqa: E402
from asc_setup import ApiError, BUNDLE_ID, call, rel, step  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
METADATA = ROOT / "fastlane" / "metadata"
SCREENSHOTS = ROOT / "fastlane" / "screenshots"
LOCALES = ["ko", "en-US"]
SCREENSHOT_TYPE = "APP_IPHONE_67"      # 6.9" (1320x2868); smaller iPhones scale it down
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED",
            "INVALID_BINARY", "WAITING_FOR_REVIEW"}

# The game shows no consent form for personalised ads yet, which Google requires in the
# EEA, the UK and Switzerland. Version 1.0 is not sold there until that is added.
NO_CONSENT_FORM = {"AUT", "BEL", "BGR", "HRV", "CYP", "CZE", "DNK", "EST", "FIN", "FRA", "DEU", "GRC", "HUN",
                   "IRL", "ITA", "LVA", "LTU", "LUX", "MLT", "NLD", "POL", "PRT", "ROU", "SVK", "SVN", "ESP",
                   "SWE", "ISL", "LIE", "NOR", "GBR", "CHE"}

# Old-master paintings: some unclothed infants and putti, saints fighting devils. Ads are shown.
AGE_RATING = {
    "sexualContentOrNudity": "INFREQUENT_OR_MILD",
    "violenceCartoonOrFantasy": "INFREQUENT_OR_MILD",
    "advertising": True,
}
AGE_RATING_SKIP = {"kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride",
                   "developerAgeRatingInfoUrl", "seventeenPlus", "gracRatingClassificationNumber"}
AGE_RATING_YES_NO = {"advertising", "gambling", "lootBox", "parentalControls", "ageAssurance",
                     "healthOrWellnessTopics", "messagingAndChat", "unrestrictedWebAccess", "userGeneratedContent",
                     "sharedLocation", "socialMedia", "socialMediaAgeRestricted", "datingAndRelationships"}

COPYRIGHT = "2026 Lipsy Studio"
REVIEW_CONTACT = ("Lipsy", "Studio")      # first and last name shown to App Review

REVIEW_NOTES = """No account or login is needed.

How to play: tap "스테이지" / "Stage" or "무한 모드" / "Endless" on the home screen. Four paintings are shown; \
tap the one made by AI. Human paintings are public-domain works from The Metropolitan Museum of Art Open Access \
collection (CC0). AI images are from the DiffusionDB dataset (CC0). Credits are under Settings.

1-on-1 match ("1:1 대전") uses Game Center real-time matchmaking: one player creates a 5-digit room code and the \
other enters it. It needs two devices signed in to Game Center; nothing else in the app depends on it.

In-app purchase: "Remove Ads" (non-consumable) removes interstitial ads, revives without an ad and lifts the \
heart limit. "Restore purchases" is in Settings.

Ads: Google AdMob (rewarded ad to revive or refill hearts, interstitial between games). The tracking permission \
prompt appears on first launch; the game plays the same if it is declined."""


def text(locale, name):
    path = METADATA / locale / f"{name}.txt"
    return path.read_text().strip() if path.exists() else None


def by_locale(items):
    return {x["attributes"]["locale"]: x for x in items}


def app_info(app_id):
    infos = call("GET", f"/v1/apps/{app_id}/appInfos")["data"]
    info = next((i for i in infos if (i["attributes"].get("state") or i["attributes"].get("appStoreState"))
                 not in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE")), infos[0])
    info_id = info["id"]

    def categories():
        call("PATCH", f"/v1/appInfos/{info_id}", {"data": {
            "type": "appInfos", "id": info_id,
            "relationships": {
                "primaryCategory": rel("appCategories", "GAMES"),
                "primarySubcategoryOne": rel("appCategories", "GAMES_TRIVIA"),
                "primarySubcategoryTwo": rel("appCategories", "GAMES_PUZZLE"),
            }}})
    step("category: Games (Trivia, Puzzle)", categories)

    existing = by_locale(call("GET", f"/v1/appInfos/{info_id}/appInfoLocalizations")["data"])
    for locale in LOCALES:
        attrs = {"name": text(locale, "name"), "subtitle": text(locale, "subtitle"),
                 "privacyPolicyUrl": text(locale, "privacy_url")}

        def save(locale=locale, attrs=attrs):
            if locale in existing:
                call("PATCH", f"/v1/appInfoLocalizations/{existing[locale]['id']}", {"data": {
                    "type": "appInfoLocalizations", "id": existing[locale]["id"], "attributes": attrs}})
            else:
                call("POST", "/v1/appInfoLocalizations", {"data": {
                    "type": "appInfoLocalizations", "attributes": dict(attrs, locale=locale),
                    "relationships": {"appInfo": rel("appInfos", info_id)}}})
        step(f"name, subtitle, privacy URL ({locale})", save)

    def age_rating():
        decl = call("GET", f"/v1/appInfos/{info_id}/ageRatingDeclaration")["data"]
        # Every question has to be answered in one request. Each is either a frequency
        # ("NONE") or yes/no (false); the API does not say which, so start from a guess
        # and switch the ones it rejects.
        answers = {k: (False if k in AGE_RATING_YES_NO else "NONE")
                   for k in decl["attributes"] if k not in AGE_RATING_SKIP}
        answers.update({k: v for k, v in AGE_RATING.items() if k in answers})
        for _ in range(8):
            try:
                call("PATCH", f"/v1/ageRatingDeclarations/{decl['id']}", {"data": {
                    "type": "ageRatingDeclarations", "id": decl["id"], "attributes": answers}})
                break
            except ApiError as e:
                wrong = re.findall(r"not a valid value for the attribute '(\w+)'\.?( Expected one of)?", str(e))
                fixable = [(k, enum) for k, enum in wrong if k in answers and k not in AGE_RATING]
                if not fixable:
                    raise ApiError(str(e)[:900])
                for key, enum in fixable:
                    answers[key] = "NONE" if enum else False
        else:
            raise ApiError("could not find accepted answers")
        after = call("GET", f"/v1/appInfos/{info_id}/ageRatingDeclaration")["data"]["attributes"]
        print("     " + ", ".join(f"{k}={v}" for k, v in sorted(after.items()) if v not in (None, "NONE", False)))
        unanswered = [k for k, v in after.items() if v is None and k not in AGE_RATING_SKIP]
        if unanswered:
            raise ApiError("unanswered: " + ", ".join(unanswered))
    step("age rating questionnaire", age_rating)


def editable_version(app_id):
    versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions", params={"filter[platform]": "IOS"})["data"]
    for v in versions:
        state = v["attributes"].get("appVersionState") or v["attributes"].get("appStoreState")
        if state in EDITABLE:
            return v
    raise ApiError("no editable App Store version (create version 1.0 in App Store Connect)")


def upload(kind, set_rel, path):
    blob = path.read_bytes()
    made = call("POST", f"/v1/{kind}", {"data": {
        "type": kind, "attributes": {"fileName": path.name, "fileSize": len(blob)},
        "relationships": set_rel}})["data"]
    for op in made["attributes"]["uploadOperations"]:
        req = urllib.request.Request(op["url"], data=blob[op["offset"]:op["offset"] + op["length"]],
                                     method=op["method"])
        for h in op.get("requestHeaders", []):
            req.add_header(h["name"], h["value"])
        urllib.request.urlopen(req, timeout=120).read()
    call("PATCH", f"/v1/{kind}/{made['id']}", {"data": {
        "type": kind, "id": made["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(blob).hexdigest()}}})


def version(app_id):
    ver = step("find the editable version", lambda: editable_version(app_id))
    if ver is None:
        return
    ver_id = ver["id"]
    print(f"     version {ver['attributes']['versionString']}")

    def copyright_line():
        call("PATCH", f"/v1/appStoreVersions/{ver_id}", {"data": {
            "type": "appStoreVersions", "id": ver_id, "attributes": {"copyright": COPYRIGHT}}})
    step(f"copyright: {COPYRIGHT}", copyright_line)

    existing = by_locale(call("GET", f"/v1/appStoreVersions/{ver_id}/appStoreVersionLocalizations")["data"])
    for locale in LOCALES:
        attrs = {"description": text(locale, "description"), "keywords": text(locale, "keywords"),
                 "promotionalText": text(locale, "promotional_text"), "supportUrl": text(locale, "support_url")}

        def save(locale=locale, attrs=attrs):
            if locale in existing:
                call("PATCH", f"/v1/appStoreVersionLocalizations/{existing[locale]['id']}", {"data": {
                    "type": "appStoreVersionLocalizations", "id": existing[locale]["id"], "attributes": attrs}})
                return existing[locale]["id"]
            return call("POST", "/v1/appStoreVersionLocalizations", {"data": {
                "type": "appStoreVersionLocalizations", "attributes": dict(attrs, locale=locale),
                "relationships": {"appStoreVersion": rel("appStoreVersions", ver_id)}}})["data"]["id"]
        loc_id = step(f"description, keywords, support URL ({locale})", save)
        if loc_id is None:
            continue

        def shots(locale=locale, loc_id=loc_id):
            files = sorted((SCREENSHOTS / locale).glob("*.jpg"))
            if not files:
                raise ApiError(f"no screenshots in {SCREENSHOTS / locale}")
            sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets")["data"]
            found = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == SCREENSHOT_TYPE), None)
            if found is None:
                found = call("POST", "/v1/appScreenshotSets", {"data": {
                    "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": SCREENSHOT_TYPE},
                    "relationships": {"appStoreVersionLocalization":
                                      rel("appStoreVersionLocalizations", loc_id)}}})["data"]
            for old in call("GET", f"/v1/appScreenshotSets/{found['id']}/appScreenshots")["data"]:
                call("DELETE", f"/v1/appScreenshots/{old['id']}")
            for f in files:
                upload("appScreenshots", {"appScreenshotSet": rel("appScreenshotSets", found["id"])}, f)
            print(f"     {len(files)} screenshots")
        step(f"screenshots ({locale})", shots)

    def build():
        builds = call("GET", "/v1/builds", params={
            "filter[app]": app_id, "filter[processingState]": "VALID", "filter[expired]": "false",
            "sort": "-uploadedDate", "limit": 1})["data"]
        if not builds:
            raise ApiError("no processed build yet")
        call("PATCH", f"/v1/appStoreVersions/{ver_id}/relationships/build", rel("builds", builds[0]["id"]))
        print(f"     build {builds[0]['attributes']['version']}")
    step("attach the newest build", build)

    def review_detail():
        try:
            detail = call("GET", f"/v1/appStoreVersions/{ver_id}/appStoreReviewDetail").get("data")
        except ApiError:
            detail = None
        attrs = {"notes": REVIEW_NOTES, "demoAccountRequired": False}
        phone = os.environ.get("REVIEW_PHONE", "").strip()
        borrowed = None if phone else contact_from_another_app(app_id)
        if borrowed:
            attrs.update(borrowed)
            phone = borrowed["contactPhone"]
        elif phone:
            # The phone number comes from a repository secret: this repository is public.
            email = os.environ.get("REVIEW_EMAIL", "").strip()
            if not email:
                owners = call("GET", "/v1/users", params={"filter[roles]": "ACCOUNT_HOLDER"})["data"]
                if not owners:
                    raise ApiError("no account holder found for the contact e-mail")
                email = owners[0]["attributes"]["username"]
            attrs.update(contactFirstName=REVIEW_CONTACT[0], contactLastName=REVIEW_CONTACT[1],
                         contactEmail=email, contactPhone=phone)
        elif detail and not detail["attributes"].get("contactEmail"):
            if detail["attributes"].get("notes") == REVIEW_NOTES:
                print("     notes already saved; contact not set (no REVIEW_PHONE secret)")
                return
            raise ApiError("the review contact must be set before the notes can change (REVIEW_PHONE secret)")
        if detail:
            call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}", {"data": {
                "type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}})
        else:
            call("POST", "/v1/appStoreReviewDetails", {"data": {
                "type": "appStoreReviewDetails", "attributes": attrs,
                "relationships": {"appStoreVersion": rel("appStoreVersions", ver_id)}}})
        print("     contact " + ("copied from another app of this account" if borrowed
                             else "saved" if phone else "not set"))
    step("review notes and contact", review_detail)


def contact_from_another_app(app_id):
    """The review contact already entered for another app of this account. Never printed."""
    keys = ("contactFirstName", "contactLastName", "contactEmail", "contactPhone")
    for app in call("GET", "/v1/apps", params={"limit": 200})["data"]:
        if app["id"] == app_id:
            continue
        try:
            versions = call("GET", f"/v1/apps/{app['id']}/appStoreVersions", params={"limit": 3})["data"]
            for v in versions:
                detail = call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
                a = (detail or {}).get("attributes") or {}
                if all(a.get(k) for k in keys):
                    return {k: a[k] for k in keys}
        except ApiError:
            continue
    return None


def pricing(app_id):
    def content_rights():
        call("PATCH", f"/v1/apps/{app_id}", {"data": {
            "type": "apps", "id": app_id,
            "attributes": {"contentRightsDeclaration": "USES_THIRD_PARTY_CONTENT"}}})
    step("content rights: third-party content, with the rights to use it", content_rights)

    def free():
        try:
            if call("GET", f"/v1/apps/{app_id}/appPriceSchedule/manualPrices").get("data"):
                print("     price already set")
                return
        except ApiError:
            pass
        points = call("GET", f"/v1/apps/{app_id}/appPricePoints",
                      params={"filter[territory]": "USA", "limit": 200})["data"]
        point = next(p for p in points if float(p["attributes"]["customerPrice"]) == 0)
        call("POST", "/v1/appPriceSchedules", {
            "data": {"type": "appPriceSchedules", "relationships": {
                "app": rel("apps", app_id),
                "baseTerritory": rel("territories", "USA"),
                "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]}}},
            "included": [{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None},
                          "relationships": {"appPricePoint": rel("appPricePoints", point["id"])}}]})
    step("price: free", free)

    def territories():
        try:
            if call("GET", f"/v1/apps/{app_id}/appAvailabilityV2").get("data"):
                print("     availability already set; left as it is")
                return
        except ApiError:
            pass
        ids = [t["id"] for t in call("GET", "/v1/territories", params={"limit": 200})["data"]]
        call("POST", "/v2/appAvailabilities", {
            "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
                     "relationships": {
                         "app": rel("apps", app_id),
                         "territoryAvailabilities": {"data": [
                             {"type": "territoryAvailabilities", "id": "${" + t + "}"} for t in ids]}}},
            "included": [{"type": "territoryAvailabilities", "id": "${" + t + "}",
                          "attributes": {"available": t not in NO_CONSENT_FORM},
                          "relationships": {"territory": rel("territories", t)}} for t in ids]})
        print(f"     {len([t for t in ids if t not in NO_CONSENT_FORM])} of {len(ids)} territories "
              "(EEA, UK and Switzerland left out)")
    step("availability", territories)


def main():
    apps = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE_ID})["data"]
    if not apps:
        print(f"No app with bundle ID {BUNDLE_ID}")
        return 1
    app_id = apps[0]["id"]
    app_info(app_id)
    version(app_id)
    pricing(app_id)
    if asc_setup.FAILED:
        print("\nFailed steps: " + ", ".join(asc_setup.FAILED))
        return 1
    print("\nListing filled in. Nothing was submitted for review.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
