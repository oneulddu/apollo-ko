import re
from collections import Counter
from pathlib import Path

import yaml


def check_action(step, pins, context, publish):
    action = step["uses"]
    assert re.fullmatch(r"[^@\s]+@[0-9a-fA-F]{40}", action), f"{context}: unpinned {action}"
    # YAML parsing discards the required version comment.
    assert pins[action] > 0, f"{context}: missing version for {action}"
    pins[action] -= 1
    if action.startswith("actions/checkout@"):
        if publish:
            assert step["with"]["ref"] == "main", context
        else:
            assert step["with"]["persist-credentials"] == "false", context


writes = {
    ("build-ipa.yml", "runner-watchdog"): {"actions": "write"},
    ("build-ipa.yml", "publish-release"): {"contents": "write"},
    ("watch-upstream.yml", "watch-upstream"): {"contents": "read", "actions": "write"},
}
seen = set()
for path in Path(".github/workflows").glob("*.y*ml"):
    source = path.read_text()
    pins = Counter(re.findall(r"^[ \t]*(?:- )?uses:[ \t]+(\S+)[ \t]+# v\d+[ \t]*$", source, re.M))
    workflow = yaml.load(source, Loader=yaml.BaseLoader)
    assert "pull_request_target" not in workflow["on"], path
    assert workflow["permissions"] == {"contents": "read"}, path
    for name, job in workflow["jobs"].items():
        context = f"{path}:{name}"
        key = path.name, name
        seen.add(key)
        expected = writes.get(key, {"contents": "read"})
        assert job.get("permissions", workflow["permissions"]) == expected, context
        if key != ("build-ipa.yml", "build"):
            assert job["runs-on"] == "ubuntu-latest", context
        else:
            assert workflow["on"]["push"] == {"tags": ["v*"]}, context
        publish = key == ("build-ipa.yml", "publish-release")
        if publish:
            assert job["needs"] == "build", context
            assert job["if"] == "github.event_name == 'push' || inputs.publish_release", context
        for step in job["steps"]:
            if "uses" in step:
                check_action(step, pins, context, publish)
            assert "${{" not in step.get("run", ""), f"{context}: pass expressions via env"

assert set(writes) | {("build-ipa.yml", "build"), ("ci.yml", "validate")} <= seen
