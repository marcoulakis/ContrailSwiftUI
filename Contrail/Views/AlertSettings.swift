//
//  AlertSettings.swift
//  Contrail
//

import SwiftUI
import UserNotifications
import ActivityKit

struct AlertSettingsSection: View {
    @AppStorage(LiveActivities.enabledKey) private var liveActivity = true
    @AppStorage(AlertKind.changes.key) private var changes = true
    @AppStorage(AlertKind.checkIn.key) private var checkIn = true
    @AppStorage(AlertKind.leave.key) private var leave = true
    @AppStorage(AlertKind.boarding.key) private var boarding = true
    @State private var authorized: Bool?

    var body: some View {
        Section {
            Toggle("Live Activity", isOn: $liveActivity)
            Toggle(AlertKind.changes.title, isOn: $changes)
            Toggle(AlertKind.checkIn.title, isOn: $checkIn)
            Toggle(AlertKind.leave.title, isOn: $leave)
            Toggle(AlertKind.boarding.title, isOn: $boarding)
            if authorized == false {
                Button("Turn On Notifications in Settings") {
                    UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                }
            }
        } header: {
            Text("Alerts")
        } footer: {
            Text("The Live Activity appears on the Lock Screen and in the Dynamic Island from 4 hours before departure. Contrail checks for changes whenever iOS lets it refresh in the background, so alerts can arrive a few minutes late.")
        }
        .task {
            let s = await UNUserNotificationCenter.current().notificationSettings()
            if s.authorizationStatus == .notDetermined {
                authorized = await FlightAlerts.requestPermission()
            } else {
                authorized = s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
            }
        }
        .onChange(of: liveActivity) { Task { await LiveActivities.sync([]) } }
    }
}
