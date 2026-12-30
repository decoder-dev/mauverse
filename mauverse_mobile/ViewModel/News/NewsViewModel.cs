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

namespace mau.ViewModel.News
{
    public class Buttons
    {
        public string FilterName { get; set; } = string.Empty;
        public RssData FilterType { get; set; }
    }
    public partial class NewsViewModel : BaseViewModel
    {
        private readonly IAppNavigationService _navigation;
        private readonly RssFeedLoader _feedLoader;

        [ObservableProperty]
        RssFeedState _feed = RssFeedState.Loading;

        [ObservableProperty]
        Buttons _selectedButton = new();

        [ObservableProperty]
        List<Buttons> _filterButtons = [];

        public NewsViewModel(
            DbConnect context,
            IParserRequests parserRequests,
            IAppNavigationService navigation) : base(context)
        {
            _feedLoader = new RssFeedLoader(parserRequests.GetNewsAsync, state => Feed = state);
            _navigation = navigation;
            FilterButtons = LoadFilterData();
            SelectedButton = FilterButtons.First();
        }

        [RelayCommand]
        async Task GetFullInfo(RssDTO news)
        {
            await GetNewsDescription(news);
        }

        [RelayCommand(AllowConcurrentExecutions = true)]
        Task LoadData() => _feedLoader.LoadAsync(SelectedButton?.FilterType ?? RssData.Default);

        async Task GetNewsDescription(RssDTO news)
        {
            if (news is null)
                return;

            var details = new DetailNewsPopup(news, _navigation);
            await Shell.Current.CurrentPage.ShowPopupAsync(details);
        }

        static List<Buttons> LoadFilterData()
        {
            List<Buttons> buttons = [
                new Buttons {
                    FilterName = "Новости",
                    FilterType = RssData.Default,
                },
                new Buttons {
                    FilterName = "Информация",
                    FilterType = RssData.Events,
                },
                new Buttons {
                    FilterName = "Подразделения",
                    FilterType = RssData.Depts,
                },
                new Buttons {
                    FilterName = "Объединения",
                    FilterType = RssData.Students,
                },
                new Buttons {
                    FilterName = "Спорт",
                    FilterType = RssData.Sports,
                },
                new Buttons {
                    FilterName = "Наука",
                    FilterType = RssData.Science,
                },
                new Buttons {
                    FilterName = "Международное",
                    FilterType = RssData.International,
                },
                new Buttons {
                    FilterName = "Абитуриент",
                    FilterType = RssData.Applicant,
                },
                new Buttons {
                    FilterName = "Календарь",
                    FilterType = RssData.Calendar,
                },
                new Buttons {
                    FilterName = "СМИ о нас",
                    FilterType = RssData.Other,
                },
            ];
            return buttons;
        }

        protected override void CancelPendingOperations() => _feedLoader.Cancel();
    }
}
