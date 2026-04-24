//
//  RobotaxiWidgetsBundle.swift
//  RobotaxiWidgetsExtension
//
//  Widget extension bundle for Robotaxi Tracker
//

import WidgetKit
import SwiftUI

@main
struct RobotaxiWidgetsBundle: WidgetBundle {
    var body: some Widget {
        // Home screen widget
        RobotaxiWidget()

        // Lock screen widgets
        RobotaxiLockScreenWidget()
    }
}
