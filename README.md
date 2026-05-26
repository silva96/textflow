# textflow

TextFlow is a small Ubuntu tray app for transforming clipboard text with GPT.

It runs as an AppIndicator in the GNOME top bar. You copy text manually, choose an action from the tray dropdown, and TextFlow writes the result back to the clipboard. It does not install global shortcuts, synthesize keyboard input, or paste into other apps.

## Features

- Translate clipboard text to a configurable language, defaulting to English.
- Rewrite clipboard text so it sounds natural to a native speaker.
- Toggle dictation: record from the selected Ubuntu microphone, transcribe with GPT, clean filler words and repeated fragments, then copy the result.
- Show tray status labels such as `Translating ...`, `Rewriting ...`, `Listening ...`, and `Transcribing ...`.

## Requirements

- Ubuntu GNOME on Wayland.
- Ruby 3.1 or newer.
- Bundler.
- An OpenAI API key.
- Ubuntu AppIndicator support. Ubuntu usually ships this enabled by default.

System packages:

```sh
sudo apt update
sudo apt install -y \
  build-essential \
  ruby \
  ruby-dev \
  bundler \
  libayatana-appindicator3-1 \
  wl-clipboard \
  pulseaudio-utils
```

If the tray icon does not appear, install or enable Ubuntu's AppIndicator extension:

```sh
sudo apt install -y gnome-shell-extension-appindicator
gnome-extensions enable ubuntu-appindicators@ubuntu.com
```

You may need to log out and back in after changing GNOME Shell extensions.

## Install From Source

Clone the repository as `textflow`:

```sh
git clone https://github.com/silva96/textflow.git
cd textflow
bundle install
bundle exec bin/textflow init-config
```

`init-config` creates:

- `~/.config/textflow/config.yml`
- `~/.config/textflow/env`

Add your OpenAI key to `~/.config/textflow/env`:

```sh
OPENAI_API_KEY=sk-...
```

Then check the install:

```sh
bundle exec bin/textflow doctor
```

To also test microphone capture, run this and speak for a few seconds:

```sh
bundle exec bin/textflow doctor --audio
```

## Run

Foreground:

```sh
bundle exec bin/textflow run
```

Use the tray dropdown:

1. Copy text manually.
2. Click the TextFlow indicator in the top bar.
3. Choose `Translate clipboard` or `Fix clipboard`.
4. Paste manually wherever you want the result.

For dictation:

1. Click `Start/stop dictation`.
2. Speak.
3. Click `Start/stop dictation` again.
4. Paste the cleaned transcript from the clipboard.

## Background Service

Install a systemd user service:

```sh
bundle exec bin/textflow install-service --enable
```

Useful service commands:

```sh
systemctl --user status textflow.service
systemctl --user restart textflow.service
journalctl --user -u textflow.service -f
```

If you set `OPENAI_API_KEY` in your shell instead of `~/.config/textflow/env`, import it before starting the service:

```sh
systemctl --user import-environment OPENAI_API_KEY
systemctl --user restart textflow.service
```

## Commands

```sh
bundle exec bin/textflow run
bundle exec bin/textflow translate
bundle exec bin/textflow fix
bundle exec bin/textflow dictate-toggle
bundle exec bin/textflow doctor
bundle exec bin/textflow doctor --audio
bundle exec bin/textflow config-path
```

Global options:

```sh
bundle exec bin/textflow --config /path/to/config.yml run
bundle exec bin/textflow --debug translate
```

`--debug` enables full content logging for that command. Without `--debug`, TextFlow logs byte counts only, not clipboard text, translations, transcripts, or cleaned output.

## Configuration

Default config:

```yml
text:
  target_language: English
ai:
  api_key_env: OPENAI_API_KEY
  openai_api_base:
  model: gpt-4o-mini
  temperature: 0.2
  timeout_seconds: 60
audio:
  recorder: auto
  source: "@DEFAULT_SOURCE@"
  transcription_model: gpt-4o-mini-transcribe
  language:
status_icon:
  enabled: true
  poll_interval_seconds: 0.25
```

Notes:

- `text.target_language` controls translation output.
- `ai.model` controls translate/fix/clean requests.
- `audio.transcription_model` controls speech-to-text.
- `audio.language` can be set to a language code such as `en` or `es`, or left blank for auto-detection.
- `audio.source: "@DEFAULT_SOURCE@"` follows the microphone selected in Ubuntu Sound Settings.

To pin a specific microphone:

```sh
pactl list short sources
```

Then set `audio.source` to one of the source names, or override one run:

```sh
TEXTFLOW_AUDIO_SOURCE=alsa_input.example bundle exec bin/textflow dictate-toggle
```

## Logs And Privacy

Action logs are written to:

```sh
~/.local/state/textflow/textflow.log
```

By default, logs do not include clipboard text, model output, transcripts, or cleaned dictation. They include byte counts and operational steps only.

To include full input and output content while debugging:

```sh
bundle exec bin/textflow --debug translate
bundle exec bin/textflow --debug fix
bundle exec bin/textflow --debug dictate-toggle
```

## Troubleshooting

No tray icon:

```sh
bundle exec bin/textflow doctor
gnome-extensions list | grep -i indicator
```

Make sure `libayatana-appindicator3-1` is installed and the AppIndicator GNOME extension is enabled.

No dropdown:

TextFlow uses `libayatana-appindicator3-1`, which exports the DBusMenu interface used by Ubuntu's AppIndicator extension. The newer `libayatana-appindicator-glib2` can show an icon on Ubuntu GNOME but may not open the dropdown menu in the default extension.

Clipboard does not work:

```sh
wl-paste
printf 'hello' | wl-copy
```

Install `wl-clipboard` if either command is missing.

Dictation records no audio:

```sh
pactl get-default-source
bundle exec bin/textflow doctor --audio
```

If the audio doctor reports `0` bytes or silence, choose the intended microphone in Ubuntu Sound Settings and run the doctor again. You can also pin `audio.source` in the config.

OpenAI request fails:

- Check `~/.config/textflow/env`.
- Make sure `OPENAI_API_KEY` is present.
- Run `bundle exec bin/textflow doctor`.
- If you use a custom API base, check `ai.openai_api_base`.

## Development

Run checks:

```sh
bundle exec rake syntax
bundle exec rake test
```

The executable is [bin/textflow](bin/textflow). Most code lives under [lib/textflow](lib/textflow).

## License

MIT. See [LICENSE](LICENSE).
