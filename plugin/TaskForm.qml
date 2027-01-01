import QtQuick
import qs.Commons
import "Util.js" as DateUtil

// Text, project and due date fields, shared by adding and editing a task.
// `draft` is owned by the caller and updated on every keystroke, so an edit
// in progress survives this form being destroyed and rebuilt.
Column {
  id: root

  property var draft: ({ text: "", project: "", due: "", field: "" })
  property var projects: []
  property string dateFormat: "yyyy-MM-dd"
  property bool editing: false

  signal submitted(var values) // {text, project, dueDate}
  signal cancelled()

  readonly property int maxSuggestions: 6
  property int suggestionIndex: -1
  readonly property var suggestions: projectField.activeFocus
    ? DateUtil.matchProjects(root.projects, projectField.text).slice(0, root.maxSuggestions) : []
  onSuggestionsChanged: root.suggestionIndex = -1

  width: parent ? parent.width : 0
  spacing: Style.space(6)

  function submit() {
    var due = DateUtil.parseTypedDate(dueField.text, root.dateFormat)
    dueField.invalid = !due.ok
    textField.invalid = !textField.text.trim()
    if (dueField.invalid || textField.invalid) return
    root.submitted({ text: textField.text, project: projectField.text, dueDate: due.iso })
  }

  function clear() {
    textField.text = ""
    projectField.text = ""
    dueField.text = ""
    textField.invalid = false
    dueField.invalid = false
  }

  function pickSuggestion(name) {
    projectField.text = name
    dueField.forceActiveFocus()
  }

  Component.onCompleted: {
    textField.text = root.draft.text
    projectField.text = root.draft.project
    dueField.text = root.draft.due
    if (!root.editing) return
    var field = root.draft.field === "project" ? projectField
      : root.draft.field === "due" ? dueField : textField
    field.forceActiveFocus()
    field.cursorPosition = field.text.length
  }

  Keys.onEscapePressed: (event) => {
    if (root.editing) root.cancelled()
    else event.accepted = false
  }

  PillField {
    id: textField
    width: parent.width
    placeholderText: root.editing ? "Task" : "Add a task…"
    onTextEdited: { root.draft.text = text; invalid = false }
    onActiveFocusChanged: if (activeFocus) root.draft.field = "text"
    onAccepted: root.submit()
  }

  Row {
    width: parent.width
    spacing: Style.space(6)

    PillField {
      id: projectField
      width: parent.width - dueField.width - buttons.width - Style.space(12)
      placeholderText: "Project"
      onTextChanged: root.draft.project = text
      onActiveFocusChanged: if (activeFocus) root.draft.field = "project"
      onAccepted: {
        if (root.suggestionIndex >= 0) root.pickSuggestion(root.suggestions[root.suggestionIndex])
        else root.submit()
      }
      Keys.onDownPressed: root.suggestionIndex = Math.min(root.suggestionIndex + 1, root.suggestions.length - 1)
      Keys.onUpPressed: root.suggestionIndex = Math.max(root.suggestionIndex - 1, -1)
    }

    PillField {
      id: dueField
      width: Style.space(96)
      placeholderText: root.dateFormat.toUpperCase()
      onTextEdited: { root.draft.due = text; invalid = false }
      onActiveFocusChanged: if (activeFocus) root.draft.field = "due"
      onAccepted: root.submit()
    }

    Row {
      id: buttons
      spacing: Style.space(4)
      anchors.verticalCenter: parent.verticalCenter

      Rectangle {
        width: Style.space(28)
        height: Style.space(28)
        radius: Style.cornerRadius
        color: Color.accent

        Text { anchors.centerIn: parent; text: root.editing ? "✓" : "+"; color: Color.background }
        MouseArea { anchors.fill: parent; onClicked: root.submit() }
      }

      Text {
        visible: root.editing
        width: Style.space(16)
        height: Style.space(28)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: "×"
        color: Color.muted
        MouseArea { anchors.fill: parent; onClicked: root.cancelled() }
      }
    }
  }

  // In words too: a theme's accent and urgent borders can look alike.
  Text {
    visible: dueField.invalid
    width: parent.width
    text: "Not a valid date. Use " + root.dateFormat.toUpperCase() + "."
    color: Color.urgent
    font.pixelSize: Style.font.caption
    wrapMode: Text.Wrap
  }

  Column {
    width: parent.width
    visible: root.suggestions.length > 0

    Repeater {
      model: root.suggestions
      delegate: Rectangle {
        id: suggestion
        required property string modelData
        required property int index
        width: root.width
        height: label.implicitHeight + Style.space(8)
        radius: Style.cornerRadius
        color: index === root.suggestionIndex || hover.hovered
          ? Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.08) : "transparent"

        Text {
          id: label
          anchors.verticalCenter: parent.verticalCenter
          x: Style.space(8)
          width: parent.width - Style.space(16)
          text: suggestion.modelData
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: Color.foreground
          font.pixelSize: Style.font.bodySmall
        }
        HoverHandler { id: hover }
        MouseArea { anchors.fill: parent; onClicked: root.pickSuggestion(suggestion.modelData) }
      }
    }
  }
}
