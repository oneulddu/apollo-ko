import re
from pathlib import Path

import yaml


def check_action(step, source, context):
    action = step["uses"]
    assert re.fullmatch(r"[^@\s]+@[0-9a-fA-F]{40}", action), f"{context}: unpinned {action}"
    # YAML parsing discards the required version comment.
    assert re.search(rf"uses:\s*{re.escape(action)}[ \t]+# v\d+[ \t]*$", source, re.M), (
        f"{context}: missing version for {action}"
    )
    if action.startswith("actions/checkout@"):
        assert step["with"]["persist-credentials"] == "false", context


for path in Path(".github/workflows").glob("*.y*ml"):
    source = path.read_text()
    workflow = yaml.load(source, Loader=yaml.BaseLoader)
    assert "pull_request_target" not in workflow["on"], path
    assert workflow["permissions"] == {"contents": "read"}, path
    for name, job in workflow["jobs"].items():
        context = f"{path}:{name}"
        watchdog = path.name == "build-ipa.yml" and name == "runner-watchdog"
        expected = {"actions": "write"} if watchdog else {"contents": "read"}
        assert job.get("permissions", workflow["permissions"]) == expected, context
        if path.name == "ci.yml" or watchdog:
            assert job["runs-on"] == "ubuntu-latest", context
        for step in job["steps"]:
            if "uses" in step:
                check_action(step, source, context)
            assert "${{" not in step.get("run", ""), f"{context}: pass expressions via env"
