import QtQuick
import qs.Commons

Column {
  id: root

  property string title: ""
  property var tasks: []
  property var pane: null
  property bool showProject: false

  width: parent ? parent.width : 0
  spacing: Style.space(4)
  visible: tasks.length > 0

  Text {
    width: parent.width
    text: root.title + " (" + root.tasks.length + ")"
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: Qt.alpha(Color.foreground, 0.6)
    font.pixelSize: Style.font.caption
  }

  Repeater {
    model: root.tasks
    delegate: TaskRow {
      pane: root.pane
      showProject: root.showProject
    }
  }
}
