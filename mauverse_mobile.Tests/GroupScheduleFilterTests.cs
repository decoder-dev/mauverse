using mau.DTOModels;
using mau.Models;
using mau.Utils.API;
using mau.Utils.Services;
using mau.Utils.Services.Interface;
using Xunit;

namespace Mauverse.Mobile.Tests;

public sealed class GroupScheduleFilterTests
{
    private static readonly ScheduleGroupOption Whole = new("", "Вся группа", true);
    private static readonly DateTime Date = new(2026, 12, 30);

    [Fact]
    public void WholeGroupIsExplicitWithoutChangingProfileSelection()
    {
        SubGroup[] subgroups =
        [
            new() { GroupId = "A", Name = "Подгруппа 1" },
            new() { GroupId = "B", Name = "Подгруппа 2" },
            new() { GroupId = "A", Name = "Duplicate" },
            new() { GroupId = "parent", Name = "Parent" }
        ];

        var options = GroupScheduleFilter.CreateOptions("parent", "B", subgroups);

        Assert.Equal(["Вся группа", "Подгруппа 1", "Подгруппа 2"], options.Select(item => item.Name));
        Assert.True(options[0].IsWholeGroup);
        Assert.Equal("B", GroupScheduleFilter.ProfileSelection(options, "B")?.GroupId);
        Assert.Empty(GroupScheduleFilter.CreateOptions("parent", "", []));
    }

    [Fact]
    public void UnassignedStudentIsNotMislabelledAsViewingTheWholeGroup()
    {
        var options = GroupScheduleFilter.CreateOptions(
            "parent", "", [new() { GroupId = "A", Name = "Подгруппа 1" }]);

        Assert.Equal("Общие занятия", GroupScheduleFilter.ProfileSelection(options, "")?.Name);
        Assert.False(GroupScheduleFilter.ProfileSelection(options, "")?.IsWholeGroup);
        Assert.True(options[0].IsWholeGroup);
    }

    [Fact]
    public async Task WholeGroupUsesRealScheduleRequestsAndDeduplicatesCommonLessons()
    {
        var common = Lesson(1, "Общая лекция", "09:00");
        var api = new FixtureApi(new()
        {
            ["A"] = [Lesson(3, "Лабораторная A", "11:00"), common],
            ["B"] = [Lesson(2, "Лабораторная B", "11:00"), common, Lesson(4, "Лабораторная B", "11:00")]
        });
        using var requests = new ScheduleRequests(api);

        var lessons = await GroupScheduleFilter.LoadAsync(
            requests, "parent", Whole, ["A", "B", "A", "parent", ""]);

        Assert.Equal([1, 2, 3, 4], lessons.Select(item => item.ExternalId));
        Assert.Equal(["A", "B"], api.Requests.Select(data => data["subgroup_id"]));
        Assert.All(api.Requests, data =>
        {
            Assert.Equal("parent", data["group_id"]);
            Assert.True(data.ContainsKey("start_date"));
            Assert.True(data.ContainsKey("end_date"));
        });
    }

    [Fact]
    public async Task IndividualSubgroupAndCommonOnlyRemainIndependent()
    {
        var common = Lesson(1, "Общая лекция", "09:00");
        var api = new FixtureApi(new()
        {
            [""] = [common],
            ["A"] = [common, Lesson(2, "Лабораторная A", "11:00")],
            ["B"] = [common, Lesson(3, "Лабораторная B", "11:00")]
        });
        using var requests = new ScheduleRequests(api);

        var personal = await GroupScheduleFilter.LoadAsync(
            requests, "parent", new("A", "Подгруппа 1"), ["A", "B"]);
        var commonOnly = await GroupScheduleFilter.LoadAsync(
            requests, "parent", new("", "Общие занятия"), ["A", "B"]);
        var noSubgroups = await GroupScheduleFilter.LoadAsync(requests, "parent", Whole, []);

        Assert.Equal([1, 2], personal.Select(item => item.ExternalId));
        Assert.Equal(1, Assert.Single(commonOnly).ExternalId);
        Assert.Equal(1, Assert.Single(noSubgroups).ExternalId);
        Assert.Equal("A", api.Requests[0]["subgroup_id"]);
        Assert.False(api.Requests[1].ContainsKey("subgroup_id"));
        Assert.False(api.Requests[2].ContainsKey("subgroup_id"));
    }

    [Fact]
    public async Task FailedSubgroupCannotBeSilentlyDisplayedAsCompleteWholeGroup()
    {
        var api = new FixtureApi(new() { ["A"] = [Lesson(1, "Лекция", "09:00")] });
        using var requests = new ScheduleRequests(api);

        await Assert.ThrowsAsync<HttpRequestException>(() =>
            GroupScheduleFilter.LoadAsync(requests, "parent", Whole, ["A", "B"]));
    }

    [Fact]
    public async Task CancellationPreventsRequestAndPartialResult()
    {
        using var cancellation = new CancellationTokenSource();
        cancellation.Cancel();
        var api = new FixtureApi(new() { ["A"] = [Lesson(1, "Лекция", "09:00")] });
        using var requests = new ScheduleRequests(api);

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            GroupScheduleFilter.LoadAsync(requests, "parent", Whole, ["A"], cancellation.Token));
        Assert.Empty(api.Requests);
    }

    [Fact]
    public async Task MissingExternalIdsUseFullLessonIdentity()
    {
        var lecture = Lesson(0, "Лекция", "09:00");
        var differentLesson = Lesson(0, "Практика", "09:00");
        var api = new FixtureApi(new()
        {
            ["A"] = [lecture, differentLesson],
            ["B"] = [lecture, Lesson(0, "Практика", "09:00")]
        });
        using var requests = new ScheduleRequests(api);

        var lessons = await GroupScheduleFilter.LoadAsync(requests, "parent", Whole, ["A", "B"]);
        Assert.Equal(2, lessons.Count);
        Assert.Contains(lessons, item => item.Name == "Лекция");
        Assert.Contains(lessons, item => item.Name == "Практика");
    }

    private static Schedule Lesson(int id, string name, string start) =>
        new() { ExternalId = id, Date = Date, Name = name, StartTime = start };

    private sealed class FixtureApi(Dictionary<string, Schedule[]> responses) : IAPIService
    {
        public List<Dictionary<string, string>> Requests { get; } = [];

        public Task<T> GetAsync<T>(string endpoint, CancellationToken cancellationToken = default) =>
            throw new NotSupportedException();

        public Task<T> PostAsync<T>(
            string endpoint, object? data = null, CancellationToken cancellationToken = default)
        {
            cancellationToken.ThrowIfCancellationRequested();
            Assert.Equal("/get_schedule", endpoint);
            var payload = Assert.IsType<Dictionary<string, string>>(data);
            Requests.Add(payload);
            if (!responses.TryGetValue(payload.GetValueOrDefault("subgroup_id", ""), out var lessons))
                return Task.FromException<T>(new HttpRequestException("Subgroup unavailable"));
            return Task.FromResult((T)(object)new ScheduleDTO { Schedules = lessons });
        }

        public void SetHttpHeaders(string username, string token) { }
        public void RemoveHttpHeaders() { }
    }
}
