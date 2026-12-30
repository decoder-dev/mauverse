using mau.DTOModels;
using mau.Utils;
using mau.Utils.Services;
using Xunit;

namespace Mauverse.Mobile.Tests;

public sealed class RssFeedLoaderTests
{
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task ReturningToPreviousCategoryIgnoresSupersededSuccessAndFailure(bool oldRequestFails)
    {
        var states = new List<RssFeedState>();
        var delayed = PendingResponse();
        CancellationToken delayedToken = default;
        var loader = new RssFeedLoader((category, token) =>
        {
            if (category != RssData.Sports)
                return Task.FromResult(Items("Новости"));
            delayedToken = token;
            return delayed.Task;
        }, states.Add);

        await loader.LoadAsync(RssData.Default);
        var sports = loader.LoadAsync(RssData.Sports);
        await loader.LoadAsync(RssData.Default);
        var publishedCount = states.Count;

        Assert.True(delayedToken.IsCancellationRequested);
        if (oldRequestFails)
            delayed.SetException(new HttpRequestException("offline"));
        else
            delayed.SetResult(Items("Спорт"));
        await sports;

        Assert.Equal(publishedCount, states.Count);
        Assert.True(states[^1].HasContent);
        Assert.Equal("Новости", Assert.Single(states[^1].Items).Title);
    }

    [Fact]
    public async Task ReappearingDoesNotJoinACancelledRequestForTheSameCategory()
    {
        var states = new List<RssFeedState>();
        var first = PendingResponse();
        var second = PendingResponse();
        var calls = 0;
        var loader = new RssFeedLoader((_, _) => ++calls == 1 ? first.Task : second.Task, states.Add);

        var disappearing = loader.LoadAsync(RssData.Calendar);
        loader.Cancel();
        var reappearing = loader.LoadAsync(RssData.Calendar);
        var duplicate = loader.LoadAsync(RssData.Calendar);
        Assert.Same(reappearing, duplicate);
        Assert.Equal(2, calls);

        first.SetResult(Items("Старое событие"));
        await disappearing;
        Assert.True(states[^1].IsLoading);
        Assert.Same(reappearing, loader.LoadAsync(RssData.Calendar));

        second.SetResult(Items("Новое событие"));
        await reappearing;
        Assert.Equal("Новое событие", Assert.Single(states[^1].Items).Title);
    }

    [Fact]
    public async Task TimeoutCanBeRetriedAndIsNotAnEmptyFeed()
    {
        var states = new List<RssFeedState>();
        var calls = 0;
        var loader = new RssFeedLoader((_, _) => ++calls == 1
            ? Task.FromException<IEnumerable<RssDTO>>(new TaskCanceledException("request timed out"))
            : Task.FromResult(Enumerable.Empty<RssDTO>()), states.Add);

        await loader.LoadAsync(RssData.Science);
        Assert.True(states[^1].HasError);
        Assert.True(states[^1].ShowsNotice);
        Assert.False(states[^1].IsEmpty);

        await loader.LoadAsync(RssData.Science);
        Assert.Equal(2, calls);
        Assert.False(states[^1].HasError);
        Assert.True(states[^1].IsEmpty);
        Assert.True(states[^1].ShowsNotice);
    }

    [Fact]
    public async Task ReopeningASuccessfullyLoadedFeedLetsTheParserApplyItsCacheLifetime()
    {
        var states = new List<RssFeedState>();
        var calls = 0;
        var loader = new RssFeedLoader((_, _) =>
            Task.FromResult(++calls == 1 ? Items("Вчера") : Items("Сегодня")), states.Add);

        await loader.LoadAsync(RssData.Default);
        await loader.LoadAsync(RssData.Default);

        Assert.Equal(2, calls);
        Assert.Equal("Сегодня", Assert.Single(states[^1].Items).Title);
    }

    private static TaskCompletionSource<IEnumerable<RssDTO>> PendingResponse() =>
        new(TaskCreationOptions.RunContinuationsAsynchronously);

    private static IEnumerable<RssDTO> Items(string title) => [new RssDTO { Title = title }];
}
