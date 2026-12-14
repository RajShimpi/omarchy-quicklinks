# Quick Links

A searchable launcher in the Omarchy bar for the sites you open all day. Type a
few letters, press `Enter`, and the link opens.

Plugin id: `techspawn.quicklinks`

## What it does

- Your links, in your own groups.
- Typing filters by link name, address and group name; every word has to match.
- `Enter` opens the selected link: in your default browser, or as a web app
  window when the link has `"app": true`.
- Copy an address with the button on its row or with `Ctrl+C`.

### Keyboard

The search box has the focus when the panel opens:

- Down / Up or `Ctrl+J` / `Ctrl+K` select a link
- `Enter` opens it
- `Ctrl+C` copies its address (when no text is selected)
- `Esc` closes the panel
- `Tab` / `Shift+Tab` move to the next or previous bar panel

## Install

```bash
omarchy plugin add https://github.com/RajShimpi/omarchy-quicklinks --enable
```

That is the whole install: the widget appears in the bar (right side by default;
`omarchy bar move techspawn.quicklinks --section left` moves it). Open the panel
and click **Edit links**.

To open it with a key, bind this command:

```bash
omarchy-shell techspawn.quicklinks toggle
```

## Settings

Links live in `~/.config/omarchy/quicklinks.json`. If there is no such file,
**Edit links** creates a starter one and opens it in your Omarchy editor. An
existing file is never overwritten. The panel reloads it when you save.

```json
{
  "groups": [
    {
      "name": "Development",
      "links": [
        { "name": "GitHub", "url": "https://github.com" },
        { "name": "Local app", "url": "http://localhost:3000" },
        { "name": "Chat", "url": "https://chat.example.com", "app": true }
      ]
    }
  ]
}
```

| Link key | Meaning |
| --- | --- |
| `name` | Label. Defaults to the address. At most 200 characters are shown. |
| `url` | Required. Without a scheme, `https://` is added. A value starting with `-` or containing control characters is refused. Other schemes and absolute paths are handed to `xdg-open`. A link whose address is longer than 4096 bytes is left out. |
| `app` | `true` opens an `http` or `https` link with `omarchy-launch-webapp`. |
| `icon` | Optional Nerd Font glyph (one or two characters). |

### Limits

The panel runs inside the desktop shell, so the amount it takes in is fixed:

| Limit | Value | Past it |
| --- | --- | --- |
| Size of `quicklinks.json` | 256 KiB | The file is not read; the panel says so. |
| Groups | 100 | The first 100 are used; the panel says so. |
| Links, all groups together | 1000 | The first 1000 are used; the panel says so. |
| Links drawn at a time | 200 | Typing narrows the list down. |
| Name of a link or group | 200 characters | Cut. |
| Address | 4096 bytes | The link is left out. |

The panel never reads the file itself. `scripts/quicklinks list` checks the
size, applies the limits with `jq` and hands the panel the result; the panel
checks the same limits again before it keeps anything. A read that takes longer
than eight seconds is stopped.

## Remove

```bash
omarchy plugin remove techspawn.quicklinks
```

To delete your links too:

```bash
rm -f ~/.config/omarchy/quicklinks.json
```

## Files and privacy

- `~/.config/omarchy/quicklinks.json` is the only file the plugin uses. It reads
  it when the plugin loads and each time the panel opens, creates it only
  through **Edit links** when it is missing, and removes group and other
  permissions from it on each read. If it is a symlink, the file it points to
  is read and keeps its permissions.
- Copying sends the address to `wl-copy` on standard input, and no notification
  is sent. Your clipboard history, if you run one, will keep it.
- Opening a link passes its address to `xdg-open` or `omarchy-launch-webapp` as
  an argument, which other users of the machine could see in the process list.
  Do not put passwords or tokens in links.
- Names and addresses are shown as plain text. The plugin makes no network
  requests of its own.

## Dependencies

Omarchy 4 with `xdg-open`, `wl-copy` (wl-clipboard), `omarchy-launch-webapp`
(needs a Chromium-based browser for web app links), `omarchy-launch-editor` and
`bash`, `jq` and coreutils, all part of a standard Omarchy install.

## License

MIT. See [LICENSE](LICENSE).
