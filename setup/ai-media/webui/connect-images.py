"""Runs inside the Open WebUI container: connect its image button and image editing to ComfyUI.
Reads {"make": {"workflow", "inputs"}, "edit": ...} from standard input. Prints "changed" or "same"."""
import asyncio, json, sys

import open_webui.config  # noqa: F401  (sets up the settings store)
from open_webui.models.config import Config

GATE = "http://172.30.77.1:8188"


def nodes(inputs):
    # The number of steps stays as the workflow has it: the page's own default suits other models.
    known = {"prompt": "prompt", "width": "width", "height": "height", "seed": "seed", "image": "image"}
    return [{"type": known[name], "node_ids": [node for node, _ in places], "key": places[0][1]}
            for name, places in inputs.items() if name in known]


async def main():
    flows = json.load(sys.stdin)
    if await Config.get("image_generation.comfyui.base_url"):
        print("same")
        return
    await Config.upsert({
        "image_generation.enable": True,
        "image_generation.engine": "comfyui",
        "image_generation.size": "1024x1024",
        "image_generation.comfyui.base_url": GATE,
        "image_generation.comfyui.workflow": json.dumps(flows["make"]["workflow"]),
        "image_generation.comfyui.nodes": nodes(flows["make"]["inputs"]),
        "images.edit.enable": True,
        "images.edit.engine": "comfyui",
        "images.edit.comfyui.base_url": GATE,
        "images.edit.comfyui.workflow": json.dumps(flows["edit"]["workflow"]),
        "images.edit.comfyui.nodes": nodes(flows["edit"]["inputs"]),
    })
    print("changed")


asyncio.run(main())
