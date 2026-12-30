#if MAUVERSE_QA_FIXTURE
using System.Text.Json;
using mau.DTOModels;
using mau.Models;
using mau.Utils;
using mau.Utils.Services.Interface;

namespace mau;

internal sealed class AndroidQaApi : IAPIService
{
    private int _informationFeedRequests;

    public Task<T> GetAsync<T>(string endpoint, CancellationToken cancellationToken = default) =>
        PostAsync<T>(endpoint, cancellationToken: cancellationToken);

    public Task<T> PostAsync<T>(string endpoint, object? data = null, CancellationToken cancellationToken = default)
    {
        cancellationToken.ThrowIfCancellationRequested();
        object result = endpoint.Split('?')[0] switch
        {
            "/auth" => new UserDTO
            {
                UserId = 901,
                Username = "qa-student",
                FirstName = "Тест",
                FullName = "Тест Студентов",
                Role = UserRole.Student,
                GroupId = "901",
                GroupName = "QA-01",
                Speciality = "Тестовая специальность",
                Token = "offline-fixture"
            },
            "/get_subgroups" => new SubGroupDTO
            {
                GroupId = "901",
                SubGroups =
                [
                    new SubGroup { GroupId = "901-a", Name = "ПГ 1" },
                    new SubGroup { GroupId = "901-b", Name = "ПГ 2" }
                ]
            },
            "/get_user_info" => EmptyJson(),
            "/get_schedule" => ScheduleFixture(data),
            "/news" when endpoint == $"/news?news_type={(int)RssData.Events}" =>
                Interlocked.Increment(ref _informationFeedRequests) == 1
                    ? throw new HttpRequestException("Temporary QA feed outage")
                    : new List<RssDTO> { new() { Title = "Объявление QA" } },
            "/news" => new List<RssDTO>
            {
                new()
                {
                    Title = "Тестовая новость QA",
                    Description = "Материал для проверки карточки и подробностей.",
                    Publish = "Tue, 08 Dec 2026 09:00:00 +0300"
                }
            },
            "/get_depts_json" => new List<DeptInfoDTO>(),
            "/get_contacts_json" => new List<TelephoneInfoDTO>(),
            "/get_teachers" or "/get_all_teachers" => new TeacherDTO(),
            "/get_rooms" or "/get_all_rooms" => new RoomDTO(),
            "/get_groups" => new GroupDTO { Groups = ["QA-01"] },
            "/get_semesters" => new SemesterDTO(),
            "/get_debts" when typeof(T) == typeof(StudentDebtsDTO) => new StudentDebtsDTO(),
            "/get_debts" => new DebtsDTO(),
            "/get_notifications" => new List<Message>(),
            "/check_group" or "/check_teacher" => true,
            _ => throw new HttpRequestException($"No offline QA fixture for {endpoint}")
        };
        return Task.FromResult((T)result);
    }

    public void SetHttpHeaders(string username, string token) { }
    public void RemoveHttpHeaders() { }

    private static ScheduleDTO ScheduleFixture(object? data)
    {
        var date = DateTime.Today;
        if (date.DayOfWeek == DayOfWeek.Sunday)
            date = date.AddDays(-6);
        var schedules = new List<Schedule>
        {
            CreateLesson("Практика QA", 901, "10:00", "11:30", date)
        };
        var subgroup = (data as Dictionary<string, string>)?.GetValueOrDefault("subgroup_id");
        if (subgroup == "901-a")
            schedules.Add(CreateLesson("Лабораторная QA 1", 902, "12:00", "13:30", date));
        else if (subgroup == "901-b")
            schedules.Add(CreateLesson("Лабораторная QA 2", 903, "12:00", "13:30", date));
        return new ScheduleDTO { Schedules = schedules };
    }

    private static Schedule CreateLesson(
        string name, int id, string start, string end, DateTime date) =>
        new()
        {
            Name = name,
            Teacher = "Преподаватель QA",
            Room = "101",
            StartTime = start,
            EndTime = end,
            Date = date,
            ExternalId = id
        };

    private static JsonElement EmptyJson()
    {
        using var document = JsonDocument.Parse("{}");
        return document.RootElement.Clone();
    }
}
#endif
