// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'ePager';

  @override
  String get appSettingsTitle => 'App settings';

  @override
  String get appSettingsLanguage => 'Language';

  @override
  String get appSettingsTheme => 'Theme';

  @override
  String get appSettingsSystem => 'Use phone settings';

  @override
  String get appSettingsLight => 'Light';

  @override
  String get appSettingsDark => 'Dark';

  @override
  String get appSettingsLoadFailed => 'Couldn’t load app settings.';

  @override
  String get appSettingsSaveFailed => 'Couldn’t save app settings. Try again.';

  @override
  String get appSettingsRetry => 'Retry';

  @override
  String get devicesTitle => 'Boards';

  @override
  String get knownBoards => 'Your boards';

  @override
  String get nearbyBoards => 'Nearby';

  @override
  String get scan => 'Scan';

  @override
  String get stopScan => 'Stop';

  @override
  String get scanning => 'Looking for boards…';

  @override
  String get noBoards => 'Keep your board close to the phone and tap Scan.';

  @override
  String get noNearbyBoards => 'No new boards found.';

  @override
  String get bluetoothPermissionDenied => 'Bluetooth permission is needed to find boards.';

  @override
  String get scanFailed => 'Scanning failed. Is Bluetooth on?';

  @override
  String get fakeBoard => 'Fake board (TCP)';

  @override
  String get fakeBoardAddress => 'Fake board address';

  @override
  String get fakeBoardAddressHint => 'host:port';

  @override
  String get rename => 'Rename';

  @override
  String get renameBoardTitle => 'Rename board';

  @override
  String get boardNickname => 'Name in this app';

  @override
  String boardNicknameHint(String name) {
    return 'Leave empty to use $name.';
  }

  @override
  String get forget => 'Forget';

  @override
  String forgetBoardTitle(String name) {
    return 'Forget $name?';
  }

  @override
  String get forgetBoardBody =>
      'The board and its pairing are removed from this phone. To pair again, put the board in pairing mode.';

  @override
  String get cancel => 'Cancel';

  @override
  String get ok => 'OK';

  @override
  String get save => 'Save';

  @override
  String get tabStatus => 'Status';

  @override
  String get tabSettings => 'Settings';

  @override
  String get tabApps => 'Apps';

  @override
  String get phaseConnecting => 'Connecting…';

  @override
  String get phaseConnected => 'Connected';

  @override
  String get phaseDisconnected => 'Disconnected';

  @override
  String quietRadioOffNote(String time) {
    return 'Quiet hours: the board\'s Bluetooth is off until $time. Press a key on the board to connect now.';
  }

  @override
  String get phaseFailed => 'Connection failed';

  @override
  String get reconnect => 'Reconnect';

  @override
  String get disconnect => 'Disconnect';

  @override
  String compatUpdateFirmware(String version) {
    return 'This board\'s firmware is too old for this app (protocol $version). Update the board\'s firmware. Until then, settings are read-only.';
  }

  @override
  String compatUpdateApp(String version) {
    return 'This board needs a newer version of the app (protocol $version). Update the ePager app. Until then, settings are read-only.';
  }

  @override
  String get compatUnknown => 'This board\'s version could not be read. Settings are read-only.';

  @override
  String get compatBoardNewer =>
      'The board\'s firmware is newer than this app. Some features may not be shown.';

  @override
  String get notConnectedHint => 'Connect to the board to see and change this.';

  @override
  String get battery => 'Battery';

  @override
  String get unknown => 'Unknown';

  @override
  String get bondedCount => 'Paired phones';

  @override
  String get off => 'Off';

  @override
  String get uptime => 'Running for';

  @override
  String get firmwareVersion => 'Firmware';

  @override
  String get contractVersion => 'Protocol';

  @override
  String get model => 'Model';

  @override
  String get variantPaper => 'Paper';

  @override
  String get variantLcd => 'LCD';

  @override
  String get variantUnknown => 'Unknown model';

  @override
  String get display => 'Display';

  @override
  String displayDesc(int width, int height, String kind) {
    return '$width×$height, $kind';
  }

  @override
  String get displayEpaper => 'e-paper';

  @override
  String get displayLcd => 'colour LCD';

  @override
  String get notifAndroidTitle => 'Notifications from this phone';

  @override
  String get notifAndroidNotSetUp =>
      'Allow notification access, choose apps and turn on background forwarding.';

  @override
  String get notifAndroidAccessOnly =>
      'Notification access is allowed. Turn on background forwarding so the board keeps getting notifications while ePager is closed.';

  @override
  String get notifIosTitle => 'Notifications from iOS';

  @override
  String get notifIosBody =>
      'The board receives notifications from iOS directly; this app does not send them. After pairing, allow the board to show notifications in the iPhone\'s Bluetooth settings.';

  @override
  String get notifUnsupported => 'This board cannot show notifications from this phone.';

  @override
  String get sectionNotifications => 'Notifications';

  @override
  String get sectionQuietHours => 'Quiet hours';

  @override
  String get sectionClockFace => 'Clock';

  @override
  String get sectionDisplay => 'Display';

  @override
  String get sectionWeather => 'Weather';

  @override
  String get sectionGeneral => 'General';

  @override
  String get sectionOther => 'Other';

  @override
  String get keyDefaultAppPolicy => 'Apps without a rule';

  @override
  String get keyCategoryMask => 'Categories';

  @override
  String get keyMinPriority => 'Minimum priority';

  @override
  String get keyShowSilent => 'Show silent notifications';

  @override
  String get keyShowBody => 'Show message text';

  @override
  String get keyShowBodyHint => 'Off: title only';

  @override
  String get keyMaskNumbers => 'Hide long numbers';

  @override
  String get keyMaskNumbersHint =>
      'Shows numbers of 4 or more digits as **** on every notification';

  @override
  String get keyQuietEnabled => 'Use quiet hours';

  @override
  String get keyQuietEnabledHint => 'No notifications are shown during this time';

  @override
  String get keyQuietStart => 'Start';

  @override
  String get keyQuietEnd => 'End';

  @override
  String get keyQuietRadioOff => 'Turn Bluetooth off';

  @override
  String get keyQuietRadioOffHint =>
      'Saves battery. The board is not connected during quiet hours; it connects again when they end or when you press a key on it';

  @override
  String get keyClockFace => 'Clock face';

  @override
  String get clockFaceClassic => 'Classic';

  @override
  String clockFaceOptionsTitle(String face) {
    return '$face options';
  }

  @override
  String get keyOrientation => 'Rotation';

  @override
  String get keyFullRefreshEvery => 'Full refresh every';

  @override
  String get keyBrightness => 'Brightness';

  @override
  String get keyIdleDim => 'Dim screen after';

  @override
  String get keyIdleDimHint => 'Without a touch, key press or new notification';

  @override
  String get keyIdleOff => 'Turn screen off after';

  @override
  String get keyIdleOffHint => 'Touch the board or press a key to wake it';

  @override
  String get durationNever => 'Never';

  @override
  String secondsShort(int count) {
    return '$count s';
  }

  @override
  String minutesShort(int count) {
    return '$count min';
  }

  @override
  String percentValue(int value) {
    return '$value%';
  }

  @override
  String get keyWeatherEnabled => 'Show weather';

  @override
  String get keyWeatherCity => 'Location';

  @override
  String get keyWeatherCityHint => 'Leave empty to locate by the network\'s IP address';

  @override
  String get keyWeatherInterval => 'Update weather every';

  @override
  String minutesValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String fullRefreshValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count updates',
      one: 'update',
    );
    return '$_temp0';
  }

  @override
  String get keyLanguage => 'Board language';

  @override
  String get keyClock24h => '24-hour clock';

  @override
  String get keyTempUnit => 'Temperature unit';

  @override
  String get keyUpdateAutoCheck => 'Check for firmware updates daily';

  @override
  String get keyUpdateAutoCheckHint =>
      'The board checks over Wi-Fi once a day and always asks before installing';

  @override
  String degrees(int degrees) {
    return '$degrees°';
  }

  @override
  String get defaultPolicyAllow => 'Show';

  @override
  String get defaultPolicyBlock => 'Hide';

  @override
  String get appPolicyDefault => 'Default';

  @override
  String get appPolicyAllow => 'Always show';

  @override
  String get appPolicyBlock => 'Never show';

  @override
  String get priorityLow => 'Low';

  @override
  String get priorityNormal => 'Normal';

  @override
  String get priorityHigh => 'High';

  @override
  String get priorityUrgent => 'Urgent';

  @override
  String get tempCelsius => 'Celsius (°C)';

  @override
  String get tempFahrenheit => 'Fahrenheit (°F)';

  @override
  String get categoryOther => 'Other';

  @override
  String get categoryIncomingCall => 'Incoming calls';

  @override
  String get categoryMissedCall => 'Missed calls';

  @override
  String get categoryVoicemail => 'Voicemail';

  @override
  String get categorySocial => 'Social';

  @override
  String get categorySchedule => 'Calendar';

  @override
  String get categoryEmail => 'Email';

  @override
  String get categoryNews => 'News';

  @override
  String get categoryHealthAndFitness => 'Health and fitness';

  @override
  String get categoryBusinessAndFinance => 'Business and finance';

  @override
  String get categoryLocation => 'Location';

  @override
  String get categoryEntertainment => 'Entertainment';

  @override
  String categoriesSummary(int count, int total) {
    return '$count of $total';
  }

  @override
  String get resetSettings => 'Reset to defaults';

  @override
  String get resetConfirmTitle => 'Reset all settings?';

  @override
  String get resetConfirmBody => 'Every setting on the board goes back to its default.';

  @override
  String get reset => 'Reset';

  @override
  String get writeConflict =>
      'The board\'s settings changed meanwhile. They were reloaded; please try again.';

  @override
  String writeFailed(String status) {
    return 'The board refused the change ($status).';
  }

  @override
  String get writeFailedLink => 'Could not reach the board.';

  @override
  String numberRange(int min, int max) {
    return 'A number from $min to $max';
  }

  @override
  String get appsHint =>
      'Choose which apps the board shows. \"Default\" follows the setting \"Apps without a rule\".';

  @override
  String get appsEmpty =>
      'No apps yet. An app appears here after the board receives its first notification.';

  @override
  String get appsForgetAll => 'Forget all apps';

  @override
  String get appsForgetAllConfirm => 'Forget all apps? Their rules are removed from the board.';

  @override
  String get appsSendIcons => 'Send app icons';

  @override
  String get appsSendingIcons => 'Sending app icons…';

  @override
  String appsIconsFailed(String reason) {
    return 'App icons could not be sent ($reason).';
  }

  @override
  String get appIconOnBoard => 'Icon on the board';

  @override
  String get appIconMissing => 'No icon on the board yet';

  @override
  String get appSourceAndroid => 'Android';

  @override
  String get appSourceIos => 'iPhone';

  @override
  String get forwardingTitle => 'Notification forwarding';

  @override
  String get forwardingPrivacy =>
      'Notification content stays on this phone and your board. ePager does not send it to a server or write it to logs.';

  @override
  String get forwardingBluetooth => 'Connect a board';

  @override
  String get forwardingBluetoothBody => 'Scanning asks for the Bluetooth permissions ePager needs.';

  @override
  String get forwardingNotificationAccess => 'Notification access';

  @override
  String get forwardingNotificationAccessBody =>
      'Allow ePager to read notifications so it can forward them.';

  @override
  String get forwardingServiceNotification => 'Background-service notification';

  @override
  String get forwardingServiceNotificationBody =>
      'Android shows a persistent status while ePager keeps the board connected.';

  @override
  String get forwardingCompanion => 'Companion device';

  @override
  String get forwardingCompanionBody =>
      'Associate the board so Android can wake ePager when it is nearby.';

  @override
  String get forwardingCompanionSelectBoard =>
      'Open your Bluetooth board from the Boards screen to link it here.';

  @override
  String get forwardingCompanionRetry =>
      'The board wasn’t linked. Keep it nearby with Bluetooth on, then tap to try again.';

  @override
  String get forwardingBattery => 'Battery optimisation';

  @override
  String get forwardingBatteryBody =>
      'If your phone stops ePager in the background, allow unrestricted battery use in system settings.';

  @override
  String get forwardingBackground => 'Forward in the background';

  @override
  String get forwardingBackgroundBody =>
      'Keeps one board connection alive with a visible Android foreground service.';

  @override
  String get forwardingConnection => 'Board connection';

  @override
  String get forwardingSendTest => 'Send a test notification';

  @override
  String get forwardingTestTitle => 'Title';

  @override
  String get forwardingTestBody => 'Text';

  @override
  String get forwardingSend => 'Send';

  @override
  String get forwardingTestShown => 'The board showed the test.';

  @override
  String get forwardingTestFiltered =>
      'The board received the test but its board-side filters hid it.';

  @override
  String get forwardingAppsHint => 'Phone-side filter: disabled apps never leave this phone.';

  @override
  String get forwardingMaskNumbers => 'Hide numbers of 4+ digits';

  @override
  String get forwardingMaskNumbersOn => 'Numbers are replaced with **** before leaving this phone';

  @override
  String get forwardingError =>
      'That step could not be completed. Check Android settings and try again.';

  @override
  String get optional => 'Optional';

  @override
  String connectError(String error) {
    return 'Could not connect: $error';
  }

  @override
  String get connectPairedPhoneDropped =>
      'The board closed the connection. This phone is already paired with it, so if the board is in pairing mode, close pairing mode on the board. Or forget the board in the phone\'s Bluetooth settings and pair again.';

  @override
  String get connectPairingFailed =>
      'Pairing did not finish. Put the board in pairing mode and tap Reconnect. When the phone asks (it may show a pairing notification), type the 6-digit code shown on the board.';

  @override
  String get noBoardsTitle => 'No boards yet';

  @override
  String get developer => 'Developer';

  @override
  String get statusAbout => 'About this board';

  @override
  String get forwardingEntryBody => 'Choose which phone notifications reach your board.';

  @override
  String get forwardingSetUp => 'Set up';

  @override
  String get forwardingSetup => 'Setup';

  @override
  String forwardingStepsDone(int done, int total) {
    return '$done of $total done';
  }

  @override
  String get forwardingSectionService => 'Forwarding';

  @override
  String get forwardingSectionApps => 'Apps on this phone';

  @override
  String get appsSearch => 'Search apps';

  @override
  String get appsNoMatch => 'No apps match your search.';

  @override
  String get demoSectionTitle => 'Try without a board';

  @override
  String get demoSectionHint =>
      'A board simulated on this phone. Explore settings, apps and notifications before you have one.';

  @override
  String get demoBoardPaper => 'Demo board: Paper';

  @override
  String get demoBoardLcd => 'Demo board: LCD';

  @override
  String get demoBanner =>
      'Demo board: simulated on this phone, no device is connected. Changes last until the app closes.';

  @override
  String get demoReceivedTitle => 'Received by the demo board';

  @override
  String demoShownCount(int count) {
    return 'Shown on the board now: $count';
  }

  @override
  String get demoNothingYetAndroid =>
      'Nothing yet. Send a test notification from Notification forwarding, or wait for a notification on this phone.';

  @override
  String get demoNothingYetIos =>
      'On iPhone a real board gets notifications from iOS directly, so the demo board receives none.';

  @override
  String get demoShown => 'Shown';

  @override
  String get demoHiddenAppPolicy => 'Hidden: app blocked';

  @override
  String get demoHiddenCategory => 'Hidden: category turned off';

  @override
  String get demoHiddenPriority => 'Hidden: below the minimum priority';

  @override
  String get demoHiddenSilent => 'Hidden: silent notification';

  @override
  String get demoHiddenQuietHours => 'Hidden: quiet hours';

  @override
  String get wifiNetworks => 'Wi-Fi networks';

  @override
  String get wifiEmpty => 'No saved networks.';

  @override
  String wifiForgetOne(String ssid) {
    return 'Forget “$ssid”?';
  }

  @override
  String wifiReplacement(String ssid) {
    return 'Saving a new network will replace “$ssid”.';
  }

  @override
  String get wifiAdd => 'Add Wi-Fi network';

  @override
  String get wifiForgetAll => 'Forget all networks';

  @override
  String get wifiForgetAllConfirm => 'Forget all Wi-Fi networks saved on this board?';

  @override
  String get wifiUnconfigured => 'Wi-Fi is not configured';

  @override
  String get wifiIdle => 'Wi-Fi is idle';

  @override
  String get wifiConnecting => 'Connecting to Wi-Fi…';

  @override
  String get wifiConnected => 'Connected to Wi-Fi';

  @override
  String get wifiAuthFailed => 'Incorrect Wi-Fi password';

  @override
  String get wifiNotFound => 'Wi-Fi network out of range';

  @override
  String get wifiNoInternet => 'Connected to Wi-Fi without internet';

  @override
  String get wifiStatusUnavailable => 'Wi-Fi status unavailable';

  @override
  String get wifiNetworkName => 'Network name (SSID)';

  @override
  String get wifiScan => 'Scan nearby networks';

  @override
  String get wifiScanMissing =>
      'Update the Android app to scan for Wi-Fi, or enter the name manually.';

  @override
  String get wifiScanTitle => 'Nearby Wi-Fi networks';

  @override
  String get wifiScanPermission =>
      'To scan, allow precise location in app settings or enter the network name manually.';

  @override
  String get wifiScanLocationOff => 'Turn on Location to scan for networks.';

  @override
  String get wifiScanWifiOff => 'Turn on Wi-Fi to scan for networks.';

  @override
  String get wifiScanEmpty => 'No networks found. Try again or enter the name manually.';

  @override
  String get wifiScanFailed => 'Couldn’t scan. Try again later or enter the name manually.';

  @override
  String get wifiPassword => 'Password';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get wifiPasswordHint => 'Leave blank for an open network';

  @override
  String wifiInvalidSsid(int max) {
    return 'Enter a network name of 1–$max bytes.';
  }

  @override
  String wifiInvalidPassword(int max) {
    return 'Use 8–$max bytes or leave the password blank.';
  }

  @override
  String get bondsEmpty => 'No paired phones.';

  @override
  String bondPhoneNumber(int number) {
    return 'Phone $number';
  }

  @override
  String get bondThisPhone => 'This phone';

  @override
  String get bondForgetThis => 'Forget this phone and disconnect?';

  @override
  String bondForgetOther(String name) {
    return 'Forget “$name” from this board?';
  }

  @override
  String get bondRemoveInSettings =>
      'This phone was forgotten. Open Android Bluetooth settings and forget the board there before pairing again.';

  @override
  String get bondThisForgotten => 'This phone was forgotten and the board disconnected.';

  @override
  String get boardManagementBusy => 'The board is busy. Try again in a moment.';

  @override
  String get boardManagementUnsupported => 'This feature is unavailable on this board.';

  @override
  String get boardManagementFailed =>
      'Could not complete the request. Check the board connection and try again.';

  @override
  String get boardManagementNotFound =>
      'This phone is no longer paired. Refresh to see the current list.';

  @override
  String get boardManagementRefresh => 'Refresh';

  @override
  String get otaTitle => 'Firmware update';

  @override
  String get otaInstalled => 'Installed';

  @override
  String get otaAvailable => 'Available';

  @override
  String get otaChecking => 'Checking for a new version…';

  @override
  String get otaCheckAgain => 'Check again';

  @override
  String otaUpdateAvailable(String version, String size) {
    return 'Version $version is available ($size).';
  }

  @override
  String get otaInstall => 'Install';

  @override
  String get otaReleaseNotes => 'Release notes';

  @override
  String get otaOpenInBrowser => 'Open in browser';

  @override
  String get otaNoBrowser => 'No app on this phone can open the link';

  @override
  String get otaNoUpdateNotNewer => 'This board already runs the newest firmware.';

  @override
  String get otaNoUpdateNoImage => 'There is no firmware for this board in the newest release.';

  @override
  String get otaNoUpdateContractMajor =>
      'The newest firmware needs a newer version of this app. Update the app first.';

  @override
  String get otaNoUpdateAppTooOld =>
      'The newest firmware needs a newer version of this app. Update the app first.';

  @override
  String get otaNoUpdateInvalid => 'The newest release could not be read. Try again later.';

  @override
  String get otaNoUpdatePrerelease => 'The newest version is a test version and is not offered.';

  @override
  String otaDownloading(String done, String total) {
    return 'Downloading $done of $total';
  }

  @override
  String otaSending(int percent) {
    return 'Sending to the board: $percent %';
  }

  @override
  String otaRemaining(String time, String rate) {
    return 'About $time left at $rate/s';
  }

  @override
  String get otaKeepOpen =>
      'Keep this screen open and the phone near the board until the update finishes.';

  @override
  String get otaLeaveBlocked => 'The update is still running. Wait until it finishes.';

  @override
  String get otaReconnecting =>
      'Connection lost. Waiting for the board to continue where it stopped…';

  @override
  String get otaFinishing => 'The board is checking the firmware…';

  @override
  String get otaLowBatteryAtFinish =>
      'The board\'s battery is too low to install the update. Plug the board in, then try again. The firmware it received is kept.';

  @override
  String get otaRetry => 'Try again';

  @override
  String get otaCancel => 'Cancel';

  @override
  String get otaRestarting => 'The board is restarting with the new firmware…';

  @override
  String get otaVerifying => 'The new firmware is starting and checking itself…';

  @override
  String otaDone(String version) {
    return 'The board now runs firmware $version.';
  }

  @override
  String get otaRolledBackResult =>
      'The new firmware failed its self-check, so the board went back to the previous version.';

  @override
  String get otaFailVersionRejected =>
      'The board refused this version: it is not newer than the one it runs.';

  @override
  String get otaFailLowBattery =>
      'The board\'s battery is too low for an update. Plug the board in and try again.';

  @override
  String get otaFailSignature =>
      'The board refused the firmware: its signature is missing or not trusted.';

  @override
  String get otaFailImage =>
      'The board refused the firmware: the file is not a valid firmware image.';

  @override
  String get otaFailTooLarge => 'The firmware is too large for this board.';

  @override
  String get otaFailBusy =>
      'The board is busy installing an update it downloaded itself. Try again after it restarts.';

  @override
  String get otaFailUnsupported => 'This board cannot be updated from the app. Update it over USB.';

  @override
  String get otaFailChecksum => 'The firmware was damaged on the way to the board. Try again.';

  @override
  String otaFailBoard(String status) {
    return 'The board refused the update ($status).';
  }

  @override
  String get otaFailNetwork =>
      'Could not reach the firmware server. Check the internet connection and try again.';

  @override
  String get otaFailNoManifest => 'No firmware release was found.';

  @override
  String get otaFailDownloadCorrupt =>
      'The downloaded firmware does not match the release. Try again.';

  @override
  String get otaFailUnsigned => 'This file is not signed firmware, so the board would refuse it.';

  @override
  String get otaFailNotImage => 'This file is not a firmware image.';

  @override
  String otaFailPhoneBattery(int level, int minimum) {
    return 'Your phone\'s battery is at $level %. Charge it to at least $minimum % or plug it in, then try again.';
  }

  @override
  String get otaFailBoardLost =>
      'The board did not reconnect in time. Check that it is on and nearby, then check its firmware version.';

  @override
  String get otaFailNoVersion => 'This file has no firmware version in it.';

  @override
  String otaBoardBattery(int level) {
    return 'Board battery: $level %';
  }

  @override
  String get otaDeveloperMode => 'Developer mode';

  @override
  String get otaDeveloperModeHint =>
      'For this app session: test versions, files from the phone, and unsigned images.';

  @override
  String get otaPickFile => 'Choose a firmware file';

  @override
  String otaLocalFile(String name) {
    return 'File: $name';
  }

  @override
  String otaLocalVersion(String version) {
    return 'Version in the file: $version';
  }

  @override
  String get otaLocalSigned => 'Signed image';

  @override
  String get otaLocalUnsigned => 'Unsigned image: a board with signature checks will refuse it.';

  @override
  String get otaLocalInvalid => 'Not a firmware image: the board will refuse it.';

  @override
  String get otaUpdateFirmwareAction => 'Update firmware';
}
