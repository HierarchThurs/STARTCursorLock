import SwiftUI

/// 限定取值范围的数字输入框，可附带单位和步进按钮。
struct NumberField<Value: BinaryFloatingPoint>: View {
    let title: String
    @Binding var value: Value
    let range: ClosedRange<Value>
    var unit: String?
    /// 为 `nil` 时不显示步进按钮。
    var step: Double?

    var body: some View {
        HStack(spacing: 6) {
            TextField(title, value: clampedValue, format: .number.precision(.fractionLength(0...2)))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.roundedBorder)
                .frame(width: 56)
            if let unit { Text(unit) }
            if let step {
                Stepper(title, value: clampedValue, in: Double(range.lowerBound)...Double(range.upperBound), step: step)
                    .labelsHidden()
            }
        }
    }

    private var clampedValue: Binding<Double> {
        Binding {
            Double(value)
        } set: {
            value = min(max(Value($0), range.lowerBound), range.upperBound)
        }
    }
}
