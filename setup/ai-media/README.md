# Local AI on an Omarchy laptop

Chat, image and video models that run on the laptop's own NVIDIA card, reachable from elsewhere over
SSH. Made for a card with 16 GB of memory and a machine with 64 GB of RAM. The downloads take about
235 GB.

## Set up

```bash
./setup.sh all              # or one part: ./setup.sh ollama
./verify.sh all             # look, change nothing
./verify.sh all --generate  # also make a reply, images and clips
./uninstall.sh image        # take a part out; asks before deleting models or chats
```

| Part | What it does | Needs from you |
|---|---|---|
| `baseline` | Proves that the disk and the graphics driver do not damage data | |
| `ssh` | Keys only, one user, no blocking by address | A login from another machine within 5 minutes, or it undoes itself |
| `keep-awake` | A bar button: screen on, no sleep | |
| `ollama` | A newer Ollama and four uncensored models | |
| `webui` | Open WebUI, a private chat page | A name and password for the first account |
| `lmstudio` | LM Studio, started when you want it | One visit to its settings |
| `image`, `video` | ComfyUI and its models | A Hugging Face login for two of them |
| `sdwebui` | Stable Diffusion WebUI (Forge Neo), on the same models | |
| `access` | Short commands and launchers | |

FLUX 3 Klein (image editing) and LTX-2.5 (video) ask you to accept a licence. Open
[FLUX 3 Klein](https://huggingface.co/black-forest-labs/flux-3-image-klein-comfy) and
[LTX-2.5](https://huggingface.co/Lightricks/LTX-2.5), accept, then run `hf auth login`.

## Use

| | On the laptop | From the Mac, with `ssh thinkpad-ai` open |
|---|---|---|
| Chat | http://localhost:8080 | http://localhost:18080 |
| Images and video | http://localhost:8188 | http://localhost:18188 |
| Stable Diffusion WebUI | http://localhost:7860 | http://localhost:17860 |
| Ollama | http://localhost:11434 | http://localhost:21434 |
| LM Studio | http://localhost:1234/v1 | http://localhost:11235/v1 |

The Mac's entries are in [files/mac-ssh-config.example](files/mac-ssh-config.example). None of these
pages is open to the network, and all but the chat page have no login of their own, so keep it so.

```bash
ai-gpu status               # who holds the graphics card
ai-gpu image                # make room for images; also: chat, video, free
comfy-run --list            # the saved workflows and their options
comfy-run zimage --prompt "a red fox in snow"
comfy-run krea --uncensored --prompt "..."   # the version without content limits; also for the LTX clips
comfy-run video-fast --watch --prompt "..."  # 5 seconds; logs heat and memory, stops the job at 90 °C
comfy-run video-quality --image photo.png    # larger and slower; the clip starts from the image
```

Chat and images take turns on the card by themselves: `ai-gpu-gate` sits in front of ComfyUI, lets a
reply finish, unloads the chat model before a new job, and frees ComfyUI after 30 idle seconds.

Models: `nick-daily` (general, reads images), `nick-fast`, `nick-coder`, `nick-large` (slow).

**Keep awake.** Left click turns it on or off; right click also keeps the laptop awake with the lid
closed. Over SSH: `omarchy toggle idle stay-awake`, `allow-idle` or `status`. While it is on, the
screen never locks by itself: lock it by hand in public.

**Sleep.** Ollama and ComfyUI stop before the laptop sleeps and start again when it wakes, because
sleeping with a model on the graphics card may freeze the laptop. Closing the lid on battery therefore
ends a clip or reply in progress. LM Studio is not covered: unload its model first (`ai-gpu free`). A model left loaded there also makes the
others several times slower.

**Thunderbolt dock.** Do not plug in or unplug a dock while something is generating. On the first
laptop, a dock connection that dropped or came back while the card was busy was followed twice by a
freeze within 25 seconds. The cause is not proven. Run `ai-gpu free` first.

## Control from elsewhere

- **Root.** `ssh -t thinkpad sudo ...` asks for the password. For a stretch without it, run
  `omarchy sudo passwordless 480` (minutes); `--active` tells whether it is on, `--disable` ends it.
- **Desktop commands** need the session's name first:
  `export HYPRLAND_INSTANCE_SIGNATURE=$(ls /run/user/$UID/hypr | head -n 1)`.
- **Never restart the laptop from far away.** Its disk is encrypted: it waits for the passphrase at
  the keyboard, with the tunnel down.
- **Do not install fail2ban.** Through the tunnel every login, yours and a scanner's, comes from the
  same address, so a ban locks you out.

## Updates

- **Open WebUI**: look for a new version every month, as security fixes are frequent. Change the
  version and digest in `webui/compose.yaml`, then `./setup.sh webui`; it keeps a copy of the chats.
- **ComfyUI**: the version is in `parts/image.sh`, the packages in `comfy/requirements.lock`;
  `comfy/lock-settings.toml` says how to renew it.
- **Ollama**: when Omarchy packages 0.40.25 or newer, `./setup.sh ollama` goes back to that by itself.
- After a new graphics driver or kernel, `./setup.sh baseline` tests the disk again.

Add no custom nodes to ComfyUI without reading them, and no `.ckpt` or `.pt` model files: both can
run code.

**Stable Diffusion WebUI.** Forge Neo, the maintained successor of AUTOMATIC1111's page, with txt2img,
img2img and inpainting. It reads the same model folders as ComfyUI. It is not running until you open
http://localhost:7860; the first visit takes about a minute, and 30 minutes after the last use it stops
and gives its graphics memory back. Pick a checkpoint and its UI preset (`xl` for SDXL) at the top.
Its pictures go to `/srv/ai/output/forge`.
