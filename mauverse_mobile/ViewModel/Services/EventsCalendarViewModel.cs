using CommunityToolkit.Maui.Views;
using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;

using mau.Database;
using mau.Dialogs;
using mau.DTOModels;
using mau.Utils;
using mau.Utils.API.Interaface;
using mau.Utils.Services;
using mau.Utils.Services.Interface;

namespace mau.ViewModel.Services;

public partial class EventsCalendarViewModel : BaseViewModel
{
    readonly IAppNavigationService _navigation;
    readonly RssFeedLoader _feedLoader;

    [ObservableProperty]
    RssFeedState _feed = RssFeedState.Loading;

    public EventsCalendarViewModel(
        DbConnect context,
        IParserRequests parserRequests,
        IAppNavigationService navigation) : base(context)
    {
        _feedLoader = new RssFeedLoader(parserRequests.GetNewsAsync, state => Feed = state);
        _navigation = navigation;
    }

    [RelayCommand(AllowConcurrentExecutions = true)]
    Task LoadData() => _feedLoader.LoadAsync(RssData.Calendar);

    [RelayCommand]
    async Task OpenEvent(RssDTO? item)
    {
        if (item is null)
            return;

        var details = new DetailNewsPopup(item, _navigation);
        await Shell.Current.CurrentPage.ShowPopupAsync(details);
    }

    [RelayCommand]
    async Task OpenSiteCalendar()
    {
        if (Connectivity.Current.NetworkAccess != NetworkAccess.Internet)
        {
            await AppShell.DisplaySnackbarAsync("Для открытия календаря требуется интернет");
            return;
        }

        try
        {
            await _navigation.OpenKnownBrowserAsync(BrowserDestinationRegistry.EventsCalendarKey);
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine(ex);
            await AppShell.DisplaySnackbarAsync("Не удалось открыть календарь на сайте");
        }
    }

    protected override void CancelPendingOperations() => _feedLoader.Cancel();
}
