import QtQuick
import QtQuick.Controls
import qs.Commons

// The panel's text input. `invalid` turns the border red.
TextField {
  id: root

  property bool invalid: false

  color: Color.foreground
  placeholderTextColor: Qt.alpha(Color.foreground, 0.5)
  font.pixelSize: Style.font.bodySmall
  leftPadding: Style.space(8)
  rightPadding: Style.space(8)
  topPadding: Style.space(6)
  bottomPadding: Style.space(6)
  background: Rectangle {
    // A subtle lift over the panel's own background (same 0.08
    // foreground-tint the shell itself uses for menu.selectedBackground)
    // rather than Color.background, which would be invisible against
    // the panel behind it.
    color: Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.08)
    radius: Math.max(Style.cornerRadius, Style.space(6))
    border.color: root.invalid ? Color.urgent : (root.activeFocus ? Color.accent : Color.muted)
    border.width: 1
  }
}
