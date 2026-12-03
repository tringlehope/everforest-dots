import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import ".."

Scope {
    id: lockScope

    function lock() {
        if (!sessionLock.locked) {
            sessionLock.locked = true;
        }
    }

    SystemClock {
        id: lockClock
        precision: SystemClock.Minutes
    }

    WlSessionLock {
        id: sessionLock
        locked: false

        surface: WlSessionLockSurface {
            id: lockSurface
            color: Theme.bgFrame

            property string pendingPw: ""
            property bool authError: false
            property bool checking: false

            PamContext {
                id: pam
                config: "system-auth"
                user: Quickshell.env("USER")

                onResponseRequiredChanged: {
                    if (pam.responseRequired && lockSurface.checking) {
                        pam.respond(lockSurface.pendingPw);
                    }
                }

                onCompleted: result => {
                    lockSurface.checking = false;
                    lockSurface.pendingPw = "";
                    if (result === PamResult.Success) {
                        sessionLock.locked = false;
                    } else {
                        lockSurface.authError = true;
                        pwInput.text = "";
                        shakeAnim.start();
                        pwInput.forceActiveFocus();
                    }
                }
            }

            function tryUnlock() {
                if (checking || pam.active) return;
                authError = false;
                pendingPw = pwInput.text;
                checking = true;
                pam.start();
            }

            // Часы и дата над карточкой
            ColumnLayout {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: lockCard.top
                anchors.bottomMargin: 28
                spacing: 4

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatDateTime(lockClock.date, "HH:mm")
                    font.family: Theme.fontFamily
                    font.pixelSize: 56
                    font.weight: Font.Bold
                    color: Theme.fg
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: lockClock.date.toLocaleString(Qt.locale("ru_RU"), "dddd, d MMMM")
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Theme.fgMuted
                }
            }

            // Карточка ввода пароля
            Rectangle {
                id: lockCard
                anchors.centerIn: parent
                width: 340
                height: 256
                radius: Theme.r(22)
                color: Theme.bgSurface
                border.color: lockSurface.authError ? Theme.danger : Theme.accent
                border.width: 3

                scale: 0.90
                Component.onCompleted: {
                    scale = 1.0;
                    pwInput.forceActiveFocus();
                }
                Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
                Behavior on border.color { ColorAnimation { duration: 160 } }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: lockCard; property: "anchors.horizontalCenterOffset"; to: -12; duration: 50 }
                    NumberAnimation { target: lockCard; property: "anchors.horizontalCenterOffset"; to: 12; duration: 50 }
                    NumberAnimation { target: lockCard; property: "anchors.horizontalCenterOffset"; to: -8; duration: 50 }
                    NumberAnimation { target: lockCard; property: "anchors.horizontalCenterOffset"; to: 8; duration: 50 }
                    NumberAnimation { target: lockCard; property: "anchors.horizontalCenterOffset"; to: 0; duration: 50 }
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - 48
                    spacing: 14

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 72; height: 72
                        radius: Theme.r(22)
                        color: Theme.bgPill
                        border.color: Theme.accentWarm
                        border.width: 2
                        Text {
                            anchors.centerIn: parent
                            text: ""
                            font.family: Theme.iconFont
                            font.pixelSize: 28
                            color: Theme.fg
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Quickshell.env("USER")
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: Theme.fg
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 44
                        radius: Theme.r(pwInput.activeFocus ? 12 : 22)
                        color: Theme.bgPill
                        border.color: lockSurface.authError ? Theme.danger : (pwInput.activeFocus ? Theme.accent : Theme.borderSubtle)
                        border.width: 2
                        scale: pwInput.activeFocus ? 1.03 : 1.0

                        Behavior on radius { SpringAnimation { spring: 4.5; damping: 0.26; epsilon: 0.005 } }
                        Behavior on scale { SpringAnimation { spring: 4.5; damping: 0.26; epsilon: 0.005 } }
                        Behavior on border.color { ColorAnimation { duration: 160 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14; anchors.rightMargin: 10
                            spacing: 8

                            TextInput {
                                id: pwInput
                                Layout.fillWidth: true
                                echoMode: TextInput.Password
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                color: Theme.fg
                                selectionColor: Theme.accent
                                enabled: !lockSurface.checking
                                onTextChanged: lockSurface.authError = false
                                Keys.onReturnPressed: lockSurface.tryUnlock()
                                Keys.onEnterPressed: lockSurface.tryUnlock()

                                Text {
                                    visible: !parent.text
                                    text: lockSurface.checking ? "Проверка..." : (lockSurface.authError ? "Неверный пароль" : "Пароль...")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    color: lockSurface.authError ? Theme.danger : Theme.fgMuted
                                }
                            }

                            Rectangle {
                                width: 28; height: 28
                                radius: Theme.r(enterMa.containsMouse ? 8 : 14)
                                color: enterMa.containsMouse ? Theme.accentWarm : Theme.accent
                                Behavior on radius { SpringAnimation { spring: 4.5; damping: 0.26; epsilon: 0.005 } }
                                Behavior on color { ColorAnimation { duration: 140 } }
                                Text {
                                    anchors.centerIn: parent
                                    text: ""
                                    font.family: Theme.iconFont
                                    font.pixelSize: 11
                                    color: Theme.accentOn
                                }
                                MouseArea {
                                    id: enterMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: lockSurface.tryUnlock()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
