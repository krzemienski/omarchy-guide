"""Runs inside the Open WebUI container: connect its image button and image editing to ComfyUI.
Reads {"make": {"workflow", "inputs"}, "edit": ...} from standard input. Prints "changed" or "same".
  --check   change nothing; print "ok" when the chat page can make and edit images through ComfyUI.

Open WebUI 0.14 keeps image backends as a list of connections. It turns older single-engine settings
into that list once, at its first start, so settings written after that are never read.
Other connections, made by you in the admin settings, are left alone."""
import asyncio, json, sys

import open_webui.config  # noqa: F401  (sets up the settings store)
from open_webui.models.config import Config
from open_webui.utils.images.connections import (
    IMAGE_CONNECTIONS_CONFIG_KEY, IMAGE_EDIT_DEFAULT_MODEL_CONFIG_KEY, IMAGE_GENERATION_DEFAULT_MODEL_CONFIG_KEY,
    PUBLIC_ACCESS_GRANTS, get_image_connection_capabilities, get_image_model_ref, normalize_image_connection)

GATE = "http://172.30.77.1:8188"


def nodes(inputs):
    # The number of steps stays as the workflow has it: the page's own default suits other models.
    known = {"prompt": "prompt", "width": "width", "height": "height", "seed": "seed", "image": "image"}
    return [{"type": known[name], "node_ids": [node for node, _ in places], "key": places[0][1]}
            for name, places in inputs.items() if name in known]


def ours(connections):
    return next((c for c in connections if c.get("type") == "comfyui" and c.get("url") == GATE), None)


async def check():
    connection = ours(await Config.get(IMAGE_CONNECTIONS_CONFIG_KEY) or [])
    able = get_image_connection_capabilities(connection) if connection else {}
    default = await Config.get(IMAGE_GENERATION_DEFAULT_MODEL_CONFIG_KEY)
    good = able.get("image_generation") and able.get("image_edit") and default == get_image_model_ref(connection["id"], "")
    print("ok" if good else "missing")


async def connect():
    flows = json.load(sys.stdin)
    connections = await Config.get(IMAGE_CONNECTIONS_CONFIG_KEY) or []
    if ours(connections):
        print("same")
        return
    connection = normalize_image_connection({
        "name": "ComfyUI", "type": "comfyui", "url": GATE,
        "config": {
            "access_grants": PUBLIC_ACCESS_GRANTS, "auth_type": "none", "size": "1024x1024",
            "workflow": flows["make"]["workflow"], "nodes": nodes(flows["make"]["inputs"]),
            "edit_workflow": flows["edit"]["workflow"], "edit_nodes": nodes(flows["edit"]["inputs"]),
        },
    })
    reference = get_image_model_ref(connection["id"], "")  # a ComfyUI connection offers one model: its workflow
    updates = {IMAGE_CONNECTIONS_CONFIG_KEY: [*connections, connection]}
    for key in (IMAGE_GENERATION_DEFAULT_MODEL_CONFIG_KEY, IMAGE_EDIT_DEFAULT_MODEL_CONFIG_KEY):
        if not await Config.get(key):  # keep a default you chose
            updates[key] = reference
    await Config.upsert(updates)
    print("changed")


asyncio.run(check() if "--check" in sys.argv else connect())
