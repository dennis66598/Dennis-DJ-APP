import SwiftUI
import DJLightEngineCore

struct DeviceView: View {
    let model: AppModel
    /// 由 RootView 传入的刷新令牌：让视图值随模型变化而不同，触发 SwiftUI 重新求值
    let revision: Int

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("WLED 设备").font(.title2.bold())
                    Text("GLEDOPTO GL-C-016WL-D · ESP32 · WLED · DDP 实时数据（UDP 4048）")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                connectionCard
                HStack(alignment: .top, spacing: 12) {
                    controllerCard
                    discoveryCard
                }
                stripCard
                powerCard
                Spacer(minLength: 0)
            }
            .padding(20)
        }
    }

    // MARK: - 连接

    private var connectionCard: some View {
        Card("控制器地址", systemImage: "network") {
            HStack(spacing: 12) {
                Text("IP / 主机名").foregroundStyle(.secondary)
                TextField("例如 192.168.1.50 或 wled.local", text: model.cfg(\.wledHost))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 260)
                Text("端口").foregroundStyle(.secondary)
                TextField("4048", value: model.cfg(\.wledPort), format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 70)
                Button {
                    model.refreshWLED()
                } label: {
                    Label("验证并读取设备信息", systemImage: "checkmark.shield")
                }
                .buttonStyle(.borderedProminent)
                Button("测试图案") { model.showTestPattern() }
                    .disabled(model.config.wledHost.isEmpty)
                Spacer()
            }
            HStack(spacing: 8) {
                Circle().fill(model.wledOnline ? Color.green : Color.orange).frame(width: 9, height: 9)
                Text(model.wledStatusText).font(.callout)
                if let t = model.lastWLEDRefresh {
                    Text("· 上次检查 \(t.formatted(date: .omitted, time: .standard))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if let err = model.wledLastError, !model.wledOnline {
                Text("排查建议：确认控制器已上电、手机/电脑与控制器在同一 Wi-Fi、路由器未开启 AP 隔离；固件需为 WLED 0.13 以上并启用 DDP（WLED 默认启用 UDP 4048）。错误：\(err)")
                    .font(.caption)
                    .foregroundStyle(Club.ember)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 控制器信息

    private var controllerCard: some View {
        Card("控制器上报信息", systemImage: "cpu") {
            if let s = model.wledSnapshot {
                KeyValueRow(key: "设备名称", value: s.name.isEmpty ? "—" : s.name)
                KeyValueRow(key: "固件版本", value: s.firmware)
                KeyValueRow(key: "架构", value: s.architecture.isEmpty ? "—" : s.architecture)
                KeyValueRow(key: "灯珠数（运行）", value: "\(s.ledCount)")
                KeyValueRow(key: "灯珠数（配置）", value: "\(s.configLedCount)")
                KeyValueRow(key: "灯带类型", value: "\(s.ledTypeName)（ID \(s.ledTypeID)）\(s.ws281xCompatible ? " · 兼容 WS281x" : "")")
                KeyValueRow(key: "数据引脚 GPIO", value: s.gpio >= 0 ? "\(s.gpio)" : "—")
                KeyValueRow(key: "电源估算上限", value: s.maxPowerW > 0 ? String(format: "%.0f W", s.maxPowerW) : "未设置")
                KeyValueRow(key: "每灯估算电流", value: s.ledMilliamps > 0 ? String(format: "%.0f mA", s.ledMilliamps) : "未设置")
                KeyValueRow(key: "Wi-Fi 信号", value: "\(s.wifiRSSI) dBm")
                KeyValueRow(key: "实时数据", value: s.isLive ? "Live（DDP/网络实时驱动）" : "未处于 Live 模式")
            } else {
                Text("尚未读取到控制器信息。填入地址后点击「验证并读取设备信息」。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 发现

    private var discoveryCard: some View {
        Card("局域网发现的 WLED", systemImage: "antenna.radiowaves.left.and.right") {
            if model.discoveredWLED.isEmpty {
                Text("_wled._tcp 暂时没有发现设备。\n请确认控制器已上电并连接到与这台 Mac 相同的局域网；发现后会自动出现在这里。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(model.discoveredWLED) { d in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(d.name).font(.callout.weight(.medium))
                            Text("\(d.host):\(d.port)").font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("使用") { model.useDiscoveredWLED(d) }
                            .controlSize(.small)
                    }
                }
            }
            Divider()
            Text("当前 Mac 的默认音频输出：\(model.defaultOutputName)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(width: 330)
    }

    // MARK: - 灯带

    private var stripCard: some View {
        Card("灯带配置（\(model.config.ledChipset.shortName) · \(String(format: "%.0f", model.config.psuVoltage))V · \(model.config.ledsPerMeter) LED/m · \(model.config.ledColorMode.displayName) / \(model.config.ledColorOrder.displayName)）", systemImage: "lightbulb.led.wide") {
            HStack(alignment: .center, spacing: 16) {
                Text("像素数量").foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
                TextField("", value: model.cfg(\.ledCount), format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 80)
                Stepper("", value: model.cfg(\.ledCount), in: 1...max(model.config.maxSupportedLEDs, 1))
                    .labelsHidden()
                Slider(
                    value: Binding(
                        get: { Double(model.config.ledCount) },
                        set: { model.config.ledCount = Int($0.rounded()) }
                    ),
                    in: 1...Double(max(model.config.maxSupportedLEDs, 1)),
                    step: 1
                )
                .frame(maxWidth: 280)
                Spacer()
                ForEach([("3 米", 180), ("4 米", 240), ("5 米", 300)], id: \.1) { item in
                    Button(item.0) {
                        model.config.ledCount = min(item.1, model.config.maxSupportedLEDs)
                    }
                    .controlSize(.small)
                }
                if model.wledSnapshot != nil {
                    Button("采用控制器像素数") { model.syncLEDCountFromWLED() }
                        .controlSize(.small)
                }
            }
            HStack(spacing: 16) {
                Text("每米灯珠").foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
                TextField("", value: model.cfg(\.ledsPerMeter), format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 80)
                Text("颗/米")
                Text(String(format: "→ 灯带长度 %.2f 米", model.config.stripMeters))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("软件上限（可寻址像素）").foregroundStyle(.secondary)
                TextField("", value: model.cfg(\.maxSupportedLEDs), format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 70)
                Text("像素").foregroundStyle(.secondary)
            }
            Text("LED 数量不会写死为 300：以这里填写的数值为准，并与 WLED 配置的灯珠数保持一致；改动后立即生效，无需重启。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 电源

    private var powerCard: some View {
        let psu = model.config
        let fullWhite = PowerLimiter.fullWhiteAmps(ledCount: psu.ledCount, milliampsPerChannel: psu.milliampsPerChannel)
        let fullWhiteW = fullWhite * psu.psuVoltage
        let budget = psu.powerBudgetAmps
        let overBudget = fullWhite > budget
        return Card("电源与亮度限制（按电源额定功率与电压估算）", systemImage: "bolt.shield") {
            HStack(spacing: 16) {
                labeledNumber("额定功率", value: model.cfg(\.psuRatedWatts), unit: "W", width: 70)
                labeledNumber("额定电流", value: model.cfg(\.psuRatedAmps), unit: "A", width: 70)
                labeledNumber("电压", value: model.cfg(\.psuVoltage), unit: "V", width: 60)
                Spacer()
                labeledNumber("单通道满亮电流", value: model.cfg(\.milliampsPerChannel), unit: "mA", width: 60)
            }
            HStack(spacing: 12) {
                Text("预留余量").foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
                Slider(value: model.cfg(\.psuReservePercent), in: 50...100, step: 1)
                    .frame(maxWidth: 280)
                Text("\(Int(model.config.psuReservePercent))%")
                    .monospacedDigit()
                    .frame(width: 46, alignment: .trailing)
                Text(String(format: "可用预算 %.2f A（约 %.0f W）", budget, budget * psu.psuVoltage))
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 18) {
                    Text(String(format: "全白理论电流：%.2f A / %.0f W（%d 像素 × 3 通道 × %.0f mA）", fullWhite, fullWhiteW, psu.ledCount, psu.milliampsPerChannel))
                    if overBudget {
                        Tag(text: "超出预算", color: .orange)
                    } else {
                        Tag(text: "预算内", color: .green)
                    }
                }
                .font(.callout.monospacedDigit())
                if overBudget {
                    Text(String(format: "引擎会自动把整帧按比例缩放到 %.2f A 以内（缩放系数约 %.2f），避免超过电源额定能力。降低像素数或调低亮度上限也可以回到预算内。", budget, budget / max(fullWhite, 0.001)))
                        .font(.caption)
                        .foregroundStyle(Club.ember)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(String(format: "当前输出：%.2f A / %.1f W，实时缩放 %.2f，%@", model.power.estimatedAmps, model.power.estimatedWatts, model.power.scale, model.power.limited ? "限流生效中" : "未触发限流"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
        }
    }

    private func labeledNumber(_ label: String, value: Binding<Float>, unit: String, width: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(label).font(.callout).foregroundStyle(.secondary)
            TextField("", value: value, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: width)
            Text(unit).font(.callout).foregroundStyle(.secondary)
        }
    }
}