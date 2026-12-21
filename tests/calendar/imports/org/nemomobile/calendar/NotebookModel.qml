// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Test stub of NotebookModel: rows from Calendar.mockNotebooks. Claude Generated
import QtQuick
import org.nemomobile.calendar 1.0

ListModel {
    Component.onCompleted: {
        for (var i = 0; i < Calendar.mockNotebooks.length; i++) append(Calendar.mockNotebooks[i])
    }
}
