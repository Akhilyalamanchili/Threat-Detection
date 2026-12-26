"""Export the two static-site detectors into the Pages build directory."""
import sys
from pathlib import Path
from ultralytics import YOLO

target = Path(sys.argv[1])
for name in ("yolo11n", "nagar-fire"):
    model = YOLO(f".tools/models/{name}.pt")
    print(model.names)
    output = model.export(format="onnx", imgsz=320, opset=17, simplify=False)
    (target / f"{name}.onnx").write_bytes(Path(output).read_bytes())
