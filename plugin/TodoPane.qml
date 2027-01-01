import QtQuick
import qs.Commons
import "Util.js" as DateUtil

Item {
  id: root

  property var store: null
  property var viewState: null
  property string dateFormat: "yyyy-MM-dd"

  // The task being edited, if any. Held here rather than in its row because
  // rows are rebuilt whenever the lists change (a sync, midnight, switching
  // grouping) and typing would be lost with them.
  property string editingId: ""
  property var draft: null

  readonly property bool byProject: viewState.groupBy === "project"
  readonly property var sections: byProject
    ? DateUtil.groupByProject(store.openTasks)
    : [
      { title: "Today", tasks: store.todayTasks },
      { title: "This Week", tasks: store.thisWeekTasks },
      { title: "This Month", tasks: store.thisMonthTasks },
      { title: "Someday", tasks: store.somedayTasks }
    ]

  implicitHeight: column.implicitHeight

  function startEditing(task) {
    root.draft = {
      text: task.text,
      project: task.project || "",
      due: DateUtil.formatDate(task.dueDate, root.dateFormat),
      field: "text"
    }
    root.editingId = task.id
  }

  function stopEditing() {
    root.editingId = ""
  }

  function saveEdit(values) {
    var id = root.editingId
    root.stopEditing()
    root.store.updateTask(id, values)
  }

  Connections {
    target: root.store
    function onTasksChanged() {
      var id = root.editingId
      if (id && !root.store.openTasks.some(function(t) { return t.id === id })) root.stopEditing()
    }
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(12)

    TaskForm {
      id: addForm
      projects: root.store.projects
      dateFormat: root.dateFormat
      onSubmitted: (values) => {
        // Before startup finishes the store ignores edits; keep what was typed.
        if (!root.store.loaded) return
        root.store.addTask(values.text, values.dueDate, values.project)
        addForm.clear()
      }
    }

    Row {
      spacing: Style.space(10)

      Text {
        text: "Group by:"
        color: Qt.alpha(Color.foreground, 0.6)
        font.pixelSize: Style.font.caption
      }

      Repeater {
        model: [{ key: "due", label: "Due date" }, { key: "project", label: "Project" }]
        delegate: Text {
          required property var modelData
          readonly property bool current: root.viewState.groupBy === modelData.key
          text: modelData.label
          color: current ? Color.accent : Qt.alpha(Color.foreground, 0.6)
          font.pixelSize: Style.font.caption
          font.bold: current
          font.underline: current
          MouseArea {
            anchors.fill: parent
            anchors.margins: -Style.space(4)
            cursorShape: Qt.PointingHandCursor
            onClicked: root.viewState.setGroupBy(modelData.key)
          }
        }
      }
    }

    Repeater {
      model: root.sections
      delegate: TodoSection {
        required property var modelData
        title: modelData.title
        tasks: modelData.tasks
        pane: root
        showProject: !root.byProject
      }
    }

    CompletedSection { tasks: root.store.recentCompletedTasks; store: root.store }
  }
}
