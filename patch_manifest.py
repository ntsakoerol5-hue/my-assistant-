"""Adds the permissions and queries My Assistant needs to AndroidManifest.xml."""
import re

PATH = "android/app/src/main/AndroidManifest.xml"

PERMISSIONS = """    <uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.READ_CONTACTS"/>
    <uses-permission android:name="com.android.alarm.permission.SET_ALARM"/>
"""

QUERIES = """        <intent><action android:name="android.speech.RecognitionService"/></intent>
        <intent><action android:name="android.intent.action.TTS_SERVICE"/></intent>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="tel"/></intent>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="sms"/></intent>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="geo"/></intent>
"""

with open(PATH, encoding="utf-8") as f:
    xml = f.read()

# 1) Permissions go just before <application
xml = xml.replace("<application", PERMISSIONS + "    <application", 1)

# 2) Queries: add to the existing block, or create one
if "</queries>" in xml:
    xml = xml.replace("</queries>", QUERIES + "    </queries>", 1)
else:
    xml = xml.replace("</manifest>", "    <queries>\n" + QUERIES + "    </queries>\n</manifest>", 1)

with open(PATH, "w", encoding="utf-8") as f:
    f.write(xml)

print("Manifest patched.")
