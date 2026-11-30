import BirdcageCore
import Combine
import SwiftUI

@MainActor
final class PopoverViewModel: ObservableObject {
    @Published var newGoalText: String = ""
    @Published var hoveredGoalID: UUID?
}

struct MenuBarPopoverView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var vm: PopoverViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection
            primaryActionSection
            bannersSection
            Divider()
            goalsSection
            Divider()
            statsSection
            Divider()
            footerSection
        }
        .padding(16)
        .frame(width: 348)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 10) {
            Circle()
                .fill(controller.isBlocked ? Color.green : Color.orange)
                .frame(width: 10, height: 10)
                .shadow(color: (controller.isBlocked ? Color.green : Color.orange).opacity(0.6), radius: 4)

            VStack(alignment: .leading, spacing: 1) {
                Text("Birdcage")
                    .font(.system(size: 15, weight: .bold))
                Text(statusSubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(controller.isBlocked ? "CAGED" : "OPEN")
                .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(controller.isBlocked ? Color.green.opacity(0.16) : Color.orange.opacity(0.16))
                )
                .foregroundStyle(controller.isBlocked ? Color.green : Color.orange)
        }
    }

    private var statusSubtitle: String {
        if controller.isBlocked {
            let elapsed = DurationFormatter.short(controller.store.currentSessionDuration(now: controller.now))
            return "X / Twitter blocked · \(elapsed)"
        }
        if let remaining = controller.relockRemainingSeconds, remaining > 0 {
            return "Pass active · auto-relocks in \(DurationFormatter.countdown(remaining))"
        }
        return "X / Twitter is currently unblocked"
    }

    private var primaryActionSection: some View {
        Group {
            if controller.isBlocked {
                Button {
                    controller.onOpenGauntletRequested?()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.open.trianglebadge.exclamationmark")
                        Text("Unblock X (Walk of Shame)...")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .disabled(controller.isBusy)
            } else {
                Button {
                    controller.blockNow()
                } label: {
                    HStack(spacing: 8) {
                        if controller.isBusy {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "lock.fill")
                        }
                        Text(controller.isBusy ? "Locking X..." : "Lock X / Twitter Now")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(controller.isBusy)
            }
        }
    }

    @ViewBuilder
    private var bannersSection: some View {
        if let banner = controller.statusBanner {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: iconName(for: banner.kind))
                    .foregroundStyle(color(for: banner.kind))
                    .font(.system(size: 12))
                    .padding(.top, 1)
                Text(banner.text)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.primary)
                    .lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button {
                    controller.statusBanner = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(9)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(color(for: banner.kind).opacity(0.12))
            )
        }

        if !controller.isHelperInstalled {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.shield")
                        .foregroundStyle(.blue)
                        .font(.system(size: 12))
                    Text("Make blocking instant (1-click)")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                Text("Install the tiny root hosts helper once (1 Touch ID prompt) so locking X never asks for your password again.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Install 1-Click Helper") {
                    controller.installHelper()
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
                .disabled(controller.isBusy)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.blue.opacity(0.08))
            )
        }

        if !controller.automationDeniedBrowsers.isEmpty {
            let names = controller.automationDeniedBrowsers.joined(separator: ", ")
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .font(.system(size: 11.5))
                    .padding(.top, 1)
                Text("Allow Birdcage in System Settings → Privacy & Security → Automation for \(names) to also hijack already-open X tabs.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.yellow.opacity(0.1))
            )
        }
    }

    private var goalsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TODAY'S GOALS")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                Spacer()
                if controller.store.state.goals.contains(where: { $0.done }) {
                    Button("Clear done") {
                        controller.store.clearCompletedGoals()
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 6) {
                TextField("What actually matters today?", text: $vm.newGoalText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5))
                    .onSubmit(submitGoal)

                Button(action: submitGoal) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .disabled(vm.newGoalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if controller.store.state.goals.isEmpty {
                Text("Write down 1–3 goals. They'll stare back at you whenever you reflexively Cmd-Tab to X.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else if controller.store.state.goals.count <= 5 {
                goalsListContent
            } else {
                ScrollView {
                    goalsListContent
                }
                .frame(height: 165)
            }
        }
    }

    private var goalsListContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(controller.store.state.goals) { goal in
                HStack(spacing: 8) {
                    Button {
                        controller.store.toggleGoal(id: goal.id)
                    } label: {
                        Image(systemName: goal.done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(goal.done ? .green : .secondary)
                            .font(.system(size: 14))
                    }
                    .buttonStyle(.plain)

                    Text(goal.text)
                        .font(.system(size: 12.5))
                        .strikethrough(goal.done)
                        .foregroundStyle(goal.done ? .secondary : .primary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if vm.hoveredGoalID == goal.id {
                        Button {
                            controller.store.deleteGoal(id: goal.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 3)
                .padding(.horizontal, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(vm.hoveredGoalID == goal.id ? Color.primary.opacity(0.05) : Color.clear)
                )
                .onHover { hovering in
                    vm.hoveredGoalID = hovering ? goal.id : nil
                }
            }
        }
    }

    private var statsSection: some View {
        let stats = controller.store.todayStats
        let focus = DurationFormatter.short(
            controller.store.snapshot(isBlocked: controller.isBlocked).currentFocusSeconds(now: controller.now)
        )
        return HStack(spacing: 8) {
            statTile(value: focus, label: "Focused")
            statTile(value: "\(stats.peeksBlocked)", label: "Peeks caught")
            statTile(value: "\(stats.unblockAttemptsAbandoned)", label: "Resisted")
        }
    }

    private func statTile(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.045))
        )
    }

    private var footerSection: some View {
        HStack {
            Button {
                controller.openBlockedPreview()
            } label: {
                Label("Focus Page", systemImage: "safari")
                    .font(.system(size: 11.5))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)

            Spacer()

            if controller.isBlocked {
                Label("Quit locked while caged", systemImage: "lock.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            } else {
                Button("Quit Birdcage") {
                    NSApp.terminate(nil)
                }
                .font(.system(size: 11.5))
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func submitGoal() {
        controller.store.addGoal(vm.newGoalText)
        vm.newGoalText = ""
    }

    private func iconName(for kind: StatusBanner.Kind) -> String {
        switch kind {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "flame.fill"
        case .error: return "xmark.octagon.fill"
        }
    }

    private func color(for kind: StatusBanner.Kind) -> Color {
        switch kind {
        case .info: return .blue
        case .success: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }
}
