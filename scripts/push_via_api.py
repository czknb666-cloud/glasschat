"""在 github.com:443 被墙/被重置时，用 GitHub Git Data API 完成一次提交。

用法: python push_via_api.py <owner/repo> <token> <branch> <commit-message>
只提交 git 已跟踪的文件（git ls-files），base_tree 保留其余内容。
"""
import base64
import json
import subprocess
import sys
import urllib.request

API = "https://api.github.com"


def call(method, path, token, payload=None):
    url = API + path
    data = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", "Bearer " + token)
    req.add_header("Accept", "application/vnd.github+json")
    req.add_header("X-GitHub-Api-Version", "2022-11-28")
    req.add_header("User-Agent", "dsh")
    if data:
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=60) as resp:
        body = resp.read().decode()
        return json.loads(body) if body.strip() else {}


def main():
    repo, token, branch, message = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

    files = subprocess.check_output(
        ["git", "-c", "core.quotepath=false", "ls-files"],
        text=True,
        encoding="utf-8",
    ).splitlines()
    files = [f for f in files if f.strip()]
    print(f"跟踪文件数: {len(files)}")

    ref = call("GET", f"/repos/{repo}/git/ref/heads/{branch}", token)
    head_sha = ref["object"]["sha"]
    commit = call("GET", f"/repos/{repo}/git/commits/{head_sha}", token)
    base_tree = commit["tree"]["sha"]
    print(f"远端 HEAD: {head_sha[:8]}  base_tree: {base_tree[:8]}")

    tree_entries = []
    for i, path in enumerate(files, 1):
        with open(path, "rb") as fh:
            content = base64.b64encode(fh.read()).decode()
        blob = call("POST", f"/repos/{repo}/git/blobs", token,
                    {"content": content, "encoding": "base64"})
        mode = "100755" if path.endswith(".sh") else "100644"
        tree_entries.append({"path": path, "mode": mode, "type": "blob", "sha": blob["sha"]})
        if i % 10 == 0 or i == len(files):
            print(f"  已上传 {i}/{len(files)}")

    tree = call("POST", f"/repos/{repo}/git/trees", token,
                {"base_tree": base_tree, "tree": tree_entries})
    print(f"新 tree: {tree['sha'][:8]}")

    new_commit = call("POST", f"/repos/{repo}/git/commits", token,
                      {"message": message, "tree": tree["sha"], "parents": [head_sha]})
    print(f"新 commit: {new_commit['sha'][:8]}")

    call("PATCH", f"/repos/{repo}/git/refs/heads/{branch}", token,
         {"sha": new_commit["sha"], "force": False})
    print("branch updated")


if __name__ == "__main__":
    main()
