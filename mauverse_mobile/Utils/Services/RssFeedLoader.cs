using mau.DTOModels;

namespace mau.Utils.Services;

public sealed class RssFeedState
{
    internal static RssFeedState Loading { get; } = new([], isLoading: true);
    internal static RssFeedState Unavailable { get; } = new([], hasError: true);

    internal RssFeedState(IReadOnlyList<RssDTO> items, bool isLoading = false, bool hasError = false)
    {
        Items = items;
        IsLoading = isLoading;
        HasError = hasError;
    }

    public IReadOnlyList<RssDTO> Items { get; }
    public bool IsLoading { get; }
    public bool HasError { get; }
    public bool HasContent => Items.Count > 0;
    public bool IsEmpty => !IsLoading && !HasError && !HasContent;
    public bool ShowsNotice => HasError || IsEmpty;
}

// Called by MAUI page commands on the UI thread; await resumes on that same context.
internal sealed class RssFeedLoader
{
    private readonly Func<RssData, CancellationToken, Task<IEnumerable<RssDTO>>> _fetch;
    private readonly Action<RssFeedState> _display;
    private CancellationTokenSource? _active;
    private (RssData Category, Task Work)? _pending;

    internal RssFeedLoader(
        Func<RssData, CancellationToken, Task<IEnumerable<RssDTO>>> fetch,
        Action<RssFeedState> display)
    {
        _fetch = fetch;
        _display = display;
    }

    internal Task LoadAsync(RssData category)
    {
        if (_pending is { } pending && pending.Category == category)
            return pending.Work;

        Cancel();
        var source = new CancellationTokenSource();
        _active = source;
        var work = FetchAsync(category, source);
        // The parser can return a cached result synchronously.
        if (ReferenceEquals(_active, source))
            _pending = (category, work);
        return work;
    }

    internal void Cancel()
    {
        var previous = _active;
        _active = null;
        _pending = null;
        previous?.Cancel();
    }

    private async Task FetchAsync(RssData category, CancellationTokenSource source)
    {
        try
        {
            _display(RssFeedState.Loading);
            var items = await _fetch(category, source.Token);
            // Even a transport that ignores cancellation must not replace a newer feed.
            if (ReferenceEquals(_active, source))
                _display(new RssFeedState(items.ToArray()));
        }
        catch (OperationCanceledException) when (source.IsCancellationRequested)
        {
        }
        catch (Exception error)
        {
            if (ReferenceEquals(_active, source))
            {
                System.Diagnostics.Debug.WriteLine(error);
                _display(RssFeedState.Unavailable);
            }
        }
        finally
        {
            if (ReferenceEquals(_active, source))
            {
                _active = null;
                _pending = null;
            }

            source.Dispose();
        }
    }
}
