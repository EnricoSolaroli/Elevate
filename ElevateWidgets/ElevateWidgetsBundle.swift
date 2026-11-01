import WidgetKit
import SwiftUI

@main
struct ElevateWidgetsBundle: WidgetBundle {
    var body: some Widget {
        ScoresWidget()
        NutritionWidget()
        WorkoutLiveActivity()
    }
}
