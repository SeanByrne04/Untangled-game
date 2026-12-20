"""Hand-made solved boards for testing the tools. The first two copy the two sketches in docs/level-design.md."""

def sketch1():
    return {"arch": "fixture_sketch1", "ropes": [
        {"color": "green", "a": (360, 260), "b": (360, 640)},
        {"color": "red", "a": (260, 300), "b": (460, 300), "slack": 0.02},
        {"color": "yellow", "a": (200, 500), "b": (520, 500), "slack": 0.02},
        {"color": "blue", "a": (180, 900), "b": (400, 900), "slack": 0.1},
    ]}


def sketch2():
    return {"arch": "fixture_sketch2", "ropes": [
        {"color": "red", "a": (250, 500), "b": (450, 500)},
        {"color": "green", "a": (250, 330), "b": (520, 650), "slack": 0.02},
        {"color": "blue", "a": (200, 850), "b": (330, 850)},
        {"color": "yellow", "a": (200, 770), "b": (200, 950), "slack": 0.02},
        {"color": "purple", "a": (100, 200), "b": (120, 520), "slack": 0.15},
    ]}


def chain3():
    return {"arch": "fixture_chain", "ropes": [
        {"color": "orange", "a": (200, 700), "b": (400, 700)},
        {"color": "green", "a": (270, 560), "b": (530, 800), "slack": 0.02},
        {"color": "blue", "a": (560, 660), "b": (380, 900), "slack": 0.02},
    ]}

ALL = {"sketch1": sketch1, "sketch2": sketch2, "chain3": chain3}
