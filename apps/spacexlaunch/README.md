# SpaceX Launch
by [rytrose](https://github.com/rytrose)

SpaceX Launch displays information about an upcoming SpaceX rocket launch. Data is provided by the [Launch Library 2 API](https://thespacedevs.com/llapi).

Checkboxes choose which rockets to show: Falcon 9, Falcon Heavy and Starship. With all or none checked, it shows the next SpaceX launch of any kind.

Other settings show the launch time in the display's time zone instead of UTC, and hide launches whose date is still To Be Determined (only a month, quarter or year estimate); when no launch is left to show, the app is skipped.

If you have a [Launch Library 2 API key](https://github.com/TheSpaceDevs/Tutorials/blob/main/faqs/faq_LL2.md#free-and-paid-access), you can change the search query to something other than the default "SpaceX" (the free API has a 15 req/hr rate limit).

## Screenshots
### Normal operation
![normal operation screenshot](./spacex_launch.png)

### Error
![error screenshot](./error.png)