using mau.Models;
using mau.Utils.API.Interaface;

namespace mau.Utils.Services;

public static class GroupScheduleFilter
{
    public static List<ScheduleGroupOption> CreateOptions(
        string parentGroupId, string profileSubgroupId, IEnumerable<SubGroup> subgroups)
    {
        var options = subgroups
            .Where(item => !string.IsNullOrWhiteSpace(item.GroupId) &&
                !string.Equals(item.GroupId, parentGroupId, StringComparison.Ordinal))
            .DistinctBy(item => item.GroupId, StringComparer.Ordinal)
            .Select(item => new ScheduleGroupOption(item.GroupId, item.Name))
            .ToList();

        if (options.Count == 0)
            return options;

        options.Insert(0, new ScheduleGroupOption(string.Empty, "Вся группа", IsWholeGroup: true));

        // A student can defer choosing a subgroup in their profile. Their cached
        // schedule then contains only common lessons, not the whole group's union.
        if (string.IsNullOrWhiteSpace(profileSubgroupId) || !options.Any(item =>
                !item.IsWholeGroup && item.GroupId == profileSubgroupId))
        {
            options.Insert(1, new ScheduleGroupOption(
                profileSubgroupId,
                string.IsNullOrWhiteSpace(profileSubgroupId) ? "Общие занятия" : "Моя подгруппа"));
        }

        return options;
    }

    public static ScheduleGroupOption? ProfileSelection(
        IEnumerable<ScheduleGroupOption> options, string profileSubgroupId) =>
        options.FirstOrDefault(item => !item.IsWholeGroup && item.GroupId == profileSubgroupId);

    public static async Task<List<Schedule>> LoadAsync(
        IScheduleRequests requests,
        string parentGroupId,
        ScheduleGroupOption selection,
        IEnumerable<string> subgroupIds,
        CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(parentGroupId);
        cancellationToken.ThrowIfCancellationRequested();

        if (!selection.IsWholeGroup)
            return (await requests.GetSchedulesAsync(
                parentGroupId, selection.GroupId, cancellationToken)).ToList();

        // The gateway's group+subgroup request includes the common lessons. A
        // parent-only request excludes subgroup lessons, so fetch each subgroup.
        var ids = subgroupIds.Where(id => !string.IsNullOrWhiteSpace(id) && id != parentGroupId)
            .Distinct(StringComparer.Ordinal).ToList();
        if (ids.Count == 0)
            ids.Add(string.Empty);

        var results = await Task.WhenAll(ids.Select(id =>
            requests.GetSchedulesAsync(parentGroupId, id, cancellationToken)));
        cancellationToken.ThrowIfCancellationRequested();

        // Shared common lessons occur in each response. Keep distinct parallel
        // lessons with their own external ID even when they start simultaneously.
        return results.SelectMany(schedules => schedules)
            .DistinctBy(lesson => lesson.ExternalId > 0
                ? (lesson.ExternalId, default(DateTime), "", "", "", "", "", "")
                : (0, lesson.Date.Date, lesson.StartTime, lesson.EndTime, lesson.Name,
                    lesson.Teacher, lesson.Room, lesson.PairType))
            .OrderBy(lesson => lesson.Date.Date)
            .ThenBy(lesson => lesson.StartTime, StringComparer.Ordinal)
            .ThenBy(lesson => lesson.EndTime, StringComparer.Ordinal)
            .ThenBy(lesson => lesson.ExternalId)
            .ToList();
    }
}
