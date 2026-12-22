# Set up this repo in the cloud

All three cloud coding surfaces share one install script: [`.devcontainer/setup.sh`](.devcontainer/setup.sh).

## Claude Code (web, mobile, desktop)

Do this once. Afterwards `Shipwright` is in the environment list on your phone, the web and the desktop app.

1. Open https://claude.ai/settings/claude-code in a browser and find **Cloud environments**.
2. Click **Add**. **Name:** `Shipwright`. **Repositories:** `Nimblesite/Shipwright`.
3. **Network access:** choose **Full**.
4. **Setup script:** paste this:

```bash
#!/bin/bash
# Runs .devcontainer/setup.sh from the cloned repo.
{ find / -maxdepth 6 \( -path /proc -o -path /sys \) -prune -o -path '*/.devcontainer/setup.sh' -print0 2>/dev/null || true; } | xargs -0 -r -n1 bash
```

5. Click **Add environment**.

**Start working:** pick the `Shipwright` repo and the `Shipwright` environment, or open
https://claude.ai/code?repositories=Nimblesite/Shipwright&environment=Shipwright

## Google Antigravity (Remote Agents — web, mobile, desktop, CLI)

No manual setup script is needed. [`.agents/environment.json`](.agents/environment.json) runs `bash .devcontainer/setup.sh` automatically on every new Remote Agents session from [antigravity.google.com](https://antigravity.google.com), the Antigravity App (**Remote**), Antigravity Mobile (Android/iOS), or `agy --remote-agent`. Connect `Nimblesite/Shipwright` under **Projects > Resources > GitHub** and start working.

## OpenAI Codex (web, mobile, desktop)

Do this once so `Shipwright` appears in the Codex mobile app and web composer.

1. Open https://chatgpt.com/codex, click **Work in** > **Cloud** > **Create environment** > **Get started**.
2. Select `Nimblesite/Shipwright` and configure setup to run `bash .devcontainer/setup.sh`.
3. Enable **Unrestricted** internet access, then click **Publish**.
