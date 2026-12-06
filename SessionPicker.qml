import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The Claude session list (SUPER + ALT + C), in the look of Omarchy's menus.
// bin/agent-sidebar sends the sessions; typing searches their names and
// prompts. "New session" stays on top whatever the search: picked with an
// empty search it's named with the date and time, otherwise with what was
// typed. A question handed off from another session waits under it. Picking
// runs bin/agent-sidebar again (new, new --handoff, open).
//
// Categories are in a column at the left; the one chosen there is what's listed
// and where a new session goes. They're made, renamed and deleted in place.
// Changes show here at once and are saved by bin/agent-sidebar (category).
Scope {
  id: root

  property bool open: false
  property string agentClass: ""
  property string script: ""
  property string monitor: ""
  property string handoff: "" // a waiting question's session name
  property var sessions: [] // [{ id, title, detail, current, time, category }], newest first
  property var categories: [] // [{ id, name }]
  property string filter: ""
  property int index: 0
  property string stamp: "" // the date and time a new session is named with

  readonly property string name: filter.trim().replace(/\s+/g, " ").slice(0, 80)

  // What's listed: "" all sessions, "-" those in no category, or a category's id.
  property string category: ""
  // The arrow keys are in the categories, on this row of them.
  property bool side: false
  property int sideIndex: 0
  // In place in the categories: a new one being named ("add") or the one being
  // renamed (its id), and what's typed; the one asked about before deleting.
  property string editing: ""
  property string draft: ""
  property string note: ""
  property string confirming: ""
  // The session a category is being picked for, and the one being dragged there.
  property var moving: null
  property var dragged: null
  property int dropIndex: -1

  readonly property var sideRows: {
    var rows = [{ key: "", name: "All sessions", icon: "󰕲" }]
    for (var i = 0; i < categories.length; i++)
      rows.push({ key: categories[i].id, name: categories[i].name, icon: "󰉋" })
    if (categories.length > 0) rows.push({ key: "-", name: "No category", icon: "󰉖" })
    return rows
  }

  function isCategory(key) { return key !== "" && key !== "-" }

  function categoryName(id) {
    for (var i = 0; i < categories.length; i++) if (categories[i].id === id) return categories[i].name
    return ""
  }

  // Every word of the search, in any order, in the name or the prompts of the
  // sessions in one category (as `category`).
  function matching(search, key) {
    var words = search.toLowerCase().split(/\s+/).filter(function(w) { return w !== "" })
    return sessions.filter(function(s) {
      if (key === "-" ? s.category !== "" : key !== "" && s.category !== key) return false
      var text = (s.title + " " + s.detail).toLowerCase()
      return words.every(function(w) { return text.indexOf(w) >= 0 })
    })
  }
  readonly property var matches: matching(filter, category)
  readonly property bool handoffShown: handoff !== "" && (filter === ""
    || handoff.toLowerCase().indexOf(filter.toLowerCase().trim()) >= 0)
  // The rows always on top: "New session", then any handed-off question.
  readonly property int pinned: handoffShown ? 1 : 0
  readonly property int count: pinned + matches.length

  function show(payload) {
    var p = JSON.parse(payload)
    agentClass = String(p.class || "")
    script = String(p.script || "")
    monitor = String(p.monitor || "")
    handoff = String(p.handoff || "")
    categories = Array.isArray(p.categories) ? p.categories : []
    sessions = (Array.isArray(p.sessions) ? p.sessions : []).map(function(s) {
      s.category = String(s.category || "")
      return s
    })
    category = ""
    // The cursor starts in the categories, on All sessions; with a question
    // waiting to be handed off, it starts on that instead.
    side = handoff === ""
    sideIndex = 0
    stopAsking()
    moving = null
    dragged = null
    dropIndex = -1
    stamp = Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm")
    filter = ""
    index = handoff !== "" ? 0 : -1
    open = true
    keys.forceActiveFocus()
  }

  // Typing: the best match, or "New session" when nothing matches. Cleared:
  // "New session" (or the waiting question), as the key always started one.
  // (Worked out afresh: the bindings above may not have caught up yet.)
  onFilterChanged: resetIndex()
  onCategoryChanged: resetIndex()
  // Nothing chosen (-1) means the search line: Enter starts a new session
  // there. A waiting question is chosen instead until something is typed.
  function resetIndex() {
    index = handoffShown && filter === "" ? 0 : -1
  }

  function move(step) {
    index = Math.max(-1, Math.min(count - 1, index + step))
  }

  function run(args) {
    Quickshell.execDetached(["env", "AGENT_SIDEBAR_CLASS=" + agentClass, script].concat(args))
  }

  // A new session when the search line is chosen (or fresh: Ctrl + Enter),
  // named with what was typed, or the date and time.
  function commit(fresh) {
    if (!open) return
    open = false
    var args = isCategory(category) ? ["new", "--category", category] : ["new"]
    if (fresh || index < 0 || count === 0) {
      run(name === "" ? args : args.concat(["--", name]))
    } else if (index === 0 && handoffShown) {
      run(args.concat(["--handoff"]))
    } else {
      var s = matches[index - pinned]
      if (s) run(["open", s.id, s.title])
    }
  }

  function cancel() {
    open = false
  }

  // ---------------------------------------------------------- categories

  function sideRowOf(key) {
    for (var i = 0; i < sideRows.length; i++) if (sideRows[i].key === key) return i
    return 0
  }

  function stopAsking() {
    editing = ""
    draft = ""
    note = ""
    confirming = ""
  }

  // Leaves naming, deleting and moving as they were, back in the sessions.
  function leaveSide() {
    stopAsking()
    moving = null
    side = false
  }

  // Up and down the categories. The list follows, except while picking one for
  // a session: that can go anywhere but to "All sessions".
  function moveSide(step) {
    var first = moving ? 1 : 0
    sideIndex = Math.max(first, Math.min(sideRows.length - 1, sideIndex + step))
    if (!moving) category = sideRows[sideIndex].key
  }

  // Enter on, or a click on, a row of the categories.
  function pickSide(i) {
    var row = sideRows[i]
    if (!row) return
    stopAsking()
    if (moving) {
      if (row.key === "") return
      fileSession(moving, row.key === "-" ? "" : row.key)
      leaveSide()
    } else {
      category = row.key
      side = false
    }
  }

  function startEditing(what) {
    stopAsking()
    side = true
    if (what !== "add") sideIndex = sideRowOf(what)
    draft = what === "add" ? "" : categoryName(what)
    editing = what
  }

  function commitEditing() {
    var typed = draft.trim().replace(/\s+/g, " ").slice(0, 40)
    if (typed === "") return
    var same = categories.filter(function(c) { return c.name.toLowerCase() === typed.toLowerCase() && c.id !== editing })[0]
    if (same && editing !== "add") {
      note = "There's already a \"" + same.name + "\""
      return
    }
    var id = editing === "add" ? (same ? same.id : "c" + Date.now().toString(36)) : editing
    if (!same && typed !== categoryName(id)) {
      categories = editing === "add" ? categories.concat([{ id: id, name: typed }])
        : categories.map(function(c) { return c.id === id ? { id: id, name: typed } : c })
      run(["category", "name", id, typed])
    }
    // A new one is for the session being moved, or else to start one in.
    if (moving) fileSession(moving, id)
    else category = id
    leaveSide()
  }

  function askDelete(id) {
    stopAsking()
    side = true
    sideIndex = sideRowOf(id)
    confirming = id
  }

  function deleteCategory() {
    var id = confirming
    stopAsking()
    if (category === id) category = ""
    sessions = sessions.map(function(s) { return s.category === id ? Object.assign({}, s, { category: "" }) : s })
    categories = categories.filter(function(c) { return c.id !== id })
    sideIndex = sideRowOf(category)
    run(["category", "delete", id])
  }

  function startMoving(s) {
    if (!s) return
    stopAsking()
    moving = s
    side = true
    sideIndex = s.category !== "" ? sideRowOf(s.category) : 1
  }

  function fileSession(s, id) {
    if (s.category === id) return
    sessions = sessions.map(function(o) { return o.id === s.id ? Object.assign({}, o, { category: id }) : o })
    index = Math.max(-1, Math.min(index, pinned + matching(filter, category).length - 1))
    run(["category", "file", s.id].concat(id === "" ? [] : [id]))
  }

  // A session dropped on row i of the categories.
  // i is -2 for the New button at the head of the column: a new one for it.
  function drop(s, i) {
    if (i === -2) {
      startMoving(s)
      startEditing("add")
      return
    }
    var row = sideRows[i]
    if (!row || row.key === "") return
    {
      fileSession(s, row.key === "-" ? "" : row.key)
    }
  }

  // ---------------------------------------------------------------- keys

  // The text after a key typed into it, or null if the key isn't for text.
  function typed(value, key, modifiers, text) {
    if (key === Qt.Key_Backspace)
      return (modifiers & Qt.ControlModifier) ? value.replace(/\S*\s*$/, "") : value.slice(0, -1)
    if (key === Qt.Key_U && (modifiers & Qt.ControlModifier)) return ""
    if (text && text.length === 1 && text.charCodeAt(0) >= 32 && text.charCodeAt(0) !== 127
        && (modifiers === Qt.NoModifier || modifiers === Qt.ShiftModifier)) return value + text
    return null
  }

  // True if the key was used.
  function press(key, modifiers, text) {
    var enter = key === Qt.Key_Return || key === Qt.Key_Enter
    var step = key === Qt.Key_Up || key === Qt.Key_Backtab ? -1 : key === Qt.Key_Down || key === Qt.Key_Tab ? 1 : 0
    var after

    if (confirming !== "") {
      if (enter) deleteCategory()
      else if (key === Qt.Key_Escape) stopAsking()
      return true
    }
    if (editing !== "") {
      if (enter) commitEditing()
      else if (key === Qt.Key_Escape) stopAsking()
      else if ((after = typed(draft, key, modifiers, text)) !== null) {
        draft = after.slice(0, 40)
        note = ""
      }
      return true
    }
    if (key === Qt.Key_N && (modifiers & Qt.ControlModifier)) {
      startEditing("add")
      return true
    }
    if (enter && (modifiers & Qt.ControlModifier) && !moving) {
      commit(true)
      return true
    }
    if (moving) {
      if (enter) pickSide(sideIndex)
      else if (key === Qt.Key_Escape) leaveSide()
      else if (step !== 0) moveSide(step)
      return true
    }
    if (side) {
      var row = sideRows[sideIndex]
      if (key === Qt.Key_Escape) cancel()
      else if (key === Qt.Key_Right) side = false
      else if (enter) pickSide(sideIndex)
      else if (step !== 0) moveSide(step)
      else if (key === Qt.Key_F2 && isCategory(row.key)) startEditing(row.key)
      else if (key === Qt.Key_Delete && isCategory(row.key)) askDelete(row.key)
      else if ((after = typed(filter, key, modifiers, text)) !== null) {
        side = false
        filter = after
      } else return false
      return true
    }

    if (key === Qt.Key_Escape) {
      if (filter) filter = ""
      else cancel()
    } else if (enter) commit()
    else if (step !== 0) move(step)
    else if (key === Qt.Key_PageUp) move(-8)
    else if (key === Qt.Key_PageDown) move(8)
    else if (key === Qt.Key_Left) {
      sideIndex = sideRowOf(category)
      side = true
    } else if (key === Qt.Key_M && (modifiers & Qt.ControlModifier)) startMoving(matches[index - pinned])
    else if ((after = typed(filter, key, modifiers, text)) !== null) filter = after
    else return false
    return true
  }

  // What the keys do right now, at the foot of the list.
  readonly property string hint: {
    if (note !== "") return note
    if (confirming !== "") {
      var n = matching("", confirming).length
      return "Delete \"" + categoryName(confirming) + "\"? "
        + (n === 0 ? "" : n === 1 ? "Its session stays, in no category. " : "Its " + n + " sessions stay, in no category. ")
        + "Enter deletes, Esc keeps it"
    }
    if (editing !== "") return "Type a name · Enter saves · Esc cancels"
    if (moving) return "Move \"" + (moving.title.length > 40 ? moving.title.slice(0, 39) + "…" : moving.title) + "\" to… ↑ ↓ choose · Enter moves · Esc cancels"
    if (side) return isCategory((sideRows[sideIndex] || { key: "" }).key)
      ? "→ sessions · F2 renames · Delete deletes · Ctrl + N new category" : "→ sessions · ↑ ↓ choose · Ctrl + N new category"
    if (index < 0) return "Enter starts a new session " + (name === "" ? "named " + stamp : "\"" + name + "\"")
      + (count > 0 ? " · ↓ the sessions" : "") + " · ← categories"
    return index >= pinned ? "← categories · ↑ new session · Ctrl + M or drag: move to a category"
      : "← categories · ↑ new session"
  }

  IpcHandler {
    target: "agent-sidebar-sessions"
    function open(payload: string): string { root.show(payload); return "ok" }
    // The same from a file, for lists too long for a command's argument.
    function load(path: string): string {
      payloadFile.path = path
      payloadFile.reload()
      payloadFile.waitForJob()
      root.show(payloadFile.text())
      return "ok"
    }
    function state(): string { return (root.open ? "open " : "closed ") + root.index + " " + root.count + " " + root.filter }
    // For tests: type, press Enter, or close.
    function type(text: string): string { root.filter = text; return "ok" }
    function pick(): string { root.commit(); return "ok" }
    function close(): string { root.cancel(); return "ok" }
    function rows(): string {
      var out = [root.name === "" ? "New session" : "New session: " + root.name]
      if (root.handoffShown) out.push("handoff: " + root.handoff)
      return out.concat(root.matches.map(function(s) { return s.title })).join("\n")
    }
  }

  FileView {
    id: payloadFile
    blockLoading: true
  }

  PanelWindow {
    id: panel

    screen: {
      var screens = Quickshell.screens
      for (var i = 0; i < screens.length; i++) {
        if (screens[i].name === root.monitor) return screens[i]
      }
      return screens.length > 0 ? screens[0] : null
    }
    visible: root.open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-agent-sidebar-sessions"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property int rowHeight: Math.max(Style.space(58), Style.font.body + Style.font.caption + Style.spacing.rowPaddingX * 2)
    readonly property int headerHeight: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)
    readonly property int padding: Style.spacing.panelPadding
    readonly property int spacing: Style.spacing.md
    readonly property int maxHeight: Math.min(Style.space(640), height - Style.gapsOut * 2)
    readonly property int hintHeight: Style.font.bodySmall + Style.spacing.controlPaddingY * 2
    readonly property int chrome: padding * 2 + headerHeight + hintHeight + spacing * 2
    readonly property int sideWidth: Math.min(Style.space(230), Math.round(card.width * 0.34))
    readonly property int sideRowHeight: Math.max(Style.space(38), Style.font.body + Style.spacing.rowPaddingX * 2)
    // Room for every session and category, whatever's chosen or searched for,
    // so the card stays the same size.
    readonly property int fullHeight: Math.min(maxHeight, chrome + Math.max(
      (root.sessions.length + (root.handoff !== "" ? 1 : 0)) * rowHeight, root.sideRows.length * sideRowHeight))

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.cancel()
    }

    BorderSurface {
      id: card

      width: Math.min(Style.space(860), panel.width - Style.gapsOut * 2)
      height: panel.fullHeight
      anchors.horizontalCenter: parent.horizontalCenter
      // Where a full card's top would be, whatever its height.
      y: Math.max(Style.gapsOut, Math.round((panel.height - panel.maxHeight) / 2))
      radius: Style.cornerRadius
      // Nearly solid: Omarchy's menus are see-through (the theme's
      // menu.background-alpha), which made the text behind hard to tell apart
      // from the sessions' prompts.
      // As Omarchy's menus: their background, border and its width from
      // shell.toml's [menu] (the Window Style plugin's Menus tab).
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keys
        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
          event.accepted = root.press(event.key, event.modifiers, event.text)
        }
      }

      // The column's head, level with the search: its name and a + button,
      // which becomes the new category's name while it's typed.
      Item {
        id: sideHead
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: panel.padding
        width: panel.sideWidth
        height: panel.headerHeight

        Text {
          visible: root.editing !== "add"
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.right: newCategory.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "Categories"
          color: Commons.Color.menu.text
          opacity: 0.58
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Rectangle {
          id: newCategory
          readonly property bool naming: root.editing === "add"
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: naming ? parent.width : panel.sideRowHeight
          height: panel.sideRowHeight
          radius: Style.cornerRadius
          color: naming ? root.rowColor(true) : "transparent"

          PlusButton {
            visible: !newCategory.naming
            anchors.fill: parent
            held: root.dropIndex === -2
            onClicked: root.startEditing("add")
          }

          Text {
            id: nameIcon
            visible: newCategory.naming
            anchors.left: parent.left
            anchors.leftMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(22)
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: "󰉋"
            color: Commons.Color.menu.selectedText
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.title
          }
          Text {
            visible: newCategory.naming
            anchors.left: nameIcon.right
            anchors.leftMargin: Style.space(8)
            anchors.right: nameButtons.left
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.draft === "" ? "Name it" : root.draft + "▏"
            color: Commons.Color.menu.selectedText
            opacity: root.draft === "" ? 0.58 : 1
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideLeft
          }
          Row {
            id: nameButtons
            visible: newCategory.naming
            anchors.right: parent.right
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            RowButton { icon: "󰄬"; ink: Commons.Color.menu.selectedText; onClicked: root.commitEditing() }
            RowButton { icon: "󰅖"; ink: Commons.Color.menu.selectedText; onClicked: root.stopAsking() }
          }
        }
      }

      ListView {
        id: sideList
        anchors.left: parent.left
        anchors.top: sideHead.bottom
        anchors.topMargin: panel.spacing
        anchors.bottom: hintText.top
        anchors.leftMargin: panel.padding
        anchors.bottomMargin: panel.spacing
        width: panel.sideWidth
        clip: true
        model: root.sideRows
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: root.sideIndex
        highlightMoveDuration: 0
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
        onModelChanged: Qt.callLater(function() { sideList.positionViewAtIndex(root.sideIndex, ListView.Contain) })
        delegate: CategoryRow { width: ListView.view.width }
      }

      Rectangle {
        id: divider
        anchors.left: sideList.right
        anchors.leftMargin: panel.padding / 2
        anchors.top: sideHead.top
        anchors.bottom: sideList.bottom
        width: 1
        color: Commons.Color.menu.text
        opacity: 0.14
      }

      Column {
        anchors.left: divider.right
        anchors.leftMargin: panel.padding / 2
        anchors.right: parent.right
        anchors.rightMargin: panel.padding
        anchors.top: sideHead.top
        anchors.bottom: sideList.bottom
        spacing: panel.spacing

        // The sessions' head: the search, which is also the new session. Chosen
        // (lit like a row) until Down picks a session; Enter then starts one
        // named with what's typed. A click on it does the same.
        Rectangle {
          id: searchLine
          readonly property bool chosen: root.index < 0
          readonly property color ink: chosen ? Commons.Color.menu.selectedText : Commons.Color.menu.text
          width: parent.width
          height: panel.headerHeight
          radius: Style.cornerRadius
          color: chosen ? root.rowColor(!root.side) : "transparent"

          MouseArea {
            anchors.fill: parent
            onClicked: { root.index = -1; root.commit() }
          }

          Text {
            anchors.left: parent.left
            anchors.right: newLabel.left
            anchors.rightMargin: Style.space(6)
            height: parent.height
            leftPadding: Style.space(8)
            verticalAlignment: Text.AlignVCenter
            textFormat: Text.PlainText
            text: root.filter || (root.isCategory(root.category) ? "Search " + root.categoryName(root.category) + ", or name a new session…" : "Search, or name a new session…")
            color: searchLine.ink
            opacity: root.filter ? 1 : 0.58
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.heading
            elide: root.filter ? Text.ElideLeft : Text.ElideRight
          }

          Text {
            id: newLabel
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            visible: searchLine.chosen
            textFormat: Text.PlainText
            text: "↵ new session"
            color: searchLine.ink
            opacity: 0.58
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.bodySmall
          }
        }

        Column {
          width: parent.width

          SessionRow {
            visible: root.handoffShown
            rowIndex: 0
            icon: "󰁔"
            label: "Start \"" + root.handoff + "\" with your question"
            detail: (root.isCategory(root.category) ? "In " + root.categoryName(root.category) + ". " : "")
              + "A question handed off from another session"
          }

          ListView {
            id: list
            width: parent.width
            height: card.height - panel.chrome - root.pinned * panel.rowHeight
            clip: true
            model: root.matches
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: root.index - root.pinned
            highlightMoveDuration: 0
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            // Moving a session to a category remakes the list: stay at the row.
            onModelChanged: Qt.callLater(function() {
              if (root.index >= root.pinned) list.positionViewAtIndex(root.index - root.pinned, ListView.Contain)
            })

            delegate: SessionRow {
              required property var modelData
              required property int index
              width: ListView.view.width
              session: modelData
              rowIndex: index + root.pinned
              icon: "󰍩"
              label: modelData.title
              detail: modelData.detail
              when: (modelData.current ? "current · " : "")
                + (root.category === "" && modelData.category !== "" ? root.brief(root.categoryName(modelData.category)) + " · " : "")
                + root.ago(modelData.time)
            }
          }
        }
      }

      Text {
        id: hintText
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: panel.padding
        height: panel.hintHeight
        leftPadding: Style.space(8)
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        text: root.hint
        color: root.confirming !== "" || root.note !== "" ? Commons.Color.urgent : Commons.Color.menu.text
        opacity: root.confirming !== "" || root.note !== "" ? 1 : 0.58
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
      }

      // The session being dragged, by the pointer.
      Rectangle {
        id: ghost
        visible: root.dragged !== null
        width: Math.min(ghostText.implicitWidth, Style.space(260)) + Style.space(20)
        height: ghostText.implicitHeight + Style.space(12)
        radius: Style.cornerRadius
        color: Commons.Color.menu.background
        border.width: 1
        border.color: Commons.Color.menu.selectedText

        Text {
          id: ghostText
          anchors.fill: parent
          anchors.leftMargin: Style.space(10)
          anchors.rightMargin: Style.space(10)
          verticalAlignment: Text.AlignVCenter
          textFormat: Text.PlainText
          text: root.dragged ? root.dragged.title : ""
          color: Commons.Color.menu.text
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }
      }
    }
  }

  function brief(text) {
    return text.length > 20 ? text.slice(0, 19) + "…" : text
  }

  // When a session last changed, as "5 min ago", "yesterday", "3 weeks ago".
  function ago(seconds) {
    if (!seconds) return ""
    var then = new Date(seconds * 1000), now = new Date()
    var s = Math.max(0, (now - then) / 1000)
    if (s < 60) return "just now"
    if (s < 3600) return Math.floor(s / 60) + " min ago"
    var days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate())
      - new Date(then.getFullYear(), then.getMonth(), then.getDate())) / 86400000)
    if (days === 0) { var h = Math.floor(s / 3600); return h + (h === 1 ? " hour ago" : " hours ago") }
    if (days === 1) return "yesterday"
    if (days < 7) return days + " days ago"
    if (days < 31) { var w = Math.floor(days / 7); return w + (w === 1 ? " week ago" : " weeks ago") }
    if (days < 365) { var m = Math.floor(days / 30); return m + (m === 1 ? " month ago" : " months ago") }
    var y = Math.floor(days / 365); return y + (y === 1 ? " year ago" : " years ago")
  }

  // The chosen or highlighted row's colour: full where the arrow keys are,
  // faint in the other column.
  function rowColor(active) {
    var c = Commons.Color.menu.selectedBackground
    return active ? c : Qt.rgba(c.r, c.g, c.b, c.a * 0.45)
  }

  component CategoryRow: Rectangle {
    id: cat

    required property var modelData
    required property int index
    readonly property string key: modelData.key
    readonly property bool cursor: root.side && root.sideIndex === index && root.editing !== "add"
    readonly property bool chosen: root.category === key && !root.moving
    readonly property bool dropHere: root.dragged !== null && root.dropIndex === index && key !== ""
    readonly property bool lit: cursor || dropHere
    readonly property bool edited: root.editing !== "" && root.editing === key
    readonly property bool asked: root.confirming !== "" && root.confirming === key
    readonly property bool tools: root.isCategory(key) && !edited && !asked && !root.moving && root.dragged === null
      && root.editing === "" && root.confirming === "" && (hover.hovered || cursor)
    readonly property color ink: asked ? Commons.Color.urgent : lit || chosen ? Commons.Color.menu.selectedText : Commons.Color.menu.text

    height: panel.sideRowHeight
    radius: Style.cornerRadius
    color: lit ? root.rowColor(true) : chosen ? root.rowColor(false) : "transparent"
    // "All sessions" isn't somewhere a session can be moved to.
    opacity: (root.moving || root.dragged !== null) && key === "" ? 0.35 : 1

    HoverHandler { id: hover }

    MouseArea {
      anchors.fill: parent
      onClicked: if (!cat.edited && !cat.asked) root.pickSide(cat.index)
    }

    Text {
      id: catIcon
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(22)
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
      text: cat.modelData.icon
      color: cat.ink
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.title
    }

    Text {
      anchors.left: catIcon.right
      anchors.leftMargin: Style.space(8)
      anchors.right: catEnd.left
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: cat.edited ? root.draft + "▏" : cat.asked ? "Delete?" : cat.modelData.name
      color: cat.ink
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.body
      elide: cat.edited ? Text.ElideLeft : Text.ElideRight
    }

    Row {
      id: catEnd
      anchors.right: parent.right
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter

      RowButton {
        visible: cat.tools
        icon: "󰏫"
        ink: cat.ink
        onClicked: root.startEditing(cat.key)
      }
      RowButton {
        visible: cat.tools
        icon: "󰆴"
        ink: cat.ink
        onClicked: root.askDelete(cat.key)
      }
      RowButton {
        visible: cat.asked || cat.edited
        icon: "󰄬"
        ink: cat.ink
        onClicked: cat.asked ? root.deleteCategory() : root.commitEditing()
      }
      RowButton {
        visible: cat.asked || cat.edited
        icon: "󰅖"
        ink: cat.ink
        onClicked: root.stopAsking()
      }
      // How many sessions it has, of those the search finds.
      Text {
        visible: !cat.tools && !cat.asked && !cat.edited
        textFormat: Text.PlainText
        text: root.matching(root.filter, cat.key).length
        color: cat.ink
        opacity: 0.58
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  // A + at the head of a column: flat, lit like a row under the pointer.
  component PlusButton: Rectangle {
    id: plus
    property bool held: false
    readonly property bool lit: held || plusMouse.containsMouse
    signal clicked()

    radius: Style.cornerRadius
    color: lit ? root.rowColor(true) : "transparent"

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: "󰐕"
      color: plus.lit ? Commons.Color.menu.selectedText : Commons.Color.menu.text
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.title
    }

    MouseArea {
      id: plusMouse
      anchors.fill: parent
      hoverEnabled: true
      onClicked: plus.clicked()
    }
  }

  component RowButton: Text {
    id: button
    property string icon: ""
    property color ink
    signal clicked()

    width: Style.space(24)
    height: Style.space(24)
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    text: icon
    color: ink
    opacity: buttonMouse.containsMouse ? 1 : 0.58
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.body

    MouseArea {
      id: buttonMouse
      anchors.fill: parent
      hoverEnabled: true
      onClicked: button.clicked()
    }
  }

  component SessionRow: Rectangle {
    id: row

    // The session, for one that can be moved to a category.
    property var session: null

    property int rowIndex: 0
    property string icon: ""
    property string label: ""
    property string detail: ""
    property string trailing: ""
    // At the right of the title line.
    property string when: ""
    readonly property bool marked: rowIndex === root.index
    readonly property bool current: marked && !root.side

    width: parent ? parent.width : 0
    height: visible ? panel.rowHeight : 0
    radius: Style.cornerRadius
    color: marked ? root.rowColor(current) : "transparent"

    Text {
      id: glyph
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(36)
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
      text: row.icon
      color: row.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.iconLarge
    }

    Column {
      anchors.left: glyph.right
      anchors.leftMargin: Style.space(6)
      anchors.right: tail.left
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(3)

      Item {
        width: parent.width
        height: titleText.implicitHeight

        Text {
          id: titleText
          anchors.left: parent.left
          anchors.right: whenText.left
          anchors.rightMargin: whenText.text !== "" ? Style.space(10) : 0
          textFormat: Text.PlainText
          text: row.label
          color: row.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.heading
          font.weight: Font.Medium
          elide: Text.ElideRight
        }

        Text {
          id: whenText
          anchors.right: parent.right
          anchors.baseline: titleText.baseline
          textFormat: Text.PlainText
          text: row.when
          color: row.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
          opacity: 0.58
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.bodySmall
        }
      }

      Text {
        width: parent.width
        visible: text !== ""
        textFormat: Text.PlainText
        text: row.detail
        color: row.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
        opacity: 0.52
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
      }
    }

    Text {
      id: tail
      anchors.right: parent.right
      anchors.rightMargin: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: row.trailing
      color: row.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
      opacity: 0.58
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.bodySmall
    }

    // Left: picks it; held and dragged: to a category. Right: pick a category.
    MouseArea {
      id: rowMouse
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      preventStealing: true // a drag moves the session, not the list

      property point from
      property bool wasDragged: false

      onPressed: function(mouse) {
        from = Qt.point(mouse.x, mouse.y)
        wasDragged = false
      }
      onPositionChanged: function(mouse) {
        if (!row.session || !(mouse.buttons & Qt.LeftButton)) return
        if (!wasDragged) {
          if (Math.abs(mouse.x - from.x) + Math.abs(mouse.y - from.y) < Style.space(12)) return
          wasDragged = true
          root.leaveSide()
          root.index = row.rowIndex
          root.dragged = row.session
        }
        var at = rowMouse.mapToItem(card, mouse.x, mouse.y)
        ghost.x = at.x + Style.space(10)
        ghost.y = at.y + Style.space(10)
        var over = rowMouse.mapToItem(sideList, mouse.x, mouse.y)
        var head = rowMouse.mapToItem(newCategory, mouse.x, mouse.y)
        root.dropIndex = newCategory.contains(head) ? -2
          : sideList.contains(over) ? sideList.indexAt(over.x, over.y + sideList.contentY) : -1
      }
      onReleased: {
        if (!wasDragged) return
        var s = root.dragged, i = root.dropIndex
        root.dragged = null
        root.dropIndex = -1
        // Later: it remakes the rows, this one too.
        if (s && (i >= 0 || i === -2)) Qt.callLater(function() { root.drop(s, i) })
      }
      onCanceled: {
        root.dragged = null
        root.dropIndex = -1
      }
      onClicked: function(mouse) {
        if (wasDragged) return
        // A click away from naming, deleting or moving only leaves that.
        var busy = root.editing !== "" || root.confirming !== "" || root.moving !== null
        root.leaveSide()
        if (busy) return
        root.index = row.rowIndex
        if (mouse.button === Qt.RightButton) root.startMoving(row.session)
        else root.commit()
      }
    }
  }
}
