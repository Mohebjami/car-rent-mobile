"""Link this app's Firebase client configuration after the owner supplies the plist."""
from pathlib import Path
import plistlib
import re

ios = Path(__file__).resolve().parents[1] / "ios"
runner = ios / "Runner"
project = ios / "Runner.xcodeproj/project.pbxproj"
client = runner / "GoogleService-Info.plist"
if not client.is_file():
    raise SystemExit(f"Place the Firebase iOS client file at {client}")
firebase = plistlib.loads(client.read_bytes())
contents = project.read_text()
bundle = firebase["BUNDLE_ID"]
if f'PRODUCT_BUNDLE_IDENTIFIER = {bundle};' not in contents:
    raise SystemExit("Firebase bundle identifier must match the Runner target.")
if not firebase.get("REVERSED_CLIENT_ID"):
    raise SystemExit("Enable Google authentication and download a new Firebase client plist.")
schemes = [firebase["REVERSED_CLIENT_ID"], "app-" + firebase["GOOGLE_APP_ID"].replace(":", "-")]
if not all(re.fullmatch("[a-zA-Z0-9.-]+", s) for s in schemes):
    raise SystemExit("Invalid Firebase URL scheme.")
info = runner / "Info.plist"
plist = plistlib.loads(info.read_bytes())
urls = [item for item in plist.get("CFBundleURLTypes", []) if item.get("CFBundleURLName") != "NojoomRentAuth"]
urls.append({"CFBundleURLName": "NojoomRentAuth", "CFBundleURLSchemes": schemes})
plist["CFBundleURLTypes"] = urls
if "GoogleService-Info.plist in Resources" not in contents:
    def insert(marker, line):
        global contents
        if marker not in contents:
            raise SystemExit("Runner project changed. Link the Firebase plist in Xcode.")
        contents = contents.replace(marker, marker + "\n" + line, 1)
    insert("/* Begin PBXBuildFile section */", "\t\tFD130BBB0C620F531C2A7001 /* GoogleService-Info.plist in Resources */ = {isa = PBXBuildFile; fileRef = FD130BBB0C620F531C2A7002; };")
    insert("/* Begin PBXFileReference section */", '\t\tFD130BBB0C620F531C2A7002 /* GoogleService-Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "GoogleService-Info.plist"; sourceTree = "<group>"; };')
    insert("97C147021CF9000F007C117D /* Info.plist */,", "\t\t\t\tFD130BBB0C620F531C2A7002 /* GoogleService-Info.plist */,")
    insert("97C147011CF9000F007C117D /* LaunchScreen.storyboard in Resources */,", "\t\t\t\tFD130BBB0C620F531C2A7001 /* GoogleService-Info.plist in Resources */,")
if "CODE_SIGN_ENTITLEMENTS" not in contents:
    contents = contents.replace("INFOPLIST_FILE = Runner/Info.plist;", "INFOPLIST_FILE = Runner/Info.plist;\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;")
entitlements = runner / "Runner.entitlements"
capabilities = plistlib.loads(entitlements.read_bytes()) if entitlements.exists() else {}
capabilities.update({"aps-environment": "development", "com.apple.developer.applesignin": ["Default"]})
entitlements.write_bytes(plistlib.dumps(capabilities, sort_keys=False))
info.write_bytes(plistlib.dumps(plist, sort_keys=False))
project.write_text(contents)
print("Linked Firebase, Apple Sign In and push capabilities. Verify the team and provisioning profile in Xcode.")
