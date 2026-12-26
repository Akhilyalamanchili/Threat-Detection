"""Optional local vision-language captions for saved evidence. Never changes an alert."""

import argparse
import base64
import http.client
import json
import re
from pathlib import Path


def caption(model, image):
    data = {
        "model": model,
        "stream": False,
        "prompt": "Describe the visible scene in one short sentence. Do not identify people or infer intent. Mention uncertainty.",
        "images": [base64.b64encode(image).decode("ascii")],
    }
    connection = http.client.HTTPConnection("127.0.0.1", 11434, timeout=90)
    try:
        connection.request(
            "POST",
            "/api/generate",
            json.dumps(data),
            {"Content-Type": "application/json"},
        )
        response = connection.getresponse()
        if response.status != 200:
            raise RuntimeError(f"Local model returned HTTP {response.status}")
        return json.loads(response.read())["response"].strip()
    finally:
        connection.close()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("model", help="Installed local Ollama vision model")
    parser.add_argument("--out", type=Path, default=Path(".phase4/evidence"))
    args = parser.parse_args()
    for line in (args.out / "alerts.jsonl").read_text().splitlines():
        name = json.loads(line)["evidence"]
        if not re.fullmatch(r"[a-f0-9]{32}-C0[1-8](?:-[0-9]+-[a-z_]+)?\.jpg", name):
            continue
        image = args.out / name
        target = image.with_suffix(".txt")
        if not target.exists() and image.is_file() and not image.is_symlink():
            target.write_text(caption(args.model, image.read_bytes()))
            print(name, target.read_text())


if __name__ == "__main__":
    main()
