/*
    Copyright (C) 2018 Michał Szczepaniak

    This file is part of Musikilo.

    Morsender is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    Morsender is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with Morsender.  If not, see <http://www.gnu.org/licenses/>.
*/
// Vendored from harbour-tidalplayer (originally Musikilo by Michał Szczepaniak).
// Dead code from the original dropped: the busyIndicator Loader and the unused
// visibleHeight property. The header's own SilicaFlickable stays interactive: false so it
// cannot steal horizontal drags from the SlideshowView it drives.
import QtQuick 2.1
import Sailfish.Silica 1.0

Item {
    id: tabPageHeader

    property SlideshowView listView: null
    property variant iconArray: []
    property variant textArray: []
    property bool indicatorOnTop: true
    // Claude Generated: landscape (set by the host page from its isLandscape): icon and label side
    // by side in a lower strip, so the tabs do not eat the little height there is.
    property bool compact: false

    height: compact ? Theme.itemSizeSmall : Theme.itemSizeLarge

    SilicaFlickable {
        id: flickable
        interactive: false
        anchors.fill: parent
        contentHeight: parent.height
        Row {
            anchors {
                top: indicatorOnTop ? currentSectionIndicator.bottom : parent.top
                bottom: indicatorOnTop ? parent.bottom : currentSectionIndicator.top
                left: parent.left
                right: parent.right
            }

            Repeater {
                id: sectionRepeater
                model: iconArray.length
                delegate: BackgroundItem {
                    width: tabPageHeader.width / sectionRepeater.count
                    height: tabPageHeader.height
                    // The label gets the tab's width (minus a small margin) and shrinks its font
                    // to fit instead of running into the next tab (four tabs since the To-dos
                    // tab). Before, its width was bound to the column's, i.e. the icon's.
                    // Claude Generated
                    // A Grid: one column (icon above label) or, compact, two (icon beside label)
                    Grid {
                        id: tabContent
                        anchors.centerIn: parent
                        readonly property real available: parent.width - 2 * Theme.paddingSmall
                        columns: tabPageHeader.compact ? 2 : 1
                        spacing: Theme.paddingSmall
                        horizontalItemAlignment: Grid.AlignHCenter
                        verticalItemAlignment: Grid.AlignVCenter
                        Image {
                            id: icon
                            height: Theme.iconSizeSmall * 1.4
                            width: Theme.iconSizeSmall * 1.4
                            source: iconArray[index]
                        }

                        Label {
                            width: tabPageHeader.compact
                                   ? Math.min(implicitWidth, Math.max(0, tabContent.available - icon.width - Theme.paddingSmall))
                                   : tabContent.available
                            horizontalAlignment: Text.AlignHCenter
                            visible: true
                            font.pixelSize: Theme.fontSizeSmall
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: Theme.fontSizeTiny
                            color: (listView.currentIndex
                                    === model.index) ? Theme.highlightColor : Theme.secondaryColor

                            text: (textArray.length >= index) ? textArray[index] : ""
                        }
                    }
                    onClicked: listView.currentIndex = index
                }
            }
        }

        Rectangle {
            id: currentSectionIndicator

            anchors.top: indicatorOnTop ? parent.top : undefined
            anchors.bottom: indicatorOnTop ? undefined : parent.bottom
            color: Theme.highlightColor
            height: Theme.paddingSmall
            width: tabPageHeader.width / sectionRepeater.count
            x: listView.currentIndex * width

            Behavior on x {
                NumberAnimation {
                    duration: 200
                }
            }
        }
    }
}
