import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('vi')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'ePager'**
  String get appTitle;

  /// No description provided for @appSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'App settings'**
  String get appSettingsTitle;

  /// No description provided for @appSettingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get appSettingsLanguage;

  /// No description provided for @appSettingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get appSettingsTheme;

  /// No description provided for @appSettingsSystem.
  ///
  /// In en, this message translates to:
  /// **'Use phone settings'**
  String get appSettingsSystem;

  /// No description provided for @appSettingsLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get appSettingsLight;

  /// No description provided for @appSettingsDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get appSettingsDark;

  /// No description provided for @appSettingsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load app settings.'**
  String get appSettingsLoadFailed;

  /// No description provided for @appSettingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save app settings. Try again.'**
  String get appSettingsSaveFailed;

  /// No description provided for @appSettingsRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get appSettingsRetry;

  /// No description provided for @devicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Boards'**
  String get devicesTitle;

  /// No description provided for @knownBoards.
  ///
  /// In en, this message translates to:
  /// **'Your boards'**
  String get knownBoards;

  /// No description provided for @nearbyBoards.
  ///
  /// In en, this message translates to:
  /// **'Nearby'**
  String get nearbyBoards;

  /// No description provided for @scan.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get scan;

  /// No description provided for @stopScan.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopScan;

  /// No description provided for @scanning.
  ///
  /// In en, this message translates to:
  /// **'Looking for boards…'**
  String get scanning;

  /// No description provided for @noBoards.
  ///
  /// In en, this message translates to:
  /// **'Keep your board close to the phone and tap Scan.'**
  String get noBoards;

  /// No description provided for @noNearbyBoards.
  ///
  /// In en, this message translates to:
  /// **'No new boards found.'**
  String get noNearbyBoards;

  /// No description provided for @bluetoothPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth permission is needed to find boards.'**
  String get bluetoothPermissionDenied;

  /// No description provided for @scanFailed.
  ///
  /// In en, this message translates to:
  /// **'Scanning failed. Is Bluetooth on?'**
  String get scanFailed;

  /// No description provided for @fakeBoard.
  ///
  /// In en, this message translates to:
  /// **'Fake board (TCP)'**
  String get fakeBoard;

  /// No description provided for @fakeBoardAddress.
  ///
  /// In en, this message translates to:
  /// **'Fake board address'**
  String get fakeBoardAddress;

  /// No description provided for @fakeBoardAddressHint.
  ///
  /// In en, this message translates to:
  /// **'host:port'**
  String get fakeBoardAddressHint;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @renameBoardTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename board'**
  String get renameBoardTitle;

  /// No description provided for @boardNickname.
  ///
  /// In en, this message translates to:
  /// **'Name in this app'**
  String get boardNickname;

  /// No description provided for @boardNicknameHint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to use {name}.'**
  String boardNicknameHint(String name);

  /// No description provided for @forget.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get forget;

  /// No description provided for @forgetBoardTitle.
  ///
  /// In en, this message translates to:
  /// **'Forget {name}?'**
  String forgetBoardTitle(String name);

  /// No description provided for @forgetBoardBody.
  ///
  /// In en, this message translates to:
  /// **'The board and its pairing are removed from this phone. To pair again, put the board in pairing mode.'**
  String get forgetBoardBody;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @tabStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get tabStatus;

  /// No description provided for @tabSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get tabSettings;

  /// No description provided for @tabApps.
  ///
  /// In en, this message translates to:
  /// **'Apps'**
  String get tabApps;

  /// No description provided for @phaseConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get phaseConnecting;

  /// No description provided for @phaseConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get phaseConnected;

  /// No description provided for @phaseDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get phaseDisconnected;

  /// No description provided for @quietRadioOffNote.
  ///
  /// In en, this message translates to:
  /// **'Quiet hours: the board\'s Bluetooth is off until {time}. Press a key on the board to connect now.'**
  String quietRadioOffNote(String time);

  /// No description provided for @phaseFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get phaseFailed;

  /// No description provided for @reconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get reconnect;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @compatUpdateFirmware.
  ///
  /// In en, this message translates to:
  /// **'This board\'s firmware is too old for this app (protocol {version}). Update the board\'s firmware. Until then, settings are read-only.'**
  String compatUpdateFirmware(String version);

  /// No description provided for @compatUpdateApp.
  ///
  /// In en, this message translates to:
  /// **'This board needs a newer version of the app (protocol {version}). Update the ePager app. Until then, settings are read-only.'**
  String compatUpdateApp(String version);

  /// No description provided for @compatUnknown.
  ///
  /// In en, this message translates to:
  /// **'This board\'s version could not be read. Settings are read-only.'**
  String get compatUnknown;

  /// No description provided for @compatBoardNewer.
  ///
  /// In en, this message translates to:
  /// **'The board\'s firmware is newer than this app. Some features may not be shown.'**
  String get compatBoardNewer;

  /// No description provided for @notConnectedHint.
  ///
  /// In en, this message translates to:
  /// **'Connect to the board to see and change this.'**
  String get notConnectedHint;

  /// No description provided for @battery.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get battery;

  /// No description provided for @unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get unknown;

  /// No description provided for @bondedCount.
  ///
  /// In en, this message translates to:
  /// **'Paired phones'**
  String get bondedCount;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @uptime.
  ///
  /// In en, this message translates to:
  /// **'Running for'**
  String get uptime;

  /// No description provided for @firmwareVersion.
  ///
  /// In en, this message translates to:
  /// **'Firmware'**
  String get firmwareVersion;

  /// No description provided for @contractVersion.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get contractVersion;

  /// No description provided for @model.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get model;

  /// No description provided for @variantPaper.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get variantPaper;

  /// No description provided for @variantLcd.
  ///
  /// In en, this message translates to:
  /// **'LCD'**
  String get variantLcd;

  /// No description provided for @variantUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown model'**
  String get variantUnknown;

  /// No description provided for @display.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get display;

  /// No description provided for @displayDesc.
  ///
  /// In en, this message translates to:
  /// **'{width}×{height}, {kind}'**
  String displayDesc(int width, int height, String kind);

  /// No description provided for @displayEpaper.
  ///
  /// In en, this message translates to:
  /// **'e-paper'**
  String get displayEpaper;

  /// No description provided for @displayLcd.
  ///
  /// In en, this message translates to:
  /// **'colour LCD'**
  String get displayLcd;

  /// No description provided for @notifAndroidTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications from this phone'**
  String get notifAndroidTitle;

  /// No description provided for @notifAndroidNotSetUp.
  ///
  /// In en, this message translates to:
  /// **'Allow notification access, choose apps and turn on background forwarding.'**
  String get notifAndroidNotSetUp;

  /// No description provided for @notifAndroidAccessOnly.
  ///
  /// In en, this message translates to:
  /// **'Notification access is allowed. Turn on background forwarding so the board keeps getting notifications while ePager is closed.'**
  String get notifAndroidAccessOnly;

  /// No description provided for @notifIosTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications from iOS'**
  String get notifIosTitle;

  /// No description provided for @notifIosBody.
  ///
  /// In en, this message translates to:
  /// **'The board receives notifications from iOS directly; this app does not send them. After pairing, allow the board to show notifications in the iPhone\'s Bluetooth settings.'**
  String get notifIosBody;

  /// No description provided for @notifUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This board cannot show notifications from this phone.'**
  String get notifUnsupported;

  /// No description provided for @sectionNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get sectionNotifications;

  /// No description provided for @sectionQuietHours.
  ///
  /// In en, this message translates to:
  /// **'Quiet hours'**
  String get sectionQuietHours;

  /// No description provided for @sectionClockFace.
  ///
  /// In en, this message translates to:
  /// **'Clock'**
  String get sectionClockFace;

  /// No description provided for @sectionDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get sectionDisplay;

  /// No description provided for @sectionWeather.
  ///
  /// In en, this message translates to:
  /// **'Weather'**
  String get sectionWeather;

  /// No description provided for @sectionGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get sectionGeneral;

  /// No description provided for @sectionOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get sectionOther;

  /// No description provided for @keyDefaultAppPolicy.
  ///
  /// In en, this message translates to:
  /// **'Apps without a rule'**
  String get keyDefaultAppPolicy;

  /// No description provided for @keyCategoryMask.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get keyCategoryMask;

  /// No description provided for @keyMinPriority.
  ///
  /// In en, this message translates to:
  /// **'Minimum priority'**
  String get keyMinPriority;

  /// No description provided for @keyShowSilent.
  ///
  /// In en, this message translates to:
  /// **'Show silent notifications'**
  String get keyShowSilent;

  /// No description provided for @keyShowBody.
  ///
  /// In en, this message translates to:
  /// **'Show message text'**
  String get keyShowBody;

  /// No description provided for @keyShowBodyHint.
  ///
  /// In en, this message translates to:
  /// **'Off: title only'**
  String get keyShowBodyHint;

  /// No description provided for @keyMaskNumbers.
  ///
  /// In en, this message translates to:
  /// **'Hide long numbers'**
  String get keyMaskNumbers;

  /// No description provided for @keyMaskNumbersHint.
  ///
  /// In en, this message translates to:
  /// **'Shows numbers of 4 or more digits as **** on every notification'**
  String get keyMaskNumbersHint;

  /// No description provided for @keyQuietEnabled.
  ///
  /// In en, this message translates to:
  /// **'Use quiet hours'**
  String get keyQuietEnabled;

  /// No description provided for @keyQuietEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'No notifications are shown during this time'**
  String get keyQuietEnabledHint;

  /// No description provided for @keyQuietStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get keyQuietStart;

  /// No description provided for @keyQuietEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get keyQuietEnd;

  /// No description provided for @keyQuietRadioOff.
  ///
  /// In en, this message translates to:
  /// **'Turn Bluetooth off'**
  String get keyQuietRadioOff;

  /// No description provided for @keyQuietRadioOffHint.
  ///
  /// In en, this message translates to:
  /// **'Saves battery. The board is not connected during quiet hours; it connects again when they end or when you press a key on it'**
  String get keyQuietRadioOffHint;

  /// No description provided for @keyClockFace.
  ///
  /// In en, this message translates to:
  /// **'Clock face'**
  String get keyClockFace;

  /// No description provided for @clockFaceClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get clockFaceClassic;

  /// No description provided for @clockFaceOptionsTitle.
  ///
  /// In en, this message translates to:
  /// **'{face} options'**
  String clockFaceOptionsTitle(String face);

  /// No description provided for @keyOrientation.
  ///
  /// In en, this message translates to:
  /// **'Rotation'**
  String get keyOrientation;

  /// No description provided for @keyFullRefreshEvery.
  ///
  /// In en, this message translates to:
  /// **'Full refresh every'**
  String get keyFullRefreshEvery;

  /// No description provided for @keyBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get keyBrightness;

  /// No description provided for @keyIdleDim.
  ///
  /// In en, this message translates to:
  /// **'Dim screen after'**
  String get keyIdleDim;

  /// No description provided for @keyIdleDimHint.
  ///
  /// In en, this message translates to:
  /// **'Without a touch, key press or new notification'**
  String get keyIdleDimHint;

  /// No description provided for @keyIdleOff.
  ///
  /// In en, this message translates to:
  /// **'Turn screen off after'**
  String get keyIdleOff;

  /// No description provided for @keyIdleOffHint.
  ///
  /// In en, this message translates to:
  /// **'Touch the board or press a key to wake it'**
  String get keyIdleOffHint;

  /// No description provided for @durationNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get durationNever;

  /// No description provided for @secondsShort.
  ///
  /// In en, this message translates to:
  /// **'{count} s'**
  String secondsShort(int count);

  /// No description provided for @minutesShort.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String minutesShort(int count);

  /// No description provided for @percentValue.
  ///
  /// In en, this message translates to:
  /// **'{value}%'**
  String percentValue(int value);

  /// No description provided for @keyWeatherEnabled.
  ///
  /// In en, this message translates to:
  /// **'Show weather'**
  String get keyWeatherEnabled;

  /// No description provided for @keyWeatherCity.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get keyWeatherCity;

  /// No description provided for @keyWeatherCityHint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to locate by the network\'s IP address'**
  String get keyWeatherCityHint;

  /// No description provided for @keyWeatherInterval.
  ///
  /// In en, this message translates to:
  /// **'Update weather every'**
  String get keyWeatherInterval;

  /// No description provided for @minutesValue.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute} other{{count} minutes}}'**
  String minutesValue(int count);

  /// No description provided for @fullRefreshValue.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{update} other{{count} updates}}'**
  String fullRefreshValue(int count);

  /// No description provided for @keyLanguage.
  ///
  /// In en, this message translates to:
  /// **'Board language'**
  String get keyLanguage;

  /// No description provided for @keyClock24h.
  ///
  /// In en, this message translates to:
  /// **'24-hour clock'**
  String get keyClock24h;

  /// No description provided for @keyTempUnit.
  ///
  /// In en, this message translates to:
  /// **'Temperature unit'**
  String get keyTempUnit;

  /// No description provided for @keyUpdateAutoCheck.
  ///
  /// In en, this message translates to:
  /// **'Check for firmware updates daily'**
  String get keyUpdateAutoCheck;

  /// No description provided for @keyUpdateAutoCheckHint.
  ///
  /// In en, this message translates to:
  /// **'The board checks over Wi-Fi once a day and always asks before installing'**
  String get keyUpdateAutoCheckHint;

  /// No description provided for @degrees.
  ///
  /// In en, this message translates to:
  /// **'{degrees}°'**
  String degrees(int degrees);

  /// No description provided for @defaultPolicyAllow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get defaultPolicyAllow;

  /// No description provided for @defaultPolicyBlock.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get defaultPolicyBlock;

  /// No description provided for @appPolicyDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get appPolicyDefault;

  /// No description provided for @appPolicyAllow.
  ///
  /// In en, this message translates to:
  /// **'Always show'**
  String get appPolicyAllow;

  /// No description provided for @appPolicyBlock.
  ///
  /// In en, this message translates to:
  /// **'Never show'**
  String get appPolicyBlock;

  /// No description provided for @priorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get priorityLow;

  /// No description provided for @priorityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get priorityNormal;

  /// No description provided for @priorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get priorityHigh;

  /// No description provided for @priorityUrgent.
  ///
  /// In en, this message translates to:
  /// **'Urgent'**
  String get priorityUrgent;

  /// No description provided for @tempCelsius.
  ///
  /// In en, this message translates to:
  /// **'Celsius (°C)'**
  String get tempCelsius;

  /// No description provided for @tempFahrenheit.
  ///
  /// In en, this message translates to:
  /// **'Fahrenheit (°F)'**
  String get tempFahrenheit;

  /// No description provided for @categoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get categoryOther;

  /// No description provided for @categoryIncomingCall.
  ///
  /// In en, this message translates to:
  /// **'Incoming calls'**
  String get categoryIncomingCall;

  /// No description provided for @categoryMissedCall.
  ///
  /// In en, this message translates to:
  /// **'Missed calls'**
  String get categoryMissedCall;

  /// No description provided for @categoryVoicemail.
  ///
  /// In en, this message translates to:
  /// **'Voicemail'**
  String get categoryVoicemail;

  /// No description provided for @categorySocial.
  ///
  /// In en, this message translates to:
  /// **'Social'**
  String get categorySocial;

  /// No description provided for @categorySchedule.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get categorySchedule;

  /// No description provided for @categoryEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get categoryEmail;

  /// No description provided for @categoryNews.
  ///
  /// In en, this message translates to:
  /// **'News'**
  String get categoryNews;

  /// No description provided for @categoryHealthAndFitness.
  ///
  /// In en, this message translates to:
  /// **'Health and fitness'**
  String get categoryHealthAndFitness;

  /// No description provided for @categoryBusinessAndFinance.
  ///
  /// In en, this message translates to:
  /// **'Business and finance'**
  String get categoryBusinessAndFinance;

  /// No description provided for @categoryLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get categoryLocation;

  /// No description provided for @categoryEntertainment.
  ///
  /// In en, this message translates to:
  /// **'Entertainment'**
  String get categoryEntertainment;

  /// No description provided for @categoriesSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} of {total}'**
  String categoriesSummary(int count, int total);

  /// No description provided for @resetSettings.
  ///
  /// In en, this message translates to:
  /// **'Reset to defaults'**
  String get resetSettings;

  /// No description provided for @resetConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset all settings?'**
  String get resetConfirmTitle;

  /// No description provided for @resetConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Every setting on the board goes back to its default.'**
  String get resetConfirmBody;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @writeConflict.
  ///
  /// In en, this message translates to:
  /// **'The board\'s settings changed meanwhile. They were reloaded; please try again.'**
  String get writeConflict;

  /// No description provided for @writeFailed.
  ///
  /// In en, this message translates to:
  /// **'The board refused the change ({status}).'**
  String writeFailed(String status);

  /// No description provided for @writeFailedLink.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the board.'**
  String get writeFailedLink;

  /// No description provided for @numberRange.
  ///
  /// In en, this message translates to:
  /// **'A number from {min} to {max}'**
  String numberRange(int min, int max);

  /// No description provided for @appsHint.
  ///
  /// In en, this message translates to:
  /// **'Choose which apps the board shows. \"Default\" follows the setting \"Apps without a rule\".'**
  String get appsHint;

  /// No description provided for @appsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No apps yet. An app appears here after the board receives its first notification.'**
  String get appsEmpty;

  /// No description provided for @appsForgetAll.
  ///
  /// In en, this message translates to:
  /// **'Forget all apps'**
  String get appsForgetAll;

  /// No description provided for @appsForgetAllConfirm.
  ///
  /// In en, this message translates to:
  /// **'Forget all apps? Their rules are removed from the board.'**
  String get appsForgetAllConfirm;

  /// No description provided for @appsSendIcons.
  ///
  /// In en, this message translates to:
  /// **'Send app icons'**
  String get appsSendIcons;

  /// No description provided for @appsSendingIcons.
  ///
  /// In en, this message translates to:
  /// **'Sending app icons…'**
  String get appsSendingIcons;

  /// No description provided for @appsIconsFailed.
  ///
  /// In en, this message translates to:
  /// **'App icons could not be sent ({reason}).'**
  String appsIconsFailed(String reason);

  /// No description provided for @appIconOnBoard.
  ///
  /// In en, this message translates to:
  /// **'Icon on the board'**
  String get appIconOnBoard;

  /// No description provided for @appIconMissing.
  ///
  /// In en, this message translates to:
  /// **'No icon on the board yet'**
  String get appIconMissing;

  /// No description provided for @appSourceAndroid.
  ///
  /// In en, this message translates to:
  /// **'Android'**
  String get appSourceAndroid;

  /// No description provided for @appSourceIos.
  ///
  /// In en, this message translates to:
  /// **'iPhone'**
  String get appSourceIos;

  /// No description provided for @forwardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Notification forwarding'**
  String get forwardingTitle;

  /// No description provided for @forwardingPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Notification content stays on this phone and your board. ePager does not send it to a server or write it to logs.'**
  String get forwardingPrivacy;

  /// No description provided for @forwardingBluetooth.
  ///
  /// In en, this message translates to:
  /// **'Connect a board'**
  String get forwardingBluetooth;

  /// No description provided for @forwardingBluetoothBody.
  ///
  /// In en, this message translates to:
  /// **'Scanning asks for the Bluetooth permissions ePager needs.'**
  String get forwardingBluetoothBody;

  /// No description provided for @forwardingNotificationAccess.
  ///
  /// In en, this message translates to:
  /// **'Notification access'**
  String get forwardingNotificationAccess;

  /// No description provided for @forwardingNotificationAccessBody.
  ///
  /// In en, this message translates to:
  /// **'Allow ePager to read notifications so it can forward them.'**
  String get forwardingNotificationAccessBody;

  /// No description provided for @forwardingServiceNotification.
  ///
  /// In en, this message translates to:
  /// **'Background-service notification'**
  String get forwardingServiceNotification;

  /// No description provided for @forwardingServiceNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'Android shows a persistent status while ePager keeps the board connected.'**
  String get forwardingServiceNotificationBody;

  /// No description provided for @forwardingCompanion.
  ///
  /// In en, this message translates to:
  /// **'Companion device'**
  String get forwardingCompanion;

  /// No description provided for @forwardingCompanionBody.
  ///
  /// In en, this message translates to:
  /// **'Associate the board so Android can wake ePager when it is nearby.'**
  String get forwardingCompanionBody;

  /// No description provided for @forwardingCompanionSelectBoard.
  ///
  /// In en, this message translates to:
  /// **'Open your Bluetooth board from the Boards screen to link it here.'**
  String get forwardingCompanionSelectBoard;

  /// No description provided for @forwardingCompanionRetry.
  ///
  /// In en, this message translates to:
  /// **'The board wasn’t linked. Keep it nearby with Bluetooth on, then tap to try again.'**
  String get forwardingCompanionRetry;

  /// No description provided for @forwardingBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery optimisation'**
  String get forwardingBattery;

  /// No description provided for @forwardingBatteryBody.
  ///
  /// In en, this message translates to:
  /// **'If your phone stops ePager in the background, allow unrestricted battery use in system settings.'**
  String get forwardingBatteryBody;

  /// No description provided for @forwardingBackground.
  ///
  /// In en, this message translates to:
  /// **'Forward in the background'**
  String get forwardingBackground;

  /// No description provided for @forwardingBackgroundBody.
  ///
  /// In en, this message translates to:
  /// **'Keeps one board connection alive with a visible Android foreground service.'**
  String get forwardingBackgroundBody;

  /// No description provided for @forwardingConnection.
  ///
  /// In en, this message translates to:
  /// **'Board connection'**
  String get forwardingConnection;

  /// No description provided for @forwardingSendTest.
  ///
  /// In en, this message translates to:
  /// **'Send a test notification'**
  String get forwardingSendTest;

  /// No description provided for @forwardingTestTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get forwardingTestTitle;

  /// No description provided for @forwardingTestBody.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get forwardingTestBody;

  /// No description provided for @forwardingSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get forwardingSend;

  /// No description provided for @forwardingTestShown.
  ///
  /// In en, this message translates to:
  /// **'The board showed the test.'**
  String get forwardingTestShown;

  /// No description provided for @forwardingTestFiltered.
  ///
  /// In en, this message translates to:
  /// **'The board received the test but its board-side filters hid it.'**
  String get forwardingTestFiltered;

  /// No description provided for @forwardingAppsHint.
  ///
  /// In en, this message translates to:
  /// **'Phone-side filter: disabled apps never leave this phone.'**
  String get forwardingAppsHint;

  /// No description provided for @forwardingMaskNumbers.
  ///
  /// In en, this message translates to:
  /// **'Hide numbers of 4+ digits'**
  String get forwardingMaskNumbers;

  /// No description provided for @forwardingMaskNumbersOn.
  ///
  /// In en, this message translates to:
  /// **'Numbers are replaced with **** before leaving this phone'**
  String get forwardingMaskNumbersOn;

  /// No description provided for @forwardingError.
  ///
  /// In en, this message translates to:
  /// **'That step could not be completed. Check Android settings and try again.'**
  String get forwardingError;

  /// No description provided for @optional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get optional;

  /// No description provided for @connectError.
  ///
  /// In en, this message translates to:
  /// **'Could not connect: {error}'**
  String connectError(String error);

  /// No description provided for @connectPairedPhoneDropped.
  ///
  /// In en, this message translates to:
  /// **'The board closed the connection. This phone is already paired with it, so if the board is in pairing mode, close pairing mode on the board. Or forget the board in the phone\'s Bluetooth settings and pair again.'**
  String get connectPairedPhoneDropped;

  /// No description provided for @connectPairingFailed.
  ///
  /// In en, this message translates to:
  /// **'Pairing did not finish. Put the board in pairing mode and tap Reconnect. When the phone asks (it may show a pairing notification), type the 6-digit code shown on the board.'**
  String get connectPairingFailed;

  /// No description provided for @noBoardsTitle.
  ///
  /// In en, this message translates to:
  /// **'No boards yet'**
  String get noBoardsTitle;

  /// No description provided for @developer.
  ///
  /// In en, this message translates to:
  /// **'Developer'**
  String get developer;

  /// No description provided for @statusAbout.
  ///
  /// In en, this message translates to:
  /// **'About this board'**
  String get statusAbout;

  /// No description provided for @forwardingEntryBody.
  ///
  /// In en, this message translates to:
  /// **'Choose which phone notifications reach your board.'**
  String get forwardingEntryBody;

  /// No description provided for @forwardingSetUp.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get forwardingSetUp;

  /// No description provided for @forwardingSetup.
  ///
  /// In en, this message translates to:
  /// **'Setup'**
  String get forwardingSetup;

  /// No description provided for @forwardingStepsDone.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} done'**
  String forwardingStepsDone(int done, int total);

  /// No description provided for @forwardingSectionService.
  ///
  /// In en, this message translates to:
  /// **'Forwarding'**
  String get forwardingSectionService;

  /// No description provided for @forwardingSectionApps.
  ///
  /// In en, this message translates to:
  /// **'Apps on this phone'**
  String get forwardingSectionApps;

  /// No description provided for @appsSearch.
  ///
  /// In en, this message translates to:
  /// **'Search apps'**
  String get appsSearch;

  /// No description provided for @appsNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No apps match your search.'**
  String get appsNoMatch;

  /// No description provided for @demoSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Try without a board'**
  String get demoSectionTitle;

  /// No description provided for @demoSectionHint.
  ///
  /// In en, this message translates to:
  /// **'A board simulated on this phone. Explore settings, apps and notifications before you have one.'**
  String get demoSectionHint;

  /// No description provided for @demoBoardPaper.
  ///
  /// In en, this message translates to:
  /// **'Demo board: Paper'**
  String get demoBoardPaper;

  /// No description provided for @demoBoardLcd.
  ///
  /// In en, this message translates to:
  /// **'Demo board: LCD'**
  String get demoBoardLcd;

  /// No description provided for @demoBanner.
  ///
  /// In en, this message translates to:
  /// **'Demo board: simulated on this phone, no device is connected. Changes last until the app closes.'**
  String get demoBanner;

  /// No description provided for @demoReceivedTitle.
  ///
  /// In en, this message translates to:
  /// **'Received by the demo board'**
  String get demoReceivedTitle;

  /// No description provided for @demoShownCount.
  ///
  /// In en, this message translates to:
  /// **'Shown on the board now: {count}'**
  String demoShownCount(int count);

  /// No description provided for @demoNothingYetAndroid.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet. Send a test notification from Notification forwarding, or wait for a notification on this phone.'**
  String get demoNothingYetAndroid;

  /// No description provided for @demoNothingYetIos.
  ///
  /// In en, this message translates to:
  /// **'On iPhone a real board gets notifications from iOS directly, so the demo board receives none.'**
  String get demoNothingYetIos;

  /// No description provided for @demoShown.
  ///
  /// In en, this message translates to:
  /// **'Shown'**
  String get demoShown;

  /// No description provided for @demoHiddenAppPolicy.
  ///
  /// In en, this message translates to:
  /// **'Hidden: app blocked'**
  String get demoHiddenAppPolicy;

  /// No description provided for @demoHiddenCategory.
  ///
  /// In en, this message translates to:
  /// **'Hidden: category turned off'**
  String get demoHiddenCategory;

  /// No description provided for @demoHiddenPriority.
  ///
  /// In en, this message translates to:
  /// **'Hidden: below the minimum priority'**
  String get demoHiddenPriority;

  /// No description provided for @demoHiddenSilent.
  ///
  /// In en, this message translates to:
  /// **'Hidden: silent notification'**
  String get demoHiddenSilent;

  /// No description provided for @demoHiddenQuietHours.
  ///
  /// In en, this message translates to:
  /// **'Hidden: quiet hours'**
  String get demoHiddenQuietHours;

  /// No description provided for @wifiNetworks.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi networks'**
  String get wifiNetworks;

  /// No description provided for @wifiEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved networks.'**
  String get wifiEmpty;

  /// No description provided for @wifiForgetOne.
  ///
  /// In en, this message translates to:
  /// **'Forget “{ssid}”?'**
  String wifiForgetOne(String ssid);

  /// No description provided for @wifiReplacement.
  ///
  /// In en, this message translates to:
  /// **'Saving a new network will replace “{ssid}”.'**
  String wifiReplacement(String ssid);

  /// No description provided for @wifiAdd.
  ///
  /// In en, this message translates to:
  /// **'Add Wi-Fi network'**
  String get wifiAdd;

  /// No description provided for @wifiForgetAll.
  ///
  /// In en, this message translates to:
  /// **'Forget all networks'**
  String get wifiForgetAll;

  /// No description provided for @wifiForgetAllConfirm.
  ///
  /// In en, this message translates to:
  /// **'Forget all Wi-Fi networks saved on this board?'**
  String get wifiForgetAllConfirm;

  /// No description provided for @wifiUnconfigured.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi is not configured'**
  String get wifiUnconfigured;

  /// No description provided for @wifiIdle.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi is idle'**
  String get wifiIdle;

  /// No description provided for @wifiConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to Wi-Fi…'**
  String get wifiConnecting;

  /// No description provided for @wifiConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected to Wi-Fi'**
  String get wifiConnected;

  /// No description provided for @wifiAuthFailed.
  ///
  /// In en, this message translates to:
  /// **'Incorrect Wi-Fi password'**
  String get wifiAuthFailed;

  /// No description provided for @wifiNotFound.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi network out of range'**
  String get wifiNotFound;

  /// No description provided for @wifiNoInternet.
  ///
  /// In en, this message translates to:
  /// **'Connected to Wi-Fi without internet'**
  String get wifiNoInternet;

  /// No description provided for @wifiStatusUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi status unavailable'**
  String get wifiStatusUnavailable;

  /// No description provided for @wifiNetworkName.
  ///
  /// In en, this message translates to:
  /// **'Network name (SSID)'**
  String get wifiNetworkName;

  /// No description provided for @wifiScan.
  ///
  /// In en, this message translates to:
  /// **'Scan nearby networks'**
  String get wifiScan;

  /// No description provided for @wifiScanMissing.
  ///
  /// In en, this message translates to:
  /// **'Update the Android app to scan for Wi-Fi, or enter the name manually.'**
  String get wifiScanMissing;

  /// No description provided for @wifiScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Nearby Wi-Fi networks'**
  String get wifiScanTitle;

  /// No description provided for @wifiScanPermission.
  ///
  /// In en, this message translates to:
  /// **'To scan, allow precise location in app settings or enter the network name manually.'**
  String get wifiScanPermission;

  /// No description provided for @wifiScanLocationOff.
  ///
  /// In en, this message translates to:
  /// **'Turn on Location to scan for networks.'**
  String get wifiScanLocationOff;

  /// No description provided for @wifiScanWifiOff.
  ///
  /// In en, this message translates to:
  /// **'Turn on Wi-Fi to scan for networks.'**
  String get wifiScanWifiOff;

  /// No description provided for @wifiScanEmpty.
  ///
  /// In en, this message translates to:
  /// **'No networks found. Try again or enter the name manually.'**
  String get wifiScanEmpty;

  /// No description provided for @wifiScanFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t scan. Try again later or enter the name manually.'**
  String get wifiScanFailed;

  /// No description provided for @wifiPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get wifiPassword;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @wifiPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank for an open network'**
  String get wifiPasswordHint;

  /// No description provided for @wifiInvalidSsid.
  ///
  /// In en, this message translates to:
  /// **'Enter a network name of 1–{max} bytes.'**
  String wifiInvalidSsid(int max);

  /// No description provided for @wifiInvalidPassword.
  ///
  /// In en, this message translates to:
  /// **'Use 8–{max} bytes or leave the password blank.'**
  String wifiInvalidPassword(int max);

  /// No description provided for @bondsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No paired phones.'**
  String get bondsEmpty;

  /// No description provided for @bondPhoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Phone {number}'**
  String bondPhoneNumber(int number);

  /// No description provided for @bondThisPhone.
  ///
  /// In en, this message translates to:
  /// **'This phone'**
  String get bondThisPhone;

  /// No description provided for @bondForgetThis.
  ///
  /// In en, this message translates to:
  /// **'Forget this phone and disconnect?'**
  String get bondForgetThis;

  /// No description provided for @bondForgetOther.
  ///
  /// In en, this message translates to:
  /// **'Forget “{name}” from this board?'**
  String bondForgetOther(String name);

  /// No description provided for @bondRemoveInSettings.
  ///
  /// In en, this message translates to:
  /// **'This phone was forgotten. Open Android Bluetooth settings and forget the board there before pairing again.'**
  String get bondRemoveInSettings;

  /// No description provided for @bondThisForgotten.
  ///
  /// In en, this message translates to:
  /// **'This phone was forgotten and the board disconnected.'**
  String get bondThisForgotten;

  /// No description provided for @boardManagementBusy.
  ///
  /// In en, this message translates to:
  /// **'The board is busy. Try again in a moment.'**
  String get boardManagementBusy;

  /// No description provided for @boardManagementUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This feature is unavailable on this board.'**
  String get boardManagementUnsupported;

  /// No description provided for @boardManagementFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the request. Check the board connection and try again.'**
  String get boardManagementFailed;

  /// No description provided for @boardManagementNotFound.
  ///
  /// In en, this message translates to:
  /// **'This phone is no longer paired. Refresh to see the current list.'**
  String get boardManagementNotFound;

  /// No description provided for @boardManagementRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get boardManagementRefresh;

  /// No description provided for @otaTitle.
  ///
  /// In en, this message translates to:
  /// **'Firmware update'**
  String get otaTitle;

  /// No description provided for @otaInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get otaInstalled;

  /// No description provided for @otaAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get otaAvailable;

  /// No description provided for @otaChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking for a new version…'**
  String get otaChecking;

  /// No description provided for @otaCheckAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get otaCheckAgain;

  /// No description provided for @otaUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available ({size}).'**
  String otaUpdateAvailable(String version, String size);

  /// No description provided for @otaInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get otaInstall;

  /// No description provided for @otaReleaseNotes.
  ///
  /// In en, this message translates to:
  /// **'Release notes'**
  String get otaReleaseNotes;

  /// No description provided for @otaOpenInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open in browser'**
  String get otaOpenInBrowser;

  /// No description provided for @otaNoBrowser.
  ///
  /// In en, this message translates to:
  /// **'No app on this phone can open the link'**
  String get otaNoBrowser;

  /// No description provided for @otaNoUpdateNotNewer.
  ///
  /// In en, this message translates to:
  /// **'This board already runs the newest firmware.'**
  String get otaNoUpdateNotNewer;

  /// No description provided for @otaNoUpdateNoImage.
  ///
  /// In en, this message translates to:
  /// **'There is no firmware for this board in the newest release.'**
  String get otaNoUpdateNoImage;

  /// No description provided for @otaNoUpdateContractMajor.
  ///
  /// In en, this message translates to:
  /// **'The newest firmware needs a newer version of this app. Update the app first.'**
  String get otaNoUpdateContractMajor;

  /// No description provided for @otaNoUpdateAppTooOld.
  ///
  /// In en, this message translates to:
  /// **'The newest firmware needs a newer version of this app. Update the app first.'**
  String get otaNoUpdateAppTooOld;

  /// No description provided for @otaNoUpdateInvalid.
  ///
  /// In en, this message translates to:
  /// **'The newest release could not be read. Try again later.'**
  String get otaNoUpdateInvalid;

  /// No description provided for @otaNoUpdatePrerelease.
  ///
  /// In en, this message translates to:
  /// **'The newest version is a test version and is not offered.'**
  String get otaNoUpdatePrerelease;

  /// No description provided for @otaDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {done} of {total}'**
  String otaDownloading(String done, String total);

  /// No description provided for @otaSending.
  ///
  /// In en, this message translates to:
  /// **'Sending to the board: {percent} %'**
  String otaSending(int percent);

  /// No description provided for @otaRemaining.
  ///
  /// In en, this message translates to:
  /// **'About {time} left at {rate}/s'**
  String otaRemaining(String time, String rate);

  /// No description provided for @otaKeepOpen.
  ///
  /// In en, this message translates to:
  /// **'Keep this screen open and the phone near the board until the update finishes.'**
  String get otaKeepOpen;

  /// No description provided for @otaLeaveBlocked.
  ///
  /// In en, this message translates to:
  /// **'The update is still running. Wait until it finishes.'**
  String get otaLeaveBlocked;

  /// No description provided for @otaReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Connection lost. Waiting for the board to continue where it stopped…'**
  String get otaReconnecting;

  /// No description provided for @otaFinishing.
  ///
  /// In en, this message translates to:
  /// **'The board is checking the firmware…'**
  String get otaFinishing;

  /// No description provided for @otaLowBatteryAtFinish.
  ///
  /// In en, this message translates to:
  /// **'The board\'s battery is too low to install the update. Plug the board in, then try again. The firmware it received is kept.'**
  String get otaLowBatteryAtFinish;

  /// No description provided for @otaRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get otaRetry;

  /// No description provided for @otaCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get otaCancel;

  /// No description provided for @otaRestarting.
  ///
  /// In en, this message translates to:
  /// **'The board is restarting with the new firmware…'**
  String get otaRestarting;

  /// No description provided for @otaVerifying.
  ///
  /// In en, this message translates to:
  /// **'The new firmware is starting and checking itself…'**
  String get otaVerifying;

  /// No description provided for @otaDone.
  ///
  /// In en, this message translates to:
  /// **'The board now runs firmware {version}.'**
  String otaDone(String version);

  /// No description provided for @otaRolledBackResult.
  ///
  /// In en, this message translates to:
  /// **'The new firmware failed its self-check, so the board went back to the previous version.'**
  String get otaRolledBackResult;

  /// No description provided for @otaFailVersionRejected.
  ///
  /// In en, this message translates to:
  /// **'The board refused this version: it is not newer than the one it runs.'**
  String get otaFailVersionRejected;

  /// No description provided for @otaFailLowBattery.
  ///
  /// In en, this message translates to:
  /// **'The board\'s battery is too low for an update. Plug the board in and try again.'**
  String get otaFailLowBattery;

  /// No description provided for @otaFailSignature.
  ///
  /// In en, this message translates to:
  /// **'The board refused the firmware: its signature is missing or not trusted.'**
  String get otaFailSignature;

  /// No description provided for @otaFailImage.
  ///
  /// In en, this message translates to:
  /// **'The board refused the firmware: the file is not a valid firmware image.'**
  String get otaFailImage;

  /// No description provided for @otaFailTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The firmware is too large for this board.'**
  String get otaFailTooLarge;

  /// No description provided for @otaFailBusy.
  ///
  /// In en, this message translates to:
  /// **'The board is busy installing an update it downloaded itself. Try again after it restarts.'**
  String get otaFailBusy;

  /// No description provided for @otaFailUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This board cannot be updated from the app. Update it over USB.'**
  String get otaFailUnsupported;

  /// No description provided for @otaFailChecksum.
  ///
  /// In en, this message translates to:
  /// **'The firmware was damaged on the way to the board. Try again.'**
  String get otaFailChecksum;

  /// No description provided for @otaFailBoard.
  ///
  /// In en, this message translates to:
  /// **'The board refused the update ({status}).'**
  String otaFailBoard(String status);

  /// No description provided for @otaFailNetwork.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the firmware server. Check the internet connection and try again.'**
  String get otaFailNetwork;

  /// No description provided for @otaFailNoManifest.
  ///
  /// In en, this message translates to:
  /// **'No firmware release was found.'**
  String get otaFailNoManifest;

  /// No description provided for @otaFailDownloadCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The downloaded firmware does not match the release. Try again.'**
  String get otaFailDownloadCorrupt;

  /// No description provided for @otaFailUnsigned.
  ///
  /// In en, this message translates to:
  /// **'This file is not signed firmware, so the board would refuse it.'**
  String get otaFailUnsigned;

  /// No description provided for @otaFailNotImage.
  ///
  /// In en, this message translates to:
  /// **'This file is not a firmware image.'**
  String get otaFailNotImage;

  /// No description provided for @otaFailPhoneBattery.
  ///
  /// In en, this message translates to:
  /// **'Your phone\'s battery is at {level} %. Charge it to at least {minimum} % or plug it in, then try again.'**
  String otaFailPhoneBattery(int level, int minimum);

  /// No description provided for @otaFailBoardLost.
  ///
  /// In en, this message translates to:
  /// **'The board did not reconnect in time. Check that it is on and nearby, then check its firmware version.'**
  String get otaFailBoardLost;

  /// No description provided for @otaFailNoVersion.
  ///
  /// In en, this message translates to:
  /// **'This file has no firmware version in it.'**
  String get otaFailNoVersion;

  /// No description provided for @otaBoardBattery.
  ///
  /// In en, this message translates to:
  /// **'Board battery: {level} %'**
  String otaBoardBattery(int level);

  /// No description provided for @otaDeveloperMode.
  ///
  /// In en, this message translates to:
  /// **'Developer mode'**
  String get otaDeveloperMode;

  /// No description provided for @otaDeveloperModeHint.
  ///
  /// In en, this message translates to:
  /// **'For this app session: test versions, files from the phone, and unsigned images.'**
  String get otaDeveloperModeHint;

  /// No description provided for @otaPickFile.
  ///
  /// In en, this message translates to:
  /// **'Choose a firmware file'**
  String get otaPickFile;

  /// No description provided for @otaLocalFile.
  ///
  /// In en, this message translates to:
  /// **'File: {name}'**
  String otaLocalFile(String name);

  /// No description provided for @otaLocalVersion.
  ///
  /// In en, this message translates to:
  /// **'Version in the file: {version}'**
  String otaLocalVersion(String version);

  /// No description provided for @otaLocalSigned.
  ///
  /// In en, this message translates to:
  /// **'Signed image'**
  String get otaLocalSigned;

  /// No description provided for @otaLocalUnsigned.
  ///
  /// In en, this message translates to:
  /// **'Unsigned image: a board with signature checks will refuse it.'**
  String get otaLocalUnsigned;

  /// No description provided for @otaLocalInvalid.
  ///
  /// In en, this message translates to:
  /// **'Not a firmware image: the board will refuse it.'**
  String get otaLocalInvalid;

  /// No description provided for @otaUpdateFirmwareAction.
  ///
  /// In en, this message translates to:
  /// **'Update firmware'**
  String get otaUpdateFirmwareAction;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'vi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
