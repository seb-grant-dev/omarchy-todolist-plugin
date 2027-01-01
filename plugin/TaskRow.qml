import QtQuick
import qs.Commons
import "Util.js" as DateUtil

// One open task: a checkbox, its text (click to edit) and a delete button,
// or the edit form while this is the task being edited.
Item {
  id: root

  required property var modelData
  property var pane: null
  property bool showProject: false

  readonly property var task: modelData
  readonly property bool editing: pane.editingId === task.id
  readonly property string due: DateUtil.formatDate(task.dueDate, pane.dateFormat)

  width: parent ? parent.width : 0
  implicitHeight: editing ? editor.implicitHeight : row.implicitHeight

  Loader {
    id: editor
    width: parent.width
    active: root.editing
    sourceComponent: TaskForm {
      width: root.width
      editing: true
      draft: root.pane.draft
      projects: root.pane.store.projects
      dateFormat: root.pane.dateFormat
      onSubmitted: (values) => root.pane.saveEdit(values)
      onCancelled: root.pane.stopEditing()
    }
  }

  Row {
    id: row
    visible: !root.editing
    width: parent.width
    spacing: Style.space(8)

    Rectangle {
      width: Style.space(16)
      height: Style.space(16)
      radius: Style.space(8)
      color: "transparent"
      border.color: Color.foreground
      border.width: 1

      MouseArea {
        anchors.fill: parent
        onClicked: root.pane.store.completeTask(root.task.id)
      }
    }

    Column {
      width: root.width - Style.space(48)

      Text {
        width: parent.width
        text: root.task.text + (!root.showProject && root.due ? "  ·  " + root.due : "")
        textFormat: Text.PlainText
        color: Color.foreground
        font.pixelSize: Style.font.body
        wrapMode: Text.Wrap
      }

      Text {
        visible: text !== ""
        width: parent.width
        text: root.showProject
          ? [root.task.project, root.due].filter(function(s) { return !!s }).join("  ·  ") : ""
        textFormat: Text.PlainText
        // Not Color.muted: some themes make that too faint to read.
        color: Qt.alpha(Color.foreground, 0.6)
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }

      TapHandler { onTapped: root.pane.startEditing(root.task) }
      HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    Text {
      width: Style.space(16)
      horizontalAlignment: Text.AlignHCenter
      text: "×"
      color: Color.muted
      MouseArea {
        anchors.fill: parent
        onClicked: root.pane.store.removeTask(root.task.id)
      }
    }
  }
}
