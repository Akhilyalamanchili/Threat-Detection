"""Incident coordination. Only structured simulation observations reach Ollama."""

import json
import os
from queue import Full, Queue
from threading import Thread
from typing import TypedDict
from urllib.request import Request, urlopen

from langgraph.graph import END, START, StateGraph


class Review(TypedDict, total=False):
    report: dict
    finding: str
    urgency: str
    unit: str
    description: str


def investigate(state):
    report = state["report"]
    labels = report["observations"]
    details = ", ".join(f"{cam} ({kind.replace('_', ' ')})" for cam, kind in labels.items())
    finding = f"Observed by {details} at {report['seconds']:.1f} simulated seconds."
    if report["conflict"]:
        finding += " Cameras disagree about the source of the fire. Check the evidence."
    return {"finding": finding}


def assess(state):
    event = state["report"]
    if event["kind"] in {"collision_risk", "possible_fall", "panic"}:
        return {"urgency": "high"}
    return {"urgency": event["priority"]}


def respond(state):
    kind = state["report"]["kind"]
    unit = ""
    if kind.endswith("fire"):
        unit = "Fire engine"
    elif kind in {"collision", "pedestrian_collision", "pileup", "panic", "possible_fall"}:
        unit = "Ambulance"
    elif kind in {"wrong_way", "restricted_entry", "unattended_bag", "road_closure"}:
        unit = "Police"
    return {"unit": unit}


def supervise(state):
    event = state["report"]
    description = state["finding"]
    if event["kind"] == "collision_risk":
        description += " Projected paths converge within two seconds if current velocities continue."
    if state["unit"]:
        description += " Suggested simulated response — " + state["unit"] + "."
    insights = event.get("analysis")
    if insights:
        description += f" Activity estimate {insights['activity'].lower()}. Motion error {insights['anomaly_ratio']:.2f} times the baseline threshold."
    return {"description": description}


def workflow():
    graph = StateGraph(Review)
    graph.add_sequence([investigate, assess, respond, supervise])
    graph.add_edge(START, "investigate")
    graph.add_edge("supervise", END)
    return graph.compile()


class Summaries:
    """Optional background narration. The evidence and dispatch never depend on it."""

    def __init__(self, folder):
        self.folder = folder
        self.model = os.getenv("NAGAR_OLLAMA_MODEL")
        self.pending = Queue(maxsize=8)
        if self.model:
            Thread(target=self.run, daemon=True).start()

    def submit(self, event):
        if self.model:
            try:
                self.pending.put_nowait(event)
            except Full:
                pass

    def run(self):
        while True:
            event = self.pending.get()
            facts = {k: event[k] for k in ("observations", "conflict", "seconds", "status", "priority")}
            data = {
                "model": self.model,
                "stream": False,
                "prompt": "Summarize this simulated CCTV evidence in one sentence. Preserve uncertainty and disagreements. Do not infer causes or recommend actions. " + json.dumps(facts),
                "options": {"num_predict": 80, "temperature": 0},
            }
            try:
                request = Request("http://127.0.0.1:11434/api/generate", json.dumps(data).encode(), {"Content-Type": "application/json"})
                with urlopen(request, timeout=12) as response:
                    summary = json.load(response)["response"].strip()
                if summary:
                    target = (self.folder / event["evidence"]).with_suffix(".txt")
                    temp = target.with_suffix(".part")
                    temp.write_text(summary[:600])
                    temp.replace(target)
            except (OSError, ValueError, KeyError, TypeError, AttributeError):
                print("Local summary unavailable. Using the incident report.", flush=True)
