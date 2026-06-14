//
//  SpeedLineChartView.swift
//  MoSSyDesk
//
//  독서 속도 그래프(계단형). 넘김마다 점을 찍지 않고, 10분 x단위마다
//  값 하나로 표시한다. y = 시간당 넘김(회/시간) = 그 10분 넘김 수 × 6.
//  ("회/분"은 0.x라 비직관적 → 관용적인 "시간당 N번"으로 표기)
//   x = 세션 내 누적 독서 시간(분) — 세션 사이 공백 제외, '독서 시간'과 같은 축
//   y = 시간당 넘김(회/시간) = 그 10분 구간 넘김 수 × 6 (눈금·집계 10분 단위)
//
//  ⚠️ "빠르다/느리다"는 책에 따라 다르므로 평가하지 않는다(중립 단색, 사실만).
//     집계는 표시용일 뿐, 기록·정확 독서 시간은 별도(세션 합)로 정확하다.
//
//  DGCharts 없을 때도 컴파일되도록 #if canImport 으로 감싼다.
//

import UIKit

#if canImport(DGCharts)
import DGCharts

final class SpeedLineChartView: UIView {

    private let chart = LineChartView()

    init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup() {
        chart.translatesAutoresizingMaskIntoConstraints = false
        addSubview(chart)
        NSLayoutConstraint.activate([
            chart.topAnchor.constraint(equalTo: topAnchor),
            chart.leadingAnchor.constraint(equalTo: leadingAnchor),
            chart.trailingAnchor.constraint(equalTo: trailingAnchor),
            chart.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        chart.noDataText = "약 10분 이상 읽으면 그래프가 그려집니다"
        chart.legend.enabled = false
        chart.rightAxis.enabled = false
        chart.doubleTapToZoomEnabled = false
        chart.pinchZoomEnabled = false
        chart.scaleXEnabled = false
        chart.scaleYEnabled = false
        chart.highlightPerTapEnabled = false
        chart.minOffset = 12

        chart.leftAxis.axisMinimum = 0
        chart.leftAxis.drawGridLinesEnabled = true
        chart.leftAxis.labelTextColor = .secondaryLabel

        // x축 데이터는 정확한 분 단위지만, 눈금은 10분 간격으로만 표시.
        chart.xAxis.labelPosition = .bottom
        chart.xAxis.drawGridLinesEnabled = false
        chart.xAxis.labelTextColor = .secondaryLabel
        chart.xAxis.granularityEnabled = true
        chart.xAxis.granularity = 10
    }

    /// 속도 점들로 갱신. x 단위는 분(정확값). 점이 늘수록 x축이 자연히 확장된다.
    func update(speed: [(x: Double, y: Double)]) {
        guard !speed.isEmpty else {
            chart.data = nil
            chart.notifyDataSetChanged()
            return
        }
        let set = LineChartDataSet(
            entries: speed.map { ChartDataEntry(x: $0.x, y: $0.y) },
            label: "시간당 넘김(회/시간, 10분 단위)")
        set.setColor(.systemIndigo)
        set.lineWidth = 2
        set.mode = .stepped               // 10분 단위로 값이 일정, 단위마다 변함
        // 10분 칸마다 점(넘김마다가 아님) — 칸 1개여도 보이도록.
        set.drawCirclesEnabled = true
        set.setCircleColor(.systemIndigo)
        set.circleRadius = 3
        set.drawCircleHoleEnabled = false
        set.drawValuesEnabled = false
        set.drawFilledEnabled = false

        chart.data = LineChartData(dataSet: set)
        chart.notifyDataSetChanged()
    }
}

#else

final class SpeedLineChartView: UIView {
    private let info = UILabel()
    init() {
        super.init(frame: .zero)
        info.text = "속도 그래프\n(DGCharts 패키지 필요)"
        info.numberOfLines = 0
        info.textAlignment = .center
        info.textColor = .tertiaryLabel
        info.font = .preferredFont(forTextStyle: .caption2)
        info.translatesAutoresizingMaskIntoConstraints = false
        addSubview(info)
        NSLayoutConstraint.activate([
            info.centerXAnchor.constraint(equalTo: centerXAnchor),
            info.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func update(speed: [(x: Double, y: Double)]) {}
}

#endif
