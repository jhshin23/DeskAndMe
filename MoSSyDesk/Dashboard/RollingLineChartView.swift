//
//  RollingLineChartView.swift
//  MoSSyDesk
//
//  최근 N개 값만 보여주는 실시간 라인 차트.
//  작년 웹 myChart.js(Chart.js, LABEL_SIZE 만큼 push/shift)의 iOS 판.
//
//  DGCharts 패키지가 없을 때도 프로젝트가 컴파일되도록 #if canImport 로 감싸고,
//  없으면 "차트 미사용" 플레이스홀더로 동작한다.
//

import UIKit

#if canImport(DGCharts)
import DGCharts

final class RollingLineChartView: UIView {

    private let chart = LineChartView()
    private let dataLabel: String
    private let lineColor: UIColor
    private let maxPoints: Int

    /// 최근 값 링 버퍼. 매 추가마다 dataSet을 다시 만들어 그린다(30개 안팎이라 충분히 가볍다).
    private var values: [Double] = []

    init(title: String, color: UIColor, maxPoints: Int = 30) {
        self.dataLabel = title
        self.lineColor = color
        self.maxPoints = maxPoints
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

        // 웹 차트처럼 정적인 롤링 윈도(확대/드래그 비활성)
        chart.noDataText = "데이터 대기 중…"
        chart.legend.enabled = false
        chart.rightAxis.enabled = false
        chart.scaleXEnabled = false
        chart.scaleYEnabled = false
        chart.pinchZoomEnabled = false
        chart.doubleTapToZoomEnabled = false
        chart.dragEnabled = false
        chart.highlightPerTapEnabled = false

        chart.xAxis.labelPosition = .bottom
        chart.xAxis.drawGridLinesEnabled = false
        chart.xAxis.drawLabelsEnabled = false
        chart.leftAxis.drawGridLinesEnabled = true
        chart.minOffset = 8
    }

    /// 새 측정값 추가. 오래된 값은 버린다(작년 data.shift()와 동일).
    func append(_ value: Double) {
        values.append(value)
        if values.count > maxPoints {
            values.removeFirst(values.count - maxPoints)
        }

        let entries = values.enumerated().map { ChartDataEntry(x: Double($0.offset), y: $0.element) }
        let set = LineChartDataSet(entries: entries, label: dataLabel)
        set.drawCirclesEnabled = false
        set.drawValuesEnabled = false
        set.lineWidth = 2
        set.mode = .linear
        set.setColor(lineColor)
        set.drawFilledEnabled = false

        chart.data = LineChartData(dataSet: set)
        chart.notifyDataSetChanged()
    }

    func reset() {
        values.removeAll()
        chart.data = nil
        chart.notifyDataSetChanged()
    }
}

#else

// DGCharts 패키지가 아직 없을 때의 플레이스홀더(컴파일 보장용).
final class RollingLineChartView: UIView {
    private let info = UILabel()

    init(title: String, color: UIColor, maxPoints: Int = 30) {
        super.init(frame: .zero)
        info.text = "\(title) 차트\n(DGCharts 패키지 필요)"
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

    func append(_ value: Double) {}
    func reset() {}
}

#endif
