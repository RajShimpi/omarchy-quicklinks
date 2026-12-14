import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Quick Links: type to filter, Enter opens the top match. Links live in
// ~/.config/omarchy/quicklinks.json; "app": true opens a link as a web app
// window instead of a browser tab.
Panel {
  id: root
  moduleName: "techspawn.quicklinks"
  ipcTarget: "techspawn.quicklinks"
  manageIpc: true

  readonly property string configPath: Quickshell.env("HOME") + "/.config/omarchy/quicklinks.json"
  readonly property color fg: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string font: root.bar ? root.bar.fontFamily : Style.font.family

  property var groups: []
  property string error: ""
  property string query: ""
  property int cursor: 0
  property string notice: ""

  readonly property string helper: decodeURIComponent(Qt.resolvedUrl("scripts/quicklinks").toString().replace(/^file:\/\//, ""))

  // The panel lives in the long-running shell, so a very large settings file
  // must not turn into thousands of rows: only the first maxRows matches are
  // drawn, and typing narrows them down.
  readonly property int maxRows: 200
  readonly property int maxLabel: 200
  readonly property int maxAddress: 4096

  // Flat list of { group, link } rows that match the query, and whether more
  // matched than are shown.
  readonly property var matches: {
    var words = query.trim().toLowerCase().split(/\s+/).filter(function(w) { return w !== "" })
    var out = []
    var more = false
    for (var i = 0; i < groups.length && !more; i++) {
      var g = groups[i]
      for (var j = 0; j < g.links.length; j++) {
        var l = g.links[j]
        var hay = (l.name + " " + l.url + " " + g.name).toLowerCase()
        if (!words.every(function(w) { return hay.indexOf(w) >= 0 })) continue
        if (out.length >= maxRows) { more = true; break }
        out.push({ group: g.name, link: l })
      }
    }
    return { rows: out, more: more }
  }
  readonly property var rows: matches.rows

  // The first `count` characters of `text`, never half of a glyph: the Nerd
  // Font icons lie past U+FFFF and take two UTF-16 units each.
  function firstGlyphs(text, count) {
    var out = ""
    for (var i = 0; i < text.length && count > 0; count--) {
      var unit = text.charCodeAt(i)
      var size = unit >= 0xD800 && unit <= 0xDBFF && i + 1 < text.length ? 2 : 1
      out += text.substr(i, size)
      i += size
    }
    return out
  }

  function parse(text) {
    try {
      var d = JSON.parse(text)
      // An address longer than maxAddress is dropped rather than cut short: a
      // cut address would open a different page.
      groups = (Array.isArray(d.groups) ? d.groups : []).filter(function(g) { return !!g }).map(function(g) {
        var links = (Array.isArray(g.links) ? g.links : []).filter(function(l) { return l && l.url && String(l.url).length <= maxAddress })
        return { name: String(g.name || "Links").slice(0, maxLabel), links: links.map(function(l) {
          return { name: String(l.name || l.url).slice(0, maxLabel), url: String(l.url), icon: firstGlyphs(String(l.icon || ""), 2), app: !!l.app }
        }) }
      })
      error = ""
    } catch (e) {
      groups = []
      error = "quicklinks.json has an error: " + e.message
    }
  }

  // The address to open, or "" when it is not safe to hand to a launcher: one
  // starting with "-" would be read as an option. A bare host gets https://.
  function address(url) {
    var u = String(url || "").trim()
    if (u === "" || u.charAt(0) === "-" || /[\x00-\x1f\x7f]/.test(u)) return ""
    // "localhost:3000" and "example.com:8443/x" are hosts, not schemes.
    var hostPort = /^(localhost|[a-z0-9-]+(\.[a-z0-9-]+)+):[0-9]+([\/?#]|$)/i.test(u)
    if (u.charAt(0) === "/" || (!hostPort && /^[a-z][a-z0-9+.-]*:/i.test(u))) return u
    return "https://" + u
  }

  function openLink(l) {
    var u = l ? address(l.url) : ""
    if (u === "") { notice = "That link has no address that can be opened"; return }
    if (l.app && /^https?:\/\//i.test(u)) Quickshell.execDetached(["omarchy-launch-webapp", u])
    else Quickshell.execDetached(["xdg-open", u])
    close()
  }

  // The address goes to wl-copy on stdin, never in the process arguments.
  function copyLink(l) {
    if (!l || copyProc.running) return
    copyProc.url = l.url
    copyProc.label = l.name
    copyProc.stdinEnabled = true
    copyProc.running = true
  }

  // Writes a starter file the first time; an existing file is left as it is.
  function editConfig() {
    if (!initProc.running) initProc.running = true
  }

  // Owner-only settings file, also after an editor rewrote it.
  function secureFiles() {
    if (!secureProc.running) secureProc.running = true
  }

  Process {
    id: copyProc
    property string url: ""
    property string label: ""
    command: ["wl-copy", "--type", "text/plain"]
    onStarted: {
      copyProc.write(copyProc.url)
      copyProc.stdinEnabled = false
    }
    onExited: function(code) {
      root.notice = code === 0 ? "Copied link: " + copyProc.label : "Couldn't copy the link to the clipboard"
    }
  }

  Process {
    id: secureProc
    command: [root.helper, "secure"]
  }

  Process {
    id: initProc
    command: [root.helper, "init"]
    onExited: function(code) {
      if (code !== 0) { root.error = "Couldn't create " + root.configPath; return }
      configFile.reload()
      Quickshell.execDetached(["omarchy-launch-editor", root.configPath])
      root.close()
    }
  }

  Component.onCompleted: secureFiles()
  onRowsChanged: if (cursor >= rows.length) cursor = 0
  onOpenedChanged: if (opened) { query = ""; cursor = 0; notice = ""; search.text = ""; search.forceActiveFocus(); configFile.reload(); secureFiles() }
  onQueryChanged: { cursor = 0; notice = "" }

  FileView {
    id: configFile
    path: root.configPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { root.parse(text()); root.secureFiles() }
    onLoadFailed: { root.groups = []; root.error = "No settings yet. Press Edit links to create " + root.configPath }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰌷"
    tooltipText: "Quick links"
    onPressed: function(b) { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: search
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      spacing: Style.space(10)

      TextField {
        id: search
        width: parent.width
        placeholderText: "Search links…  (Enter opens, Ctrl+C copies)"
        foreground: root.fg
        font.family: root.font
        onTextChanged: root.query = text
        Keys.onPressed: function(e) {
          var n = root.rows.length
          if (e.key === Qt.Key_Escape) { root.close(); e.accepted = true }
          else if (e.key === Qt.Key_Down || (e.key === Qt.Key_J && e.modifiers & Qt.ControlModifier)) { if (n) root.cursor = (root.cursor + 1) % n; e.accepted = true }
          else if (e.key === Qt.Key_Up || (e.key === Qt.Key_K && e.modifiers & Qt.ControlModifier)) { if (n) root.cursor = (root.cursor - 1 + n) % n; e.accepted = true }
          else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (n) root.openLink(root.rows[root.cursor].link); e.accepted = true }
          else if (e.key === Qt.Key_C && (e.modifiers & Qt.ControlModifier) && search.selectedText === "") { if (n) root.copyLink(root.rows[root.cursor].link); e.accepted = true }
          else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) { root.switchPanel(e.key === Qt.Key_Backtab || e.modifiers & Qt.ShiftModifier ? -1 : 1); e.accepted = true }
        }
      }

      Text {
        textFormat: Text.PlainText
        visible: root.error !== ""
        width: parent.width
        wrapMode: Text.Wrap
        text: root.error
        color: Commons.Color.accent
        font.family: root.font
        font.pixelSize: Style.font.bodySmall
      }

      Text {
        textFormat: Text.PlainText
        visible: root.notice !== ""
        width: parent.width
        text: root.notice
        color: Qt.darker(root.fg, 1.4)
        font.family: root.font
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }

      Flickable {
        id: list
        width: parent.width
        height: Math.min(listCol.implicitHeight, Style.space(420))
        contentHeight: listCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: listCol
          width: list.width
          spacing: Style.space(2)

          Repeater {
            model: root.rows

            delegate: Column {
              id: row
              required property var modelData
              required property int index
              readonly property bool firstOfGroup: index === 0 || root.rows[index - 1].group !== modelData.group
              readonly property bool hot: root.cursor === index
              width: listCol.width
              spacing: Style.space(2)

              onHotChanged: if (hot) {
                if (y < list.contentY) list.contentY = y
                else if (y + height > list.contentY + list.height) list.contentY = y + height - list.height
              }

              PanelSectionHeader {
                visible: row.firstOfGroup
                topPadding: row.index === 0 ? 0 : Style.space(8)
                text: row.modelData.group.toUpperCase()
                foreground: root.fg
                fontFamily: root.font
              }

              Rectangle {
                width: parent.width
                height: Style.space(40)
                radius: Style.cornerRadius
                color: row.hot ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.18) : "transparent"
                border.width: row.hot ? 1 : 0
                border.color: Commons.Color.accent

                Row {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(10)
                  anchors.rightMargin: Style.space(10)
                  spacing: Style.space(10)

                  Text {
                    textFormat: Text.PlainText
                    width: Style.space(20)
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.link.icon || (row.modelData.link.app ? "󰖟" : "󰌷")
                    color: root.fg
                    font.family: root.font
                    font.pixelSize: Style.font.title
                  }
                  Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Style.space(70)
                    Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      text: row.modelData.link.name
                      color: root.fg
                      font.family: root.font
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      elide: Text.ElideRight
                    }
                    Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      text: row.modelData.link.url.replace(/^https?:\/\//, "")
                      color: Qt.darker(root.fg, 1.7)
                      font.family: root.font
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideMiddle
                    }
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰆏"
                    color: copyArea.containsMouse ? Commons.Color.accent : Qt.darker(root.fg, 1.6)
                    font.family: root.font
                    font.pixelSize: Style.font.body
                    MouseArea {
                      id: copyArea
                      anchors.fill: parent
                      anchors.margins: -6
                      hoverEnabled: true
                      z: 2
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.copyLink(row.modelData.link)
                    }
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  anchors.rightMargin: Style.space(34)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.cursor = row.index
                  onClicked: root.openLink(row.modelData.link)
                }
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: root.rows.length === 0 && root.error === ""
            width: parent.width
            topPadding: Style.space(10)
            horizontalAlignment: Text.AlignHCenter
            text: "No links match “" + root.query + "”"
            color: Qt.darker(root.fg, 1.5)
            font.family: root.font
            font.pixelSize: Style.font.bodySmall
          }
        }
      }

      // Below the list, not inside it, so it is seen without scrolling to the end.
      Text {
        textFormat: Text.PlainText
        visible: root.matches.more
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: "Showing the first " + root.maxRows + " links. Type to narrow them down."
        color: Qt.darker(root.fg, 1.5)
        font.family: root.font
        font.pixelSize: Style.font.caption
      }

      Button {
        width: parent.width
        text: "Edit links"
        iconText: "󰏫"
        fontSize: Style.font.bodySmall
        foreground: root.fg
        fontFamily: root.font
        bordered: true
        tooltipText: root.configPath
        onClicked: root.editConfig()
      }
    }
  }
}
