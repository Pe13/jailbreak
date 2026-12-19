#!/usr/bin/env python3
"""Write Xios.app/Metadata.appintents for the actions in DesktopIntents.swift.

Shortcuts reads this, not the code, to list an app's actions. Xcode extracts it while
building; there is no such tool on Linux. The format is the one iOS 16's own apps use
(schema version 2). Titles, parameters and types must match the Swift file.

usage: make-intents-metadata.py <Xios.app> <symbols of the Xios binary, from nm>
Fails when the binary lacks a type listed here.
"""
import json
import pathlib
import sys

STRING, URL = 0, 11  # LNPrimitiveValueType


def prim(kind):
    return {"primitive": {"wrapper": {"typeIdentifier": kind}}}


def entity(name):
    return {"entity": {"wrapper": {"typeName": name}}}


def param(name, title, kind, optional=False):
    is_entity = "entity" in kind
    return {
        "name": name, "title": {"key": title}, "valueType": kind, "isOptional": optional,
        "isInput": False, "typeSpecificMetadata": [], "dynamicOptionsSupport": 2 if is_entity else 0,
        "resolvableInputTypes": [] if is_entity else [
            {"kindValue": 0, "valueType": kind}, {"kindValue": 0, "valueType": prim(STRING)}],
    }


ACTIONS = [
    # type, title, description, opens the app, summary, parameters, result
    ("OpenDesktopIntent", "Open Desktop",
     "Shows a desktop and starts it if it isn't running. Without a choice, shows the desktop used last.",
     True, "Open ${desktop}", [param("desktop", "Desktop", entity("DesktopEntity"), optional=True)], None),
    ("OpenDesktopAppIntent", "Open App on Desktop", "Opens an app in the desktop used last.",
     True, "Open ${app} on the desktop", [param("app", "App", entity("DesktopAppEntity"))], None),
    ("OpenDesktopLinkIntent", "Open Link on Desktop",
     "Opens a web or mail link with the default app of the desktop used last.",
     True, "Open ${link} on the desktop", [param("link", "Link", prim(URL))], None),
    ("DesktopStatusIntent", "Desktop Status", "Returns the desktops and their state as text, one per line.",
     False, None, [], prim(STRING)),
]
ENTITIES = [("DesktopEntity", "Desktop", "DesktopQuery"),
            ("DesktopAppEntity", "Desktop App", "DesktopAppQuery")]


def main():
    app, symbols = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]).read_text()

    def mangled(name):
        text = f"4Xios{len(name)}{name}V"
        if f"$s{text}Mn" not in symbols:
            sys.exit(f"make-intents-metadata: the app has no struct {name} ($s{text}Mn)")
        return text

    common = {"effectiveBundleIdentifiers": [], "mangledTypeNameByBundleIdentifier": {},
              "availabilityAnnotations": {"LNPlatformNameWildcard": {"introducedVersion": "*"}}}
    actions = {}
    for name, title, text, opens, summary, params, result in ACTIONS:
        a = {**common, "identifier": name, "mangledTypeName": mangled(name), "title": {"key": title},
             "descriptionMetadata": {"descriptionText": {"key": text}, "searchKeywords": []},
             "parameters": params, "openAppWhenRun": opens, "authenticationPolicy": 0,
             "presentationStyle": 0, "outputFlags": 0, "systemProtocols": [], "typeSpecificMetadata": []}
        if summary:
            a["actionConfiguration"] = {"actionSummary": {"wrapper": {
                "otherParameterIdentifiers": [],
                "summaryString": {"formatString": summary, "parameterIdentifiers": [p["name"] for p in params]}}}}
        if result:
            a["outputType"] = result
        actions[name] = a
    data = {
        "version": 1, "generator": {"name": "xcode-tools", "version": "14.0"}, "shortcutTileColor": 14,
        "autoShortcuts": [], "autoShortcutProviderMangledName": "", "enums": [], "actions": actions,
        "entities": {n: {**common, "typeName": n, "mangledTypeName": mangled(n), "displayTypeName": {"key": t},
                         "properties": [], "transient": False} for n, t, _ in ENTITIES},
        "queries": {q: {**common, "identifier": q, "queryType": q, "entityType": n, "mangledTypeName": mangled(q),
                        "parameters": [], "sortingOptions": []} for n, _, q in ENTITIES},
    }
    out = app / "Metadata.appintents"
    out.mkdir(exist_ok=True)
    (out / "extract.actionsdata").write_text(json.dumps(data, sort_keys=True))
    (out / "version.json").write_text('{"schemaVersion":2}')


main()
