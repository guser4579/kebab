#!/usr/bin/env python3
"""Run existing XCTest native scenarios and index their evidence."""

import argparse
import json
from pathlib import Path
import plistlib
import re
import signal
import subprocess
import sys


SCREENSHOT_NAME = re.compile(r"([a-zA-Z0-9_-]+)_\d+_[0-9a-fA-F-]{36}\.png")
TEST_CLASS = "KebabNativeUITests/NativeProbeTests"


def output(*command):
    return subprocess.check_output(command, text=True)


def test_cases(nodes):
    for node in nodes:
        if node["nodeType"] == "Test Case":
            method = node["name"].removesuffix("()")
            yield method, node["result"]
        yield from test_cases(node.get("children", []))


def screenshot_index(directory, simulator):
    manifest = json.loads((directory / "manifest.json").read_text())
    screenshots = {}
    for test in manifest:
        for attachment in test["attachments"]:
            if attachment["deviceId"] != simulator or attachment["isAssociatedWithFailure"]:
                continue
            match = SCREENSHOT_NAME.fullmatch(attachment["suggestedHumanReadableName"])
            if not match:
                continue
            path = directory / Path(attachment["exportedFileName"]).name
            with path.open("rb") as image:
                if image.read(8) != b"\x89PNG\r\n\x1a\n":
                    continue
            screenshots.setdefault(match[1], []).append(str(path.relative_to(directory.parent)))
    return screenshots


def evidence_errors(results, selected, screenshots, required):
    errors = []
    for method in selected:
        if results.get(method) != ["Passed"]:
            errors.append(f"{method}: expected one passed test, found {results.get(method, [])}")
    for name in required:
        matches = screenshots.get(name, [])
        if len(matches) != 1:
            errors.append(f"{name}: expected one rendered screenshot, found {len(matches)}")
    return errors


def run(args):
    source = output("git", "rev-parse", "--verify", args.app_source + "^{commit}").strip()
    harness = output("git", "rev-parse", "HEAD").strip()
    harness_dirty = bool(output("git", "status", "--porcelain"))
    with (args.app / "Info.plist").open("rb") as file:
        app_info = plistlib.load(file)
    args.out.mkdir(exist_ok=False, parents=True)
    result_bundle = args.out / "Tests.xcresult"
    movie = args.out / "Interaction.mp4"
    subprocess.run(["xcrun", "simctl", "install", args.simulator, str(args.app)], check=True)
    command = [
        "xcodebuild", "test-without-building", "-xctestrun", str(args.xctestrun),
        "-destination", f"platform=iOS Simulator,id={args.simulator}",
        "-parallel-testing-enabled", "NO", "-resultBundlePath", str(result_bundle),
        *(f"-only-testing:{TEST_CLASS}/{method}" for method in args.test),
    ]
    with (args.out / "video.log").open("w") as video_log, (args.out / "tests.log").open("w") as tests_log:
        recorder = subprocess.Popen(
            ["xcrun", "simctl", "io", args.simulator, "recordVideo", "--codec=h264", str(movie)],
            stdout=video_log, stderr=subprocess.STDOUT,
        )
        try:
            test_exit = subprocess.run(command, stdout=tests_log, stderr=subprocess.STDOUT).returncode
        finally:
            if recorder.poll() is None:
                recorder.send_signal(signal.SIGINT)
                try:
                    recorder.wait(timeout=15)
                except subprocess.TimeoutExpired:
                    recorder.kill()
                    recorder.wait()

    errors = []
    results = {}
    screenshots = {}
    devices = []
    if test_exit:
        errors.append(f"xcodebuild exited with status {test_exit}. See tests.log.")
    try:
        cases = json.loads(output("xcrun", "xcresulttool", "get", "test-results", "tests", "--path", str(result_bundle)))
        devices = cases["devices"]
        for method, result in test_cases(cases["testNodes"]):
            results.setdefault(method, []).append(result)
        attachments = args.out / "attachments"
        subprocess.run(
            ["xcrun", "xcresulttool", "export", "attachments", "--path", str(result_bundle),
             "--output-path", str(attachments)], stdout=subprocess.DEVNULL, check=True,
        )
        screenshots = screenshot_index(attachments, args.simulator)
    except (OSError, KeyError, ValueError, subprocess.CalledProcessError) as error:
        errors.append(f"Could not read XCTest evidence: {error}")

    if {device["deviceId"] for device in devices} != {args.simulator}:
        errors.append("XCTest devices do not match the requested simulator.")
    if not movie.is_file() or movie.stat().st_size == 0:
        errors.append("Simulator recording is missing or empty. See video.log.")
    errors.extend(evidence_errors(results, args.test, screenshots, args.expect_screenshot))
    report = {
        "schema": 1,
        "harnessCommit": harness,
        "harnessWorktreeDirty": harness_dirty,
        "declaredAppSourceCommit": source,
        "appBundleID": app_info["CFBundleIdentifier"],
        "appVersion": app_info["CFBundleShortVersionString"],
        "appBuild": app_info["CFBundleVersion"],
        "devices": devices,
        "selectedTests": args.test,
        "results": results,
        "requiredScreenshots": args.expect_screenshot,
        "screenshots": screenshots,
        "recording": movie.name if movie.is_file() else None,
        "errors": errors,
    }
    report_file = args.out / "evidence.json"
    report_file.write_text(json.dumps(report, indent=2) + "\n")
    print(report_file)
    for error in errors:
        print(error, file=sys.stderr)
    return int(bool(errors))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--simulator", required=True, help="Booted simulator UDID")
    parser.add_argument("--app", type=Path, required=True, help="Debug simulator app to install")
    parser.add_argument("--app-source", required=True, help="Commit recorded when the app was built")
    parser.add_argument("--xctestrun", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True, help="New directory for logs and artifacts")
    parser.add_argument("--test", action="append", required=True, help="NativeProbeTests method, repeatable")
    parser.add_argument("--expect-screenshot", action="append", default=[], help="XCTest attachment name")
    args = parser.parse_args()
    try:
        return run(args)
    except (OSError, KeyError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Native evidence run failed: {error}\n")


if __name__ == "__main__":
    sys.exit(main())
