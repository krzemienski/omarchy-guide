import sys
from pathlib import Path

# Tests import the tool's flat modules (palette, loops, engine, render).
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
