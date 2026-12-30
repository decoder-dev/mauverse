import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.scenePhase) private var scenePhase
    @Binding var selectedTab: Int
    @State private var model = ScheduleViewModel(
        findGroup: { try await ScheduleAPIClient.shared.findGroup(named: $0) },
        fetchSchedule: { try await ScheduleAPIClient.shared.schedule(uid: $0, start: $1, end: $2) },
        fetchSubgroups: { try await ScheduleAPIClient.shared.subgroups(groupName: $0, mainUID: $1, user: $2) },
        fetchSubgroupSchedule: { try await ScheduleAPIClient.shared.subgroupSchedule(mainUID: $0, subgroupUID: $1, start: $2, end: $3, user: $4) }
    )

    var body: some View {
        let lessons = model.items(for: model.selectedDate)
        ZStack {
            MauBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: MauLayout.sectionStack) {
                    HStack(alignment: .top) {
                        pageTitle(
                            "Расписание",
                            subtitle: model.selectedDate.formatted(
                                ScheduleTimeline.russianDate
                                    .weekday(.wide)
                                    .day()
                                    .month(.wide)
                            )
                        )
                        Spacer()
                        Button { Task { await reload() } } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.headline)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .mauGlass(radius: 16)
                        .disabled(model.isLoading)
                        .accessibilityLabel("Обновить расписание")
                    }

                    Button {
                        selectedTab = 4
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(systemName: "person.3.fill")
                            VStack(alignment: .leading, spacing: 3) {
                                Text(session.user?.groupName ?? "Группа не указана")
                                    .font(.headline)
                                Text(session.user?.speciality ?? "Нажмите, чтобы указать группу в профиле")
                                    .font(.caption)
                                    .foregroundStyle(MauTheme.muted)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(MauTheme.muted)
                        }
                        .padding(MauLayout.cardPadding)
                        .mauSurface(radius: 22)
                    }
                    .buttonStyle(.plain)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: MauLayout.gridGutter) {
                            ForEach(model.dates, id: \.self) { date in
                                let selected = date == model.selectedDate
                                Button {
                                    withAnimation(.snappy) { model.selectedDate = date }
                                } label: {
                                    DateChip(date: date, selected: selected)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(date.formatted(ScheduleTimeline.russianDate.weekday(.wide).day().month(.wide)))
                                .accessibilityAddTraits(selected ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 2)
                        .mauHorizontalScrollTrailingInset()
                    }

                    if !model.availableSubgroups.isEmpty {
                        VStack(alignment: .leading, spacing: MauLayout.sectionHeaderBottom) {
                            Text("Подгруппа")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MauTheme.muted)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: MauLayout.gridGutter) {
                                    FilterChip(title: "Вся группа", selected: model.selectedSubgroup == nil) {
                                        model.selectSubgroup(nil)
                                    }
                                    .accessibilityLabel("Вся группа, все подгруппы")
                                    ForEach(model.availableSubgroups) { subgroup in
                                        FilterChip(title: subgroup.name, selected: model.selectedSubgroup == subgroup.groupId) {
                                            model.selectSubgroup(subgroup.groupId)
                                        }
                                    }
                                }
                                .mauHorizontalScrollTrailingInset()
                            }
                        }
                    }
                    if let warning = model.subgroupWarning {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(warning, systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(MauTheme.muted)
                            Button("Повторить загрузку") { Task { await reload() } }
                                .buttonStyle(.bordered)
                                .disabled(model.isLoading)
                        }
                        .padding(MauLayout.cardPadding)
                        .mauSurface(radius: 16)
                    }

                    if !model.availableTeachers.isEmpty || !model.availableRooms.isEmpty {
                        VStack(alignment: .leading, spacing: MauLayout.sectionHeaderBottom) {
                            if !model.availableTeachers.isEmpty {
                                Text("Преподаватель")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MauTheme.muted)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: MauLayout.gridGutter) {
                                        FilterChip(
                                            title: "Все",
                                            selected: model.selectedTeacher == nil
                                        ) { model.selectTeacher(nil) }
                                        .accessibilityLabel("Все преподаватели")
                                        ForEach(model.availableTeachers, id: \.self) { teacher in
                                            FilterChip(
                                                title: teacher,
                                                selected: model.selectedTeacher == teacher
                                            ) { model.selectTeacher(teacher) }
                                        }
                                    }
                                    .mauHorizontalScrollTrailingInset()
                                }
                            }
                            if !model.availableRooms.isEmpty {
                                Text("Аудитория")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MauTheme.muted)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: MauLayout.gridGutter) {
                                        FilterChip(
                                            title: "Все",
                                            selected: model.selectedRoom == nil
                                        ) { model.selectRoom(nil) }
                                        .accessibilityLabel("Все аудитории")
                                        ForEach(model.availableRooms, id: \.self) { room in
                                            FilterChip(
                                                title: room,
                                                selected: model.selectedRoom == room
                                            ) { model.selectRoom(room) }
                                        }
                                    }
                                    .mauHorizontalScrollTrailingInset()
                                }
                            }
                        }
                    }

                    if model.isLoading {
                        VStack(spacing: 12) {
                            ForEach(0..<3, id: \.self) { _ in
                                SkeletonCard(height: 56)
                            }
                        }
                        .transition(.opacity)
                    } else if let error = model.error {
                        VStack(spacing: 12) {
                            if model.needsGroupSelection {
                                EmptyState(icon: "person.3", title: "Уточните учебную группу", message: error)
                                Button("Открыть профиль") { selectedTab = 4 }
                                    .buttonStyle(.borderedProminent)
                            } else {
                                EmptyState(icon: "wifi.exclamationmark", title: "Не удалось загрузить", message: error)
                                Button("Повторить") { Task { await reload() } }
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                    } else if lessons.isEmpty {
                        EmptyState(icon: "cup.and.saucer.fill", title: "Занятий нет", message: "На выбранную дату расписание пустое")
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(lessons, id: \.self) { item in
                                LessonCard(item: item)
                                    .transition(.asymmetric(
                                        insertion: .opacity.combined(with: .move(edge: .trailing)),
                                        removal: .opacity
                                    ))
                            }
                        }
                        .animation(MauMotion.soft, value: model.selectedDate)
                    }
                }
                .mauTabPageContent()
            }
            .refreshable { await reload() }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: ScheduleSource(user: session.user)) { await reload(force: false) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, model.dates.first != ScheduleTimeline.calendar.startOfDay(for: Date()) {
                Task { await reload(force: false) }
            }
        }
    }

    private func reload(force: Bool = true) async {
        let source = ScheduleSource(user: session.user)
        if let group = await model.load(user: session.user, force: force),
           !Task.isCancelled, ScheduleSource(user: session.user) == source {
            session.update {
                $0.scheduleGroupUID = group.uid
                $0.groupId = String(group.groupId)
                $0.groupName = group.group
                $0.speciality = group.speciality
            }
        }
    }
}

private struct DateChip: View {
    let date: Date
    let selected: Bool

    var body: some View {
        VStack(spacing: 5) {
            Text(date.formatted(ScheduleTimeline.russianDate.weekday(.abbreviated)).uppercased())
                .font(.caption2.weight(.bold))
            Text(date.formatted(ScheduleTimeline.russianDate.day()))
                .font(.title3.bold())
        }
        .foregroundStyle(selected ? .white : MauTheme.ink)
        .padding(.horizontal, 4)
        .frame(minWidth: 58, minHeight: 68)
        .background {
            if selected {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(MauTheme.heroGradient)
            }
        }
        .mauGlass(radius: 19, style: selected ? .regular : .thin)
        .shadow(color: selected ? MauTheme.blue.opacity(0.22) : .clear, radius: 10, y: 5)
        .animation(MauMotion.snappy, value: selected)
    }
}

private struct FilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            withAnimation(MauMotion.snappy) { action() }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? .white : MauTheme.ink)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background {
                    if selected {
                        Capsule().fill(MauTheme.blue.gradient)
                    }
                }
                .mauGlass(radius: 20, style: .thin)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .mauPressable()
        .accessibilityAddTraits(selected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: selected)
    }
}

private struct LessonCard: View {
    let item: ScheduleItem
    private var kind: LessonKind { LessonKind(value: item.pairType) }
    @ScaledMetric(relativeTo: .subheadline) private var timeColumn: CGFloat = 52

    var body: some View {
        HStack(alignment: .top, spacing: 15) {
            VStack(spacing: 2) {
                Text(item.startTime ?? "—").font(.subheadline.bold())
                Text(item.endTime ?? "").font(.caption2).foregroundStyle(MauTheme.muted)
            }
            .frame(minWidth: timeColumn, alignment: .leading)

            VStack(spacing: 0) {
                Circle()
                    .fill(kind.color)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(kind.color.opacity(0.22), lineWidth: 6))
                Rectangle()
                    .fill(kind.color.opacity(0.2))
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
            }
            .padding(.top, 4)
            .frame(maxHeight: .infinity, alignment: .top)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    Text(item.name ?? "Занятие")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(kind.title)
                        .font(.caption2.bold())
                        .foregroundStyle(kind.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(kind.color.opacity(0.11), in: Capsule())
                        .layoutPriority(1)
                }
                if let teacher = item.teacher, !teacher.isEmpty {
                    Label(teacher, systemImage: "person.fill")
                        .font(.caption)
                        .foregroundStyle(MauTheme.muted)
                }
                HStack {
                    if let room = item.room, !room.isEmpty {
                        Label(room, systemImage: "mappin.and.ellipse")
                    }
                }
                .font(.caption)
                .foregroundStyle(MauTheme.blue)
            }
            Spacer()
        }
        .padding(MauLayout.cardPadding)
        .mauGlass(radius: MauRadius.card, style: .interactive)
    }
}

private struct LessonKind {
    let title: String
    let color: Color

    init(value: String?) {
        let normalized = value?.lowercased() ?? ""
        if normalized.contains("экзам") || normalized.contains("зач") {
            title = value ?? "Контроль"
            color = .red
        } else if normalized.contains("лабо") {
            title = value ?? "Лабораторная"
            color = MauTheme.violet
        } else if normalized.contains("практ") {
            title = value ?? "Практика"
            color = .orange
        } else if normalized.contains("консульт") {
            title = value ?? "Консультация"
            color = .teal
        } else {
            title = value?.isEmpty == false ? value! : "Лекция"
            color = MauTheme.blue
        }
    }
}
