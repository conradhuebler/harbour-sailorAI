// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Test stub of AgendaModel: the rows are Calendar.mockEvents whose start day lies in
// [startDate, endDate]; role 256 = the event object, 257 = { startTime, endTime }. Emits
// updated() after a date change (as the real model does after loading). Claude Generated
import QtQuick
import org.nemomobile.calendar 1.0

QtObject {
    property var startDate
    property var endDate
    readonly property var rows: _rows(Calendar.mockEvents, startDate, endDate)
    property int count: rows.length
    signal updated()
    onStartDateChanged: Qt.callLater(updated)
    onEndDateChanged: Qt.callLater(updated)

    function _day(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() }
    function _rows(list, a, b) {
        if (!a || !b) return []
        return (list || []).filter(function(e) {
            var d = _day(e.startTime)
            return d >= _day(a) && d <= _day(b)
        })
    }
    function get(i, role) {
        var e = rows[i]
        if (!e) return null
        return role === 256 ? e : { startTime: e.startTime, endTime: e.endTime }
    }
}
