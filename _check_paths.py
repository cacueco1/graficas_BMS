"""Diagnostic: check path resolution for frozen vs source mode."""
import sys, os

exe_dir = os.path.abspath("dist/GRAPS_LOGS_BMS")
print(f"EXE_DIR would be: {exe_dir}")
print(f"logs_dir: {os.path.join(exe_dir, 'logs')}")
print(f"logs/ exists: {os.path.isdir(os.path.join(exe_dir, 'logs'))}")
print(f"notes/ exists: {os.path.isdir(os.path.join(exe_dir, 'notes'))}")
print(f"data/ exists: {os.path.isdir(os.path.join(exe_dir, 'data'))}")

logs_dir = os.path.join(exe_dir, "logs")
exts = (".csv", ".log", ".txt", ".xls", ".raw")
files = [f for f in os.listdir(logs_dir) if any(f.lower().endswith(e) for e in exts)]
print(f"Files in logs/: {files}")

notes_dir = os.path.join(exe_dir, "notes")
notes_files = os.listdir(notes_dir)
print(f"Files in notes/: {notes_files}")

# Check if QML exists where BASE_DIR would look
qml_path = os.path.join(exe_dir, "src", "qml", "Main.qml")
print(f"QML exists at BASE_DIR path: {os.path.exists(qml_path)}")
if os.path.exists(qml_path):
    print(f"  QML size: {os.path.getsize(qml_path)} bytes")
    src_qml = os.path.join("src", "qml", "Main.qml")
    print(f"  Source QML size: {os.path.getsize(src_qml)} bytes")
