import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct TimeWheelSelectionStyleTests {
    static func main() {
        let styles = TimeWheelSelectionStyle.styles(for: [8, 9, 10, 11, 12], selectedTag: 10)

        assertCondition(styles[10]?.isSelected == true, "selected item should be marked selected")
        assertCondition(styles[10]?.alpha == 1.0, "selected item should use full opacity")
        assertCondition(styles[9]?.alpha == styles[11]?.alpha, "adjacent items should have matching opacity")
        assertCondition((styles[9]?.alpha ?? 0) < 1.0, "adjacent items should be visually weaker than selected")
        assertCondition((styles[8]?.alpha ?? 1) < (styles[9]?.alpha ?? 0), "farther items should be weaker than adjacent items")

        assertCondition(
            TimeWheelScrollPosition.targetOriginY(itemCenterY: 242, visibleHeight: 186, maxOriginY: 856) == 149,
            "target origin should place the item center on the visible center line"
        )
        assertCondition(
            TimeWheelScrollPosition.targetOriginY(itemCenterY: 20, visibleHeight: 186, maxOriginY: 856) == 0,
            "target origin should clamp near the top edge"
        )
        assertCondition(
            TimeWheelScrollPosition.targetOriginY(itemCenterY: 980, visibleHeight: 186, maxOriginY: 856) == 856,
            "target origin should clamp near the bottom edge"
        )

        assertCondition(
            TimeWheelDragPosition.nextOriginY(
                currentOriginY: 120,
                dragDeltaY: 30,
                maxOriginY: 856,
                usesNaturalScrollDirection: true
            ) == 90,
            "natural scrolling should move visible content with the pointer"
        )
        assertCondition(
            TimeWheelDragPosition.nextOriginY(
                currentOriginY: 120,
                dragDeltaY: -30,
                maxOriginY: 856,
                usesNaturalScrollDirection: true
            ) == 150,
            "natural scrolling should move visible content with the pointer when dragging downward"
        )
        assertCondition(
            TimeWheelDragPosition.nextOriginY(
                currentOriginY: 120,
                dragDeltaY: 30,
                maxOriginY: 856,
                usesNaturalScrollDirection: false
            ) == 150,
            "traditional scrolling should invert upward drag direction"
        )
        assertCondition(
            TimeWheelDragPosition.nextOriginY(
                currentOriginY: 120,
                dragDeltaY: -30,
                maxOriginY: 856,
                usesNaturalScrollDirection: false
            ) == 90,
            "traditional scrolling should invert downward drag direction"
        )
        assertCondition(
            TimeWheelDragPosition.nextOriginY(
                currentOriginY: 10,
                dragDeltaY: 30,
                maxOriginY: 856,
                usesNaturalScrollDirection: true
            ) == 0,
            "dragging should clamp at the top"
        )
        assertCondition(
            TimeWheelDragPosition.nextOriginY(
                currentOriginY: 840,
                dragDeltaY: -30,
                maxOriginY: 856,
                usesNaturalScrollDirection: true
            ) == 856,
            "dragging should clamp at the bottom"
        )

        print("TimeWheelSelectionStyleTests passed")
    }
}
