// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get close => 'Close';

  @override
  String get cancel => 'Cancel';

  @override
  String get other => 'Other';

  @override
  String get buyMore => 'Buy more';

  @override
  String get filters => 'Filters';

  @override
  String get dataSources => 'Data sources';

  @override
  String aboutBeeAware(String brand) {
    return 'About $brand';
  }

  @override
  String get emergencyServices => 'Emergency services';

  @override
  String get noDescriptionProvided => 'No description provided.';

  @override
  String get continueButton => 'Continue';

  @override
  String get buyTokensButton => 'Buy Tokens';

  @override
  String get severityLow => 'Low';

  @override
  String get severityMedium => 'Medium';

  @override
  String get severityHigh => 'High';

  @override
  String severitySuffixed(String severity) {
    String _temp0 = intl.Intl.selectLogic(
      severity,
      {
        'low': 'Low severity',
        'medium': 'Medium severity',
        'high': 'High severity',
        'other': '',
      },
    );
    return '$_temp0';
  }

  @override
  String get relativeTimeJustNow => 'Just now';

  @override
  String relativeTimeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes ago',
      one: '$count minute ago',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '$count hour ago',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '$count day ago',
    );
    return '$_temp0';
  }

  @override
  String get loginHeadline => 'Stay aware.\nStay safe.';

  @override
  String get loginSubtitle =>
      'Private by design. No personal data required.\nCommunity and official data to help you make safer decisions.';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get continueWithApple => 'Continue with Apple';

  @override
  String get appleSignInComingSoon => 'Apple sign-in coming soon';

  @override
  String get enterYourEmail => 'Enter your email';

  @override
  String get sendMagicLink => 'Send magic link';

  @override
  String get privacyProtectedNotice =>
      'Your privacy is protected. No personal data required.';

  @override
  String get checkEmailForLoginLink => 'Check your email for the login link';

  @override
  String get sendLoginCode => 'Send code';

  @override
  String get enterLoginCode => 'Enter the 6-digit code';

  @override
  String get verifyCode => 'Verify';

  @override
  String get checkEmailForCode => 'We sent a 6-digit code to your email';

  @override
  String get invalidCodeError => 'Invalid or expired code. Please try again.';

  @override
  String get useDifferentEmail => 'Use a different email';

  @override
  String get buyTokensSubtitle =>
      'Choose a plan and explore any area before you go.';

  @override
  String packageSearches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count searches',
      one: '$count search',
    );
    return '$_temp0';
  }

  @override
  String get badgeMostPopular => 'Most popular';

  @override
  String get badgeBestValue => 'Best value';

  @override
  String pricePerSearch(String price) {
    return '$price per search';
  }

  @override
  String get bonusTokensNotice => 'Bonus tokens — payments are not live yet.';

  @override
  String get creditsAdded => 'Credits added';

  @override
  String get whatHappenedTitle => 'What happened?';

  @override
  String get categoryHarassment => 'Harassment';

  @override
  String get categorySuspiciousActivity => 'Suspicious activity';

  @override
  String get categoryTheft => 'Theft';

  @override
  String get categoryViolence => 'Violence';

  @override
  String get categoryDrugs => 'Drugs';

  @override
  String get tellUsMoreTitle => 'Tell us more';

  @override
  String get subHarassmentVerbal => 'Verbal';

  @override
  String get subHarassmentPhysical => 'Physical';

  @override
  String get subHarassmentOnline => 'Online';

  @override
  String get subHarassmentStalking => 'Stalking';

  @override
  String get subHarassmentSexual => 'Sexual';

  @override
  String get subSuspiciousLoitering => 'Loitering';

  @override
  String get subSuspiciousFollowing => 'Following someone';

  @override
  String get subSuspiciousCars => 'Looking into cars';

  @override
  String get subSuspiciousDoors => 'Checking doors';

  @override
  String get subTheftPickpocketing => 'Pickpocketing';

  @override
  String get subTheftBike => 'Bike theft';

  @override
  String get subTheftCarBreakIn => 'Car break-in';

  @override
  String get subTheftShoplifting => 'Shoplifting';

  @override
  String get subViolenceFight => 'Fight';

  @override
  String get subViolenceDomestic => 'Domestic';

  @override
  String get subViolenceWeapon => 'Weapon involved';

  @override
  String get subViolenceThreats => 'Threats';

  @override
  String get subDrugsUse => 'Use';

  @override
  String get subDrugsDealing => 'Dealing';

  @override
  String get subDrugsExchange => 'Suspicious exchange';

  @override
  String get subDrugsNeedles => 'Needles found';

  @override
  String get howSeriousWasItTitle => 'How serious was it?';

  @override
  String get severityLowDesc => 'Uncomfortable but no immediate danger';

  @override
  String get severityMediumDesc => 'Concerning and potentially unsafe';

  @override
  String get severityHighDesc => 'Serious risk or immediate danger';

  @override
  String get whenDidItHappenTitle => 'When did it happen?';

  @override
  String get adjustDateTimeHint =>
      'You can adjust the date and time if you are reporting after the event.';

  @override
  String get dateLabel => 'Date';

  @override
  String get timeLabel => 'Time';

  @override
  String reportVisibilityNotice(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '1 minute',
    );
    return 'This report will appear on the map in about $_temp0.';
  }

  @override
  String get confirmReport => 'Confirm report';

  @override
  String get describeWhatHappenedTitle => 'Describe what happened';

  @override
  String get addShortDescription => 'Add a short description';

  @override
  String get descriptionHelperText =>
      'This helps others understand the situation better.';

  @override
  String get descriptionHint =>
      'Example: A group of people acting suspiciously near the station...';

  @override
  String get whereDidItHappenTitle => 'Where did it happen?';

  @override
  String get selectLocationOnMap => 'Select a location on map';

  @override
  String get reviewReportTitle => 'Review report';

  @override
  String get missingSubcategory => 'Missing subcategory. Please go back.';

  @override
  String get missingLocation => 'Missing location. Please go back.';

  @override
  String waitBeforeAnotherReport(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '1 minute',
    );
    return 'Please wait $_temp0 before sending another report.';
  }

  @override
  String get reportSubmittedSuccess =>
      'Thank you! Your report was submitted successfully.';

  @override
  String submitFailed(String error) {
    return 'Submit failed: $error';
  }

  @override
  String get sectionCategory => 'Category';

  @override
  String get sectionSeverity => 'Severity';

  @override
  String get sectionDescription => 'Description';

  @override
  String get sectionWhen => 'When';

  @override
  String get mapVisibleNow => 'This report is now visible on the map.';

  @override
  String get mapVisibleShortly => 'This report will appear on the map shortly.';

  @override
  String get submitReportAnonymously => 'Submit report anonymously';

  @override
  String get typeAddressToSearch => 'Type an address to search.';

  @override
  String searchingNearMock(String query) {
    return 'Searching near: $query (mock)';
  }

  @override
  String get noTokensLeftTitle => 'No tokens left';

  @override
  String get noTokensLeftContent =>
      'You have no search tokens remaining.\n\nBuy more tokens to continue searching.';

  @override
  String get searchAddressTitle => 'Search Address';

  @override
  String tokensRemaining(int count) {
    return 'Tokens remaining: $count';
  }

  @override
  String get addressOrPostcodeHint => 'Address or postcode';

  @override
  String get searchButton => 'Search';

  @override
  String sourceLabel(String source) {
    return 'Source: $source';
  }

  @override
  String get incidentInfoDisclaimer =>
      'Information from publicly available sources and community reports. For awareness only.';

  @override
  String get noDataAvailable => 'No data available';

  @override
  String get accountLabel => 'Account';

  @override
  String tokensCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tokens',
      one: '$count token',
    );
    return '$_temp0';
  }

  @override
  String get clusterNumbersExplained => 'Cluster numbers explained';

  @override
  String get coverageGlobalBaselineOnly =>
      'Only global baseline data is available here — that\'s not a guarantee of safety, just the best we have.';

  @override
  String get coverageRegionalAggregateOnly =>
      'Official data here only exists at the regional level (state/department/municipality), not exact addresses — that\'s why the map shows a colored area but no individual pins.';

  @override
  String get choroplethLegendTooltip => 'Map legend';

  @override
  String get choroplethLegendTitle => 'What the colors mean';

  @override
  String get choroplethNoDataDisclaimer =>
      'Areas with no color on the map have no public security data source. The absence of color doesn\'t mean the area is safe — only that police or local government haven\'t published that data yet.';

  @override
  String get loadingIncidents => 'Loading incidents…';

  @override
  String get noIncidentsForFilters => 'No incidents match these filters';

  @override
  String get searchAnAddressHint => 'Search an address';

  @override
  String tokensSearchBadge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count search tokens',
      one: '$count search token',
    );
    return '$_temp0';
  }

  @override
  String get oneSearchRemaining => 'You have 1 search remaining';

  @override
  String get allSearchesUsed => 'You\'ve used all your searches';

  @override
  String officialRecordDate(int month, int year) {
    return 'Official Police Record · $month/$year';
  }

  @override
  String communityReportRelative(String relative) {
    return 'Community Report · $relative';
  }

  @override
  String get clusterCountTitle => 'Cluster count';

  @override
  String get clusterCountExplanation =>
      'The number shown inside each cluster represents the total number of reported incidents in that area.';

  @override
  String callEmergencyNumber(String number) {
    return 'Call emergency ($number)';
  }

  @override
  String callNonEmergencyNumber(String number) {
    return 'Call non-emergency ($number)';
  }

  @override
  String get emergencyContactTitle => 'Emergency contact';

  @override
  String get emergencyContactExplanation =>
      'Register someone you trust. If you ever feel in danger, the SOS button will open WhatsApp with your current location already filled in — you just confirm the send. This doesn\'t replace calling emergency services directly; it\'s a complement.';

  @override
  String get emergencyContactNameHint => 'Contact\'s name';

  @override
  String get emergencyContactPhoneHint =>
      'Phone with country code (e.g. +1 555 123 4567)';

  @override
  String get emergencyContactSave => 'Save contact';

  @override
  String get emergencyContactSaved => 'Contact saved';

  @override
  String get emergencyContactSaveError =>
      'Couldn\'t save right now. Try again.';

  @override
  String get emergencyContactRemove => 'Remove contact';

  @override
  String notifyEmergencyContactButton(String name) {
    return 'Notify $name on WhatsApp';
  }

  @override
  String emergencyContactWhatsAppMessage(String mapsLink) {
    return 'I need help. This is my current location: $mapsLink';
  }

  @override
  String emergencyDisclaimer(String brand) {
    return '$brand is not an emergency service.\nIf you are in immediate danger, contact emergency services directly.';
  }

  @override
  String sosBarLabel(String number) {
    return 'SOS $number';
  }

  @override
  String get reportBarLabel => 'Report';

  @override
  String get filterTimeSectionTitle => 'Time';

  @override
  String get timeFilterLastHour => 'Last hour';

  @override
  String get timeFilterLast6Hours => 'Last 6 hours';

  @override
  String get timeFilterLast24Hours => 'Last 24 hours';

  @override
  String get timeFilterAllTime => 'All time';

  @override
  String get distanceLabel => 'Distance';

  @override
  String get distanceFilter250m => 'Within 250 m';

  @override
  String get distanceFilter500m => 'Within 500 m';

  @override
  String get distanceFilter1km => 'Within 1 km';

  @override
  String get distanceFilterAny => 'Any distance';

  @override
  String get applyFilters => 'Apply';

  @override
  String get clearFilters => 'Clear';

  @override
  String filterResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count incidents',
      one: '$count incident',
    );
    return '$_temp0';
  }

  @override
  String aboutBodyText(String brand) {
    return '$brand is a community safety awareness platform designed to help people stay informed about non-emergency incidents in their local area.\n\nThe app combines community reports and publicly available official data to improve situational awareness and support safer daily decisions.\n\nInformation shown may be delayed, incomplete, or unverified and should not be used as a substitute for emergency services.\n\n$brand does not provide real-time monitoring and is not an emergency response system.';
  }

  @override
  String aboutDataSourcesBody(String brand) {
    return '$brand displays safety information from two main sources:\n\n• Anonymous community reports submitted by users\n• Official open public data — government sources across the UK and Brazil (police, traffic safety, and public safety agencies), plus a coarse global baseline where local data isn\'t available yet\n\nThese sources are used to improve situational awareness and do not represent real-time alerts.';
  }

  @override
  String get privacyAnonymityTitle => 'Privacy & anonymity';

  @override
  String privacyAnonymityBody(String brand) {
    return '$brand is designed with privacy by default.\nNo personal identifying information is required.\nReports are anonymous and location data is limited to what is necessary to display incidents on the map.';
  }

  @override
  String get privacyPolicyButton => 'Privacy Policy';

  @override
  String get termsOfServiceButton => 'Terms of Service';

  @override
  String copyrightBeeAware(String brand) {
    return '© $brand';
  }

  @override
  String officialLegendBody(String brand) {
    return '$brand shows two types of reports:\n\n• Community reports (anonymous user submissions)\n• Official open data — public safety records from government sources across the UK and Brazil (police, traffic safety, and public safety agencies), plus a coarse global baseline where local data isn\'t available yet\n\nOfficial items are displayed with a distinct pin. They are included for situational awareness and are not real-time emergency alerts.';
  }

  @override
  String signInToBeeAware(String brand) {
    return 'Sign in to $brand';
  }

  @override
  String get signedIn => 'Signed in';

  @override
  String get secureLoginGoogleEmail => 'Secure login · Google or Email';

  @override
  String tokensAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tokens available',
      one: '$count token available',
    );
    return '$_temp0';
  }

  @override
  String get menuSectionAccount => 'Account';

  @override
  String get menuSectionSupport => 'Support';

  @override
  String get buyMoreCredits => 'Buy more credits';

  @override
  String get alertsMonitoring => 'Alerts & monitoring';

  @override
  String get privacyLabel => 'Privacy';

  @override
  String get languageLabel => 'Language';

  @override
  String get languagePortuguese => 'Português';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageAutomatic => 'Automatic (device)';

  @override
  String get signOut => 'Sign out';

  @override
  String get addressNotFound => 'Address not found';

  @override
  String get noSearchTokensRemaining => 'No search tokens remaining';

  @override
  String get unlockUnlimitedInsights =>
      'Unlock unlimited safety insights before you move or visit an area.';

  @override
  String trendSubtitleWithMonth(String month, int year) {
    return 'Police and community reports · up to $month $year';
  }

  @override
  String get trendSubtitleFallback =>
      'Police and community reports · last 12 months';

  @override
  String get safetyTrendTitle => 'Safety trend in this area';

  @override
  String get safetyTrendShort => 'Safety trend';

  @override
  String get incidentsWithin1Mile => 'Incidents within 1 mile';

  @override
  String get stayUpdatedInArea => 'Stay updated in this area';

  @override
  String get alertOfferBody =>
      'We noticed you are searching this area. Would you like to receive alerts about new incidents nearby?';

  @override
  String get yesNotifyMe => 'Yes, notify me';

  @override
  String get notNow => 'Not now';

  @override
  String get installAppTooltip => 'Install App';

  @override
  String get shareReportTooltip => 'Share a local safety report';

  @override
  String installBannerIosTitle(String brand) {
    return 'Get $brand on your iPhone';
  }

  @override
  String get installBannerIosBody =>
      'Faster alerts and the SOS button right from your home screen.';

  @override
  String get installBannerIosCta => 'Download on the App Store';

  @override
  String installBannerAndroidTitle(String brand) {
    return 'Install $brand';
  }

  @override
  String get installBannerAndroidBody =>
      'Add it to your home screen for faster access and the SOS button one tap away.';

  @override
  String get installBannerAndroidCta => 'Install';

  @override
  String get policeReportCategory => 'Police report';

  @override
  String get roadAccidentCategory => 'Traffic accident';

  @override
  String get newsApproxLocation =>
      'Approximate location — city level, from a news report';

  @override
  String get readFullArticle => 'Read full article';

  @override
  String officialEventDescription(String type, String city, String state) {
    return '$type in $city, $state.';
  }

  @override
  String officialDescriptionWithOutcome(
      String category, String street, String outcome, String month) {
    return 'Police recorded $category near $street. Outcome: $outcome. Reported in $month.';
  }

  @override
  String officialDescriptionNoOutcome(
      String category, String street, String month) {
    return 'Police recorded $category near $street. Reported in $month.';
  }

  @override
  String get locationNotSpecified => 'Location not specified';

  @override
  String get areaIntelligenceSafetyPulse => 'Safety Pulse';

  @override
  String get areaIntelligenceHistorical => 'Historical Safety';

  @override
  String areaIntelligenceHistoricalCaption(String state) {
    return '12-month baseline, ranked against other cities in $state';
  }

  @override
  String get areaIntelligenceRecent => 'Recent Activity';

  @override
  String get areaIntelligenceRecentCaption =>
      'Last 30 days vs. this city\'s own baseline';

  @override
  String get areaIntelligenceLive => 'Live Awareness';

  @override
  String areaIntelligenceLiveCaption(String radius) {
    return 'Signals in the last 24h within $radius';
  }

  @override
  String get areaIntelligenceNoData => 'Not enough recent data yet';

  @override
  String areaIntelligenceSignalCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count signals',
      one: '$count signal',
      zero: 'No signals',
    );
    return '$_temp0';
  }

  @override
  String get areaIntelligenceDisclaimer =>
      'An intelligence indicator built from official records — not a probability of personal safety. Coverage varies by source and is still being validated.';

  @override
  String get areaIntelligenceLoadError =>
      'Couldn\'t load this area\'s data right now.';

  @override
  String get areaIntelligenceDistrictBreakdown => 'Police District Breakdown';

  @override
  String areaIntelligenceDistrictCaption(String district) {
    return '$district — last 3 months';
  }

  @override
  String get areaIntelligenceDistrictViolence => 'Violence';

  @override
  String get areaIntelligenceDistrictProperty => 'Property';

  @override
  String get areaIntelligenceDistrictPublicSafety => 'Public safety';

  @override
  String get areaIntelligenceDistrictTotal => 'Total reports';

  @override
  String get locationPermissionDenied =>
      'Location access is off — allow it to centre the map on you.';

  @override
  String get locationPermissionBlocked =>
      'Location is blocked for this site. Enable it in your browser\'s site settings.';

  @override
  String get locationPermissionError =>
      'Couldn\'t get your location right now.';

  @override
  String get routeAwarenessTitle => 'Route Awareness';

  @override
  String get routeAwarenessFromLabel => 'From';

  @override
  String get routeAwarenessToLabel => 'To';

  @override
  String get routeAwarenessFromHint => 'Starting point';

  @override
  String get routeAwarenessToHint => 'Destination';

  @override
  String get routeAwarenessUseMyLocation => 'Use my location';

  @override
  String get routeAwarenessSearchButton => 'Find routes';

  @override
  String get routeAwarenessEditRoute => 'Edit route';

  @override
  String routeAwarenessRouteLabel(String letter) {
    return 'Route $letter';
  }

  @override
  String routeAwarenessFastest(String route) {
    return 'Faster: $route';
  }

  @override
  String routeAwarenessFewerSignals(String route) {
    return 'Fewer recent safety signals: $route';
  }

  @override
  String get routeAwarenessSimilarSignals =>
      'Similar recent activity on both routes';

  @override
  String get routeAwarenessNoRoutes =>
      'Couldn\'t find a route between these points.';

  @override
  String get routeAwarenessDisclaimer =>
      'Compares routes by recent safety signals — not a guarantee that either route is safe.';

  @override
  String get routeAwarenessMenuLabel => 'Route Awareness';

  @override
  String get myLocation => 'My location';

  @override
  String get routeAwarenessOpenInApp => 'Open this route in';

  @override
  String get routeAwarenessGoogleMaps => 'Google Maps';

  @override
  String get routeAwarenessWaze => 'Waze';

  @override
  String get routeAwarenessAppleMaps => 'Apple Maps';

  @override
  String homeGreeting(String name) {
    return 'Hello, $name!';
  }

  @override
  String get homeGreetingGeneric => 'Hello!';

  @override
  String get homeGreetingMorning => 'Good morning';

  @override
  String get homeGreetingAfternoon => 'Good afternoon';

  @override
  String get homeGreetingEvening => 'Good evening';

  @override
  String get homeSubtitle => 'Stay informed and help your community.';

  @override
  String get homeReportCta => 'Share something important with the community.';

  @override
  String get mindThePathLabel => 'Mind the Path';

  @override
  String get mindThePathCta => 'Compare safer routes to your destination.';

  @override
  String get exploreSectionTitle => 'Explore';

  @override
  String get mapPreviewOpenHint => 'Tap to open the map';

  @override
  String get homeLocationLoading => 'Finding your location…';

  @override
  String get homeLocationUnavailable => 'Location unavailable';

  @override
  String get recentActivityEmpty => 'No recent activity near you yet.';

  @override
  String distanceAway(String distance) {
    return '$distance away';
  }

  @override
  String get bottomNavHome => 'Home';

  @override
  String get bottomNavMap => 'Map';

  @override
  String get bottomNavProfile => 'Profile';

  @override
  String get profileTitle => 'Profile';

  @override
  String newsSectionTitle(String state) {
    return 'In the news — $state';
  }

  @override
  String get newsSectionSubtitle =>
      'Wide-area news coverage, not your exact location.';

  @override
  String get newsSectionEmpty => 'No recent news for this area.';

  @override
  String get newsReadArticle => 'Read article';

  @override
  String get unitedKingdomLabel => 'United Kingdom';

  @override
  String get reportContent => 'Report';

  @override
  String get reportContentDialogTitle => 'Report this incident';

  @override
  String get reportContentDialogBody => 'Why are you reporting this content?';

  @override
  String get reportReasonFalse => 'False information';

  @override
  String get reportReasonInappropriate => 'Inappropriate or offensive content';

  @override
  String get reportReasonSpam => 'Spam or duplicate';

  @override
  String get reportReasonOther => 'Other reason';

  @override
  String get reportContentSubmit => 'Submit report';

  @override
  String get reportContentSuccess =>
      'Report submitted. Thanks for helping keep the community safe.';

  @override
  String get reportContentError =>
      'Couldn\'t submit the report. Please try again.';

  @override
  String get deleteAccount => 'Delete my account';

  @override
  String get deleteAccountDialogTitle => 'Delete your account?';

  @override
  String get deleteAccountDialogBody =>
      'This will permanently delete your account and its associated data (emergency contact, tokens). Your incident reports remain anonymous and are not affected. This action cannot be undone.';

  @override
  String get deleteAccountConfirm => 'Permanently delete';

  @override
  String get deleteAccountCancel => 'Cancel';

  @override
  String get deleteAccountSuccess => 'Your account has been deleted.';

  @override
  String get deleteAccountError =>
      'Couldn\'t delete your account right now. Please try again or contact info@jagolabs.tech.';

  @override
  String get mapDataLoadFailed => 'Couldn\'t load map data.';

  @override
  String get retryButton => 'Try again';
}
