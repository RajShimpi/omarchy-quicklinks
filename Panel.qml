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

  // Flat list of { group, link } rows that match the query.
  readonly property var rows: {
    var q = query.trim().toLowerCase()
    var out = []
    groups.forEach(function(g) {
      (g.links || []).forEach(function(l) {
        var hay = (l.name + " " + l.url + " " + g.name).toLowerCase()
        if (q === "" || q.split(/\s+/).every(function(w) { return hay.indexOf(w) >= 0 }))
          out.push({ group: g.name, link: l })
      })
    })
    return out
  }

  function parse(text) {
    try {
      var d = JSON.parse(text)
      groups = Array.isArray(d.groups) ? d.groups : []
      error = ""
    } catch (e) {
      groups = []
      error = "quicklinks.json has an error: " + e.message
    }
  }

  function openLink(l) {
    if (!l || !l.url) return
    if (l.app) Quickshell.execDetached(["omarchy-launch-webapp", l.url])
    else Quickshell.execDetached(["xdg-open", l.url])
    close()
  }

  function copyLink(l) {
    Quickshell.execDetached(["wl-copy", l.url])
    Quickshell.execDetached(["omarchy-notification-send", "-g", "󰅍", "Link copied", l.name])
  }

  onOpenedChanged: if (opened) { query = ""; cursor = 0; search.text = ""; search.forceActiveFocus() }
  onQueryChanged: cursor = 0

  FileView {
    path: root.configPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.parse(text())
    onLoadFailed: root.error = "No config yet: " + root.configPath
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
          else if (e.key === Qt.Key_Tab) { root.switchPanel(e.modifiers & Qt.ShiftModifier ? -1 : 1); e.accepted = true }
        }
      }

      Text {
        visible: root.error !== ""
        width: parent.width
        wrapMode: Text.Wrap
        text: root.error
        color: Commons.Color.accent
        font.family: root.font
        font.pixelSize: Style.font.bodySmall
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
                      width: parent.width
                      text: row.modelData.link.name
                      color: root.fg
                      font.family: root.font
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      elide: Text.ElideRight
                    }
                    Text {
                      width: parent.width
                      text: row.modelData.link.url.replace(/^https?:\/\//, "")
                      color: Qt.darker(root.fg, 1.7)
                      font.family: root.font
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideMiddle
                    }
                  }
                  Text {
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

      Button {
        width: parent.width
        text: "Edit links"
        iconText: "󰏫"
        fontSize: Style.font.bodySmall
        foreground: root.fg
        fontFamily: root.font
        bordered: true
        tooltipText: root.configPath
        onClicked: { Quickshell.execDetached(["omarchy-launch-editor", root.configPath]); root.close() }
      }
    }
  }
}
