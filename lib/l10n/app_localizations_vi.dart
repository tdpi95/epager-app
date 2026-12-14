// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appTitle => 'ePager';

  @override
  String get appSettingsTitle => 'Cài đặt ứng dụng';

  @override
  String get appSettingsLanguage => 'Ngôn ngữ';

  @override
  String get appSettingsTheme => 'Giao diện';

  @override
  String get appSettingsSystem => 'Theo cài đặt điện thoại';

  @override
  String get appSettingsLight => 'Sáng';

  @override
  String get appSettingsDark => 'Tối';

  @override
  String get appSettingsLoadFailed => 'Không thể tải cài đặt ứng dụng.';

  @override
  String get appSettingsSaveFailed => 'Không thể lưu cài đặt ứng dụng. Hãy thử lại.';

  @override
  String get appSettingsRetry => 'Thử lại';

  @override
  String get devicesTitle => 'Thiết bị';

  @override
  String get knownBoards => 'Thiết bị của bạn';

  @override
  String get nearbyBoards => 'Ở gần';

  @override
  String get scan => 'Tìm';

  @override
  String get stopScan => 'Dừng';

  @override
  String get scanning => 'Đang tìm thiết bị…';

  @override
  String get noBoards => 'Hãy để thiết bị gần điện thoại rồi nhấn Tìm.';

  @override
  String get noNearbyBoards => 'Không tìm thấy thiết bị mới.';

  @override
  String get bluetoothPermissionDenied => 'Cần quyền Bluetooth để tìm thiết bị.';

  @override
  String get scanFailed => 'Không tìm được. Bluetooth đã bật chưa?';

  @override
  String get fakeBoard => 'Thiết bị giả lập (TCP)';

  @override
  String get fakeBoardAddress => 'Địa chỉ thiết bị giả lập';

  @override
  String get fakeBoardAddressHint => 'host:port';

  @override
  String get rename => 'Đổi tên';

  @override
  String get renameBoardTitle => 'Đổi tên thiết bị';

  @override
  String get boardNickname => 'Tên trong ứng dụng này';

  @override
  String boardNicknameHint(String name) {
    return 'Để trống để dùng tên $name.';
  }

  @override
  String get forget => 'Quên';

  @override
  String forgetBoardTitle(String name) {
    return 'Quên $name?';
  }

  @override
  String get forgetBoardBody =>
      'Thiết bị và thông tin ghép đôi sẽ bị xóa khỏi điện thoại này. Để ghép đôi lại, hãy chuyển thiết bị sang chế độ ghép đôi.';

  @override
  String get cancel => 'Hủy';

  @override
  String get ok => 'OK';

  @override
  String get save => 'Lưu';

  @override
  String get tabStatus => 'Trạng thái';

  @override
  String get tabSettings => 'Cài đặt';

  @override
  String get tabApps => 'Ứng dụng';

  @override
  String get phaseConnecting => 'Đang kết nối…';

  @override
  String get phaseConnected => 'Đã kết nối';

  @override
  String get phaseDisconnected => 'Đã ngắt kết nối';

  @override
  String quietRadioOffNote(String time) {
    return 'Giờ yên lặng: Bluetooth của thiết bị tắt đến $time. Bấm một phím trên thiết bị để kết nối ngay.';
  }

  @override
  String get phaseFailed => 'Kết nối thất bại';

  @override
  String get reconnect => 'Kết nối lại';

  @override
  String get disconnect => 'Ngắt kết nối';

  @override
  String compatUpdateFirmware(String version) {
    return 'Firmware của thiết bị quá cũ so với ứng dụng này (giao thức $version). Hãy cập nhật firmware. Trong lúc chờ, cài đặt chỉ xem được.';
  }

  @override
  String compatUpdateApp(String version) {
    return 'Thiết bị cần phiên bản ứng dụng mới hơn (giao thức $version). Hãy cập nhật ứng dụng ePager. Trong lúc chờ, cài đặt chỉ xem được.';
  }

  @override
  String get compatUnknown => 'Không đọc được phiên bản của thiết bị. Cài đặt chỉ xem được.';

  @override
  String get compatBoardNewer =>
      'Firmware của thiết bị mới hơn ứng dụng này. Một số tính năng có thể không hiển thị.';

  @override
  String get notConnectedHint => 'Hãy kết nối với thiết bị để xem và thay đổi mục này.';

  @override
  String get battery => 'Pin';

  @override
  String get unknown => 'Không rõ';

  @override
  String get bondedCount => 'Điện thoại đã ghép đôi';

  @override
  String get off => 'Tắt';

  @override
  String get uptime => 'Thời gian chạy';

  @override
  String get firmwareVersion => 'Firmware';

  @override
  String get contractVersion => 'Giao thức';

  @override
  String get model => 'Mẫu';

  @override
  String get variantPaper => 'Paper';

  @override
  String get variantLcd => 'LCD';

  @override
  String get variantUnknown => 'Mẫu không rõ';

  @override
  String get display => 'Màn hình';

  @override
  String displayDesc(int width, int height, String kind) {
    return '$width×$height, $kind';
  }

  @override
  String get displayEpaper => 'giấy điện tử';

  @override
  String get displayLcd => 'LCD màu';

  @override
  String get notifAndroidTitle => 'Thông báo từ điện thoại này';

  @override
  String get notifAndroidNotSetUp =>
      'Cho phép truy cập thông báo, chọn ứng dụng và bật chuyển tiếp trong nền.';

  @override
  String get notifAndroidAccessOnly =>
      'Đã cho phép truy cập thông báo. Hãy bật chuyển tiếp trong nền để thiết bị vẫn nhận thông báo khi ePager đã đóng.';

  @override
  String get notifIosTitle => 'Thông báo từ iOS';

  @override
  String get notifIosBody =>
      'Thiết bị nhận thông báo trực tiếp từ iOS; ứng dụng này không gửi thông báo. Sau khi ghép đôi, hãy cho phép thiết bị hiển thị thông báo trong cài đặt Bluetooth của iPhone.';

  @override
  String get notifUnsupported => 'Thiết bị này không hiển thị được thông báo từ điện thoại này.';

  @override
  String get sectionNotifications => 'Thông báo';

  @override
  String get sectionQuietHours => 'Giờ yên lặng';

  @override
  String get sectionClockFace => 'Đồng hồ';

  @override
  String get sectionDisplay => 'Màn hình';

  @override
  String get sectionWeather => 'Thời tiết';

  @override
  String get sectionGeneral => 'Chung';

  @override
  String get sectionOther => 'Khác';

  @override
  String get keyDefaultAppPolicy => 'Ứng dụng chưa có quy tắc';

  @override
  String get keyCategoryMask => 'Loại thông báo';

  @override
  String get keyMinPriority => 'Mức ưu tiên tối thiểu';

  @override
  String get keyShowSilent => 'Hiện thông báo im lặng';

  @override
  String get keyShowBody => 'Hiện nội dung tin nhắn';

  @override
  String get keyShowBodyHint => 'Tắt: chỉ hiện tiêu đề';

  @override
  String get keyMaskNumbers => 'Ẩn số dài';

  @override
  String get keyMaskNumbersHint => 'Hiện các số từ 4 chữ số trở lên thành **** trên mọi thông báo';

  @override
  String get keyQuietEnabled => 'Bật giờ yên lặng';

  @override
  String get keyQuietEnabledHint => 'Không hiện thông báo trong khoảng thời gian này';

  @override
  String get keyQuietStart => 'Bắt đầu';

  @override
  String get keyQuietEnd => 'Kết thúc';

  @override
  String get keyQuietRadioOff => 'Tắt Bluetooth';

  @override
  String get keyQuietRadioOffHint =>
      'Tiết kiệm pin. Thiết bị không kết nối trong giờ yên lặng; sẽ kết nối lại khi hết giờ hoặc khi bạn bấm một phím trên thiết bị';

  @override
  String get keyClockFace => 'Mặt đồng hồ';

  @override
  String get clockFaceClassic => 'Cổ điển';

  @override
  String clockFaceOptionsTitle(String face) {
    return 'Tùy chọn $face';
  }

  @override
  String get keyOrientation => 'Xoay màn hình';

  @override
  String get keyFullRefreshEvery => 'Làm mới toàn bộ sau mỗi';

  @override
  String get keyBrightness => 'Độ sáng';

  @override
  String get keyIdleDim => 'Giảm sáng màn hình sau';

  @override
  String get keyIdleDimHint => 'Khi không chạm, bấm phím hay có thông báo mới';

  @override
  String get keyIdleOff => 'Tắt màn hình sau';

  @override
  String get keyIdleOffHint => 'Chạm vào thiết bị hoặc bấm phím để bật lại';

  @override
  String get durationNever => 'Không bao giờ';

  @override
  String secondsShort(int count) {
    return '$count giây';
  }

  @override
  String minutesShort(int count) {
    return '$count phút';
  }

  @override
  String percentValue(int value) {
    return '$value%';
  }

  @override
  String get keyWeatherEnabled => 'Hiển thị thời tiết';

  @override
  String get keyWeatherCity => 'Địa điểm';

  @override
  String get keyWeatherCityHint => 'Để trống để xác định theo địa chỉ IP của mạng';

  @override
  String get keyWeatherInterval => 'Cập nhật thời tiết mỗi';

  @override
  String minutesValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count phút');
    return '$_temp0';
  }

  @override
  String fullRefreshValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count lần cập nhật');
    return '$_temp0';
  }

  @override
  String get keyLanguage => 'Ngôn ngữ của thiết bị';

  @override
  String get keyClock24h => 'Đồng hồ 24 giờ';

  @override
  String get keyTempUnit => 'Đơn vị nhiệt độ';

  @override
  String get keyUpdateAutoCheck => 'Kiểm tra cập nhật firmware hằng ngày';

  @override
  String get keyUpdateAutoCheckHint =>
      'Thiết bị kiểm tra qua Wi-Fi mỗi ngày một lần và luôn hỏi trước khi cài đặt';

  @override
  String degrees(int degrees) {
    return '$degrees°';
  }

  @override
  String get defaultPolicyAllow => 'Hiện';

  @override
  String get defaultPolicyBlock => 'Ẩn';

  @override
  String get appPolicyDefault => 'Mặc định';

  @override
  String get appPolicyAllow => 'Luôn hiện';

  @override
  String get appPolicyBlock => 'Không bao giờ hiện';

  @override
  String get priorityLow => 'Thấp';

  @override
  String get priorityNormal => 'Bình thường';

  @override
  String get priorityHigh => 'Cao';

  @override
  String get priorityUrgent => 'Khẩn cấp';

  @override
  String get tempCelsius => 'Độ C (°C)';

  @override
  String get tempFahrenheit => 'Độ F (°F)';

  @override
  String get categoryOther => 'Khác';

  @override
  String get categoryIncomingCall => 'Cuộc gọi đến';

  @override
  String get categoryMissedCall => 'Cuộc gọi nhỡ';

  @override
  String get categoryVoicemail => 'Thư thoại';

  @override
  String get categorySocial => 'Mạng xã hội';

  @override
  String get categorySchedule => 'Lịch';

  @override
  String get categoryEmail => 'Email';

  @override
  String get categoryNews => 'Tin tức';

  @override
  String get categoryHealthAndFitness => 'Sức khỏe và thể dục';

  @override
  String get categoryBusinessAndFinance => 'Kinh doanh và tài chính';

  @override
  String get categoryLocation => 'Vị trí';

  @override
  String get categoryEntertainment => 'Giải trí';

  @override
  String categoriesSummary(int count, int total) {
    return '$count/$total';
  }

  @override
  String get resetSettings => 'Khôi phục mặc định';

  @override
  String get resetConfirmTitle => 'Khôi phục tất cả cài đặt?';

  @override
  String get resetConfirmBody => 'Mọi cài đặt trên thiết bị sẽ trở về giá trị mặc định.';

  @override
  String get reset => 'Khôi phục';

  @override
  String get writeConflict => 'Cài đặt của thiết bị vừa thay đổi. Đã tải lại; hãy thử lại.';

  @override
  String writeFailed(String status) {
    return 'Thiết bị từ chối thay đổi ($status).';
  }

  @override
  String get writeFailedLink => 'Không liên lạc được với thiết bị.';

  @override
  String numberRange(int min, int max) {
    return 'Một số từ $min đến $max';
  }

  @override
  String get appsHint =>
      'Chọn ứng dụng nào được hiện trên thiết bị. \"Mặc định\" theo cài đặt \"Ứng dụng chưa có quy tắc\".';

  @override
  String get appsEmpty =>
      'Chưa có ứng dụng nào. Ứng dụng sẽ xuất hiện ở đây sau khi thiết bị nhận thông báo đầu tiên của nó.';

  @override
  String get appsForgetAll => 'Quên tất cả ứng dụng';

  @override
  String get appsForgetAllConfirm =>
      'Quên tất cả ứng dụng? Quy tắc của chúng sẽ bị xóa khỏi thiết bị.';

  @override
  String get appsSendIcons => 'Gửi biểu tượng ứng dụng';

  @override
  String get appsSendingIcons => 'Đang gửi biểu tượng ứng dụng…';

  @override
  String appsIconsFailed(String reason) {
    return 'Không gửi được biểu tượng ứng dụng ($reason).';
  }

  @override
  String get appIconOnBoard => 'Biểu tượng đã có trên thiết bị';

  @override
  String get appIconMissing => 'Chưa có biểu tượng trên thiết bị';

  @override
  String get appSourceAndroid => 'Android';

  @override
  String get appSourceIos => 'iPhone';

  @override
  String get forwardingTitle => 'Chuyển tiếp thông báo';

  @override
  String get forwardingPrivacy =>
      'Nội dung thông báo chỉ ở trên điện thoại này và bo mạch. ePager không gửi nội dung lên máy chủ hoặc ghi vào nhật ký.';

  @override
  String get forwardingBluetooth => 'Kết nối bo mạch';

  @override
  String get forwardingBluetoothBody => 'Khi quét, ePager sẽ xin các quyền Bluetooth cần thiết.';

  @override
  String get forwardingNotificationAccess => 'Quyền truy cập thông báo';

  @override
  String get forwardingNotificationAccessBody =>
      'Cho phép ePager đọc thông báo để chuyển tiếp đến bo mạch.';

  @override
  String get forwardingServiceNotification => 'Thông báo dịch vụ nền';

  @override
  String get forwardingServiceNotificationBody =>
      'Android hiển thị trạng thái cố định khi ePager duy trì kết nối bo mạch.';

  @override
  String get forwardingCompanion => 'Thiết bị đồng hành';

  @override
  String get forwardingCompanionBody =>
      'Liên kết bo mạch để Android có thể đánh thức ePager khi bo mạch ở gần.';

  @override
  String get forwardingCompanionSelectBoard =>
      'Mở bo mạch Bluetooth từ màn hình Bo mạch để liên kết tại đây.';

  @override
  String get forwardingCompanionRetry =>
      'Bo mạch chưa được liên kết. Đặt bo mạch ở gần, bật Bluetooth rồi nhấn để thử lại.';

  @override
  String get forwardingBattery => 'Tối ưu hoá pin';

  @override
  String get forwardingBatteryBody =>
      'Nếu điện thoại dừng ePager ở nền, hãy cho phép dùng pin không hạn chế trong cài đặt hệ thống.';

  @override
  String get forwardingBackground => 'Chuyển tiếp trong nền';

  @override
  String get forwardingBackgroundBody =>
      'Duy trì một kết nối bo mạch bằng dịch vụ nền trước có hiển thị của Android.';

  @override
  String get forwardingConnection => 'Kết nối bo mạch';

  @override
  String get forwardingSendTest => 'Gửi thông báo thử';

  @override
  String get forwardingTestTitle => 'Tiêu đề';

  @override
  String get forwardingTestBody => 'Nội dung';

  @override
  String get forwardingSend => 'Gửi';

  @override
  String get forwardingTestShown => 'Bo mạch đã hiển thị thông báo thử.';

  @override
  String get forwardingTestFiltered =>
      'Bo mạch đã nhận nhưng bộ lọc trên bo mạch đã ẩn thông báo thử.';

  @override
  String get forwardingAppsHint =>
      'Bộ lọc trên điện thoại: thông báo từ ứng dụng bị tắt sẽ không rời khỏi điện thoại.';

  @override
  String get forwardingMaskNumbers => 'Ẩn số từ 4 chữ số';

  @override
  String get forwardingMaskNumbersOn => 'Số được thay bằng **** trước khi rời khỏi điện thoại';

  @override
  String get forwardingError =>
      'Không thể hoàn thành bước này. Hãy kiểm tra cài đặt Android và thử lại.';

  @override
  String get optional => 'Không bắt buộc';

  @override
  String connectError(String error) {
    return 'Không kết nối được: $error';
  }

  @override
  String get connectPairedPhoneDropped =>
      'Thiết bị đã ngắt kết nối. Điện thoại này đã được ghép đôi với thiết bị, nên nếu thiết bị đang ở chế độ ghép đôi, hãy tắt chế độ ghép đôi trên thiết bị. Hoặc xoá thiết bị trong cài đặt Bluetooth của điện thoại rồi ghép đôi lại.';

  @override
  String get connectPairingFailed =>
      'Ghép đôi chưa hoàn tất. Hãy bật chế độ ghép đôi trên thiết bị rồi nhấn Kết nối lại. Khi điện thoại hỏi (có thể là một thông báo ghép đôi), hãy nhập mã 6 chữ số hiển thị trên thiết bị.';

  @override
  String get noBoardsTitle => 'Chưa có thiết bị nào';

  @override
  String get developer => 'Nhà phát triển';

  @override
  String get statusAbout => 'Thông tin thiết bị';

  @override
  String get forwardingEntryBody => 'Chọn thông báo nào từ điện thoại được gửi tới thiết bị.';

  @override
  String get forwardingSetUp => 'Thiết lập';

  @override
  String get forwardingSetup => 'Thiết lập';

  @override
  String forwardingStepsDone(int done, int total) {
    return 'Đã xong $done/$total';
  }

  @override
  String get forwardingSectionService => 'Chuyển tiếp';

  @override
  String get forwardingSectionApps => 'Ứng dụng trên điện thoại';

  @override
  String get appsSearch => 'Tìm ứng dụng';

  @override
  String get appsNoMatch => 'Không có ứng dụng nào phù hợp.';

  @override
  String get demoSectionTitle => 'Dùng thử khi chưa có thiết bị';

  @override
  String get demoSectionHint =>
      'Thiết bị giả lập ngay trên điện thoại. Hãy khám phá cài đặt, ứng dụng và thông báo trước khi có thiết bị thật.';

  @override
  String get demoBoardPaper => 'Thiết bị mẫu: Paper';

  @override
  String get demoBoardLcd => 'Thiết bị mẫu: LCD';

  @override
  String get demoBanner =>
      'Thiết bị mẫu: giả lập trên điện thoại này, không có thiết bị thật nào được kết nối. Thay đổi được giữ đến khi đóng ứng dụng.';

  @override
  String get demoReceivedTitle => 'Thiết bị mẫu đã nhận';

  @override
  String demoShownCount(int count) {
    return 'Đang hiển thị trên thiết bị: $count';
  }

  @override
  String get demoNothingYetAndroid =>
      'Chưa có gì. Hãy gửi thông báo thử trong Chuyển tiếp thông báo, hoặc chờ một thông báo đến điện thoại.';

  @override
  String get demoNothingYetIos =>
      'Trên iPhone, thiết bị thật nhận thông báo trực tiếp từ iOS, nên thiết bị mẫu không nhận được thông báo nào.';

  @override
  String get demoShown => 'Đã hiển thị';

  @override
  String get demoHiddenAppPolicy => 'Bị ẩn: ứng dụng bị chặn';

  @override
  String get demoHiddenCategory => 'Bị ẩn: loại thông báo đang tắt';

  @override
  String get demoHiddenPriority => 'Bị ẩn: dưới mức ưu tiên tối thiểu';

  @override
  String get demoHiddenSilent => 'Bị ẩn: thông báo im lặng';

  @override
  String get demoHiddenQuietHours => 'Bị ẩn: giờ yên lặng';

  @override
  String get wifiNetworks => 'Mạng Wi-Fi';

  @override
  String get wifiEmpty => 'Chưa có mạng đã lưu.';

  @override
  String wifiForgetOne(String ssid) {
    return 'Quên mạng “$ssid”?';
  }

  @override
  String wifiReplacement(String ssid) {
    return 'Lưu mạng mới sẽ thay thế mạng “$ssid”.';
  }

  @override
  String get wifiAdd => 'Thêm mạng Wi-Fi';

  @override
  String get wifiForgetAll => 'Quên tất cả mạng';

  @override
  String get wifiForgetAllConfirm => 'Quên tất cả mạng Wi-Fi đã lưu trên bảng này?';

  @override
  String get wifiUnconfigured => 'Chưa thiết lập Wi-Fi';

  @override
  String get wifiIdle => 'Wi-Fi đang chờ';

  @override
  String get wifiConnecting => 'Đang kết nối Wi-Fi…';

  @override
  String get wifiConnected => 'Đã kết nối Wi-Fi';

  @override
  String get wifiAuthFailed => 'Sai mật khẩu Wi-Fi';

  @override
  String get wifiNotFound => 'Mạng Wi-Fi ngoài vùng phủ sóng';

  @override
  String get wifiNoInternet => 'Đã kết nối Wi-Fi nhưng không có internet';

  @override
  String get wifiStatusUnavailable => 'Không có thông tin trạng thái Wi-Fi';

  @override
  String get wifiNetworkName => 'Tên mạng (SSID)';

  @override
  String get wifiScan => 'Quét Wi-Fi xung quanh';

  @override
  String get wifiScanMissing =>
      'Hãy cập nhật ứng dụng Android để quét Wi-Fi hoặc tự nhập tên mạng.';

  @override
  String get wifiScanTitle => 'Mạng Wi-Fi xung quanh';

  @override
  String get wifiScanPermission =>
      'Để quét, hãy cho phép truy cập vị trí chính xác trong cài đặt ứng dụng hoặc tự nhập tên mạng.';

  @override
  String get wifiScanLocationOff => 'Bật dịch vụ vị trí để quét mạng.';

  @override
  String get wifiScanWifiOff => 'Bật Wi-Fi để quét mạng.';

  @override
  String get wifiScanEmpty => 'Không tìm thấy mạng. Hãy thử lại hoặc tự nhập tên mạng.';

  @override
  String get wifiScanFailed => 'Không thể quét. Hãy thử lại sau hoặc tự nhập tên mạng.';

  @override
  String get wifiPassword => 'Mật khẩu';

  @override
  String get showPassword => 'Hiện mật khẩu';

  @override
  String get hidePassword => 'Ẩn mật khẩu';

  @override
  String get wifiPasswordHint => 'Để trống nếu mạng không có mật khẩu';

  @override
  String wifiInvalidSsid(int max) {
    return 'Nhập tên mạng dài 1–$max byte.';
  }

  @override
  String wifiInvalidPassword(int max) {
    return 'Dùng 8–$max byte hoặc để trống mật khẩu.';
  }

  @override
  String get bondsEmpty => 'Chưa có điện thoại ghép đôi.';

  @override
  String bondPhoneNumber(int number) {
    return 'Điện thoại $number';
  }

  @override
  String get bondThisPhone => 'Điện thoại này';

  @override
  String get bondForgetThis => 'Quên điện thoại này và ngắt kết nối?';

  @override
  String bondForgetOther(String name) {
    return 'Quên “$name” trên bảng này?';
  }

  @override
  String get bondRemoveInSettings =>
      'Bảng đã quên điện thoại này. Hãy mở cài đặt Bluetooth của Android và quên bảng ở đó trước khi ghép đôi lại.';

  @override
  String get bondThisForgotten => 'Bảng đã quên điện thoại này và ngắt kết nối.';

  @override
  String get boardManagementBusy => 'Bảng đang bận. Hãy thử lại sau giây lát.';

  @override
  String get boardManagementUnsupported => 'Tính năng này không khả dụng trên bảng này.';

  @override
  String get boardManagementFailed =>
      'Không thể hoàn tất yêu cầu. Hãy kiểm tra kết nối với bảng và thử lại.';

  @override
  String get boardManagementNotFound =>
      'Điện thoại này không còn được ghép đôi. Hãy làm mới để xem danh sách hiện tại.';

  @override
  String get boardManagementRefresh => 'Làm mới';

  @override
  String get otaTitle => 'Cập nhật firmware';

  @override
  String get otaInstalled => 'Đang dùng';

  @override
  String get otaAvailable => 'Bản mới';

  @override
  String get otaChecking => 'Đang kiểm tra phiên bản mới…';

  @override
  String get otaCheckAgain => 'Kiểm tra lại';

  @override
  String otaUpdateAvailable(String version, String size) {
    return 'Đã có phiên bản $version ($size).';
  }

  @override
  String get otaInstall => 'Cài đặt';

  @override
  String get otaReleaseNotes => 'Ghi chú phát hành';

  @override
  String get otaOpenInBrowser => 'Mở trong trình duyệt';

  @override
  String get otaNoBrowser => 'Không có ứng dụng nào trên điện thoại mở được liên kết';

  @override
  String get otaNoUpdateNotNewer => 'Bo mạch đã chạy firmware mới nhất.';

  @override
  String get otaNoUpdateNoImage => 'Bản phát hành mới nhất không có firmware cho bo mạch này.';

  @override
  String get otaNoUpdateContractMajor =>
      'Firmware mới nhất cần phiên bản ứng dụng mới hơn. Hãy cập nhật ứng dụng trước.';

  @override
  String get otaNoUpdateAppTooOld =>
      'Firmware mới nhất cần phiên bản ứng dụng mới hơn. Hãy cập nhật ứng dụng trước.';

  @override
  String get otaNoUpdateInvalid => 'Không đọc được bản phát hành mới nhất. Hãy thử lại sau.';

  @override
  String get otaNoUpdatePrerelease =>
      'Phiên bản mới nhất là bản thử nghiệm nên không được đề xuất.';

  @override
  String otaDownloading(String done, String total) {
    return 'Đang tải $done / $total';
  }

  @override
  String otaSending(int percent) {
    return 'Đang gửi đến bo mạch: $percent %';
  }

  @override
  String otaRemaining(String time, String rate) {
    return 'Còn khoảng $time, tốc độ $rate/s';
  }

  @override
  String get otaKeepOpen =>
      'Hãy giữ màn hình này mở và để điện thoại gần bo mạch cho đến khi cập nhật xong.';

  @override
  String get otaLeaveBlocked => 'Đang cập nhật. Hãy chờ đến khi xong.';

  @override
  String get otaReconnecting => 'Mất kết nối. Đang chờ bo mạch để tiếp tục từ chỗ đã dừng…';

  @override
  String get otaFinishing => 'Bo mạch đang kiểm tra firmware…';

  @override
  String get otaLowBatteryAtFinish =>
      'Pin bo mạch quá yếu để cài bản cập nhật. Hãy cắm sạc cho bo mạch rồi thử lại. Firmware đã nhận vẫn được giữ.';

  @override
  String get otaRetry => 'Thử lại';

  @override
  String get otaCancel => 'Hủy';

  @override
  String get otaRestarting => 'Bo mạch đang khởi động lại với firmware mới…';

  @override
  String get otaVerifying => 'Firmware mới đang khởi động và tự kiểm tra…';

  @override
  String otaDone(String version) {
    return 'Bo mạch đang chạy firmware $version.';
  }

  @override
  String get otaRolledBackResult =>
      'Firmware mới không qua được bước tự kiểm tra nên bo mạch đã quay về phiên bản trước.';

  @override
  String get otaFailVersionRejected =>
      'Bo mạch từ chối phiên bản này vì nó không mới hơn phiên bản đang chạy.';

  @override
  String get otaFailLowBattery =>
      'Pin bo mạch quá yếu để cập nhật. Hãy cắm sạc cho bo mạch rồi thử lại.';

  @override
  String get otaFailSignature =>
      'Bo mạch từ chối firmware: thiếu chữ ký hoặc chữ ký không được tin cậy.';

  @override
  String get otaFailImage => 'Bo mạch từ chối firmware: tệp không phải ảnh firmware hợp lệ.';

  @override
  String get otaFailTooLarge => 'Firmware quá lớn cho bo mạch này.';

  @override
  String get otaFailBusy =>
      'Bo mạch đang cài bản cập nhật tự tải về. Hãy thử lại sau khi bo mạch khởi động lại.';

  @override
  String get otaFailUnsupported =>
      'Không thể cập nhật bo mạch này từ ứng dụng. Hãy cập nhật qua USB.';

  @override
  String get otaFailChecksum => 'Firmware bị hỏng trên đường gửi đến bo mạch. Hãy thử lại.';

  @override
  String otaFailBoard(String status) {
    return 'Bo mạch từ chối bản cập nhật ($status).';
  }

  @override
  String get otaFailNetwork =>
      'Không kết nối được máy chủ firmware. Hãy kiểm tra Internet rồi thử lại.';

  @override
  String get otaFailNoManifest => 'Không tìm thấy bản phát hành firmware nào.';

  @override
  String get otaFailDownloadCorrupt => 'Firmware tải về không khớp với bản phát hành. Hãy thử lại.';

  @override
  String get otaFailUnsigned => 'Tệp này không phải firmware đã ký nên bo mạch sẽ từ chối.';

  @override
  String get otaFailNotImage => 'Tệp này không phải ảnh firmware.';

  @override
  String otaFailPhoneBattery(int level, int minimum) {
    return 'Pin điện thoại còn $level %. Hãy sạc lên ít nhất $minimum % hoặc cắm sạc rồi thử lại.';
  }

  @override
  String get otaFailBoardLost =>
      'Bo mạch không kết nối lại kịp. Hãy kiểm tra bo mạch đang bật và ở gần, rồi xem lại phiên bản firmware.';

  @override
  String get otaFailNoVersion => 'Tệp này không chứa phiên bản firmware.';

  @override
  String otaBoardBattery(int level) {
    return 'Pin bo mạch: $level %';
  }

  @override
  String get otaDeveloperMode => 'Chế độ nhà phát triển';

  @override
  String get otaDeveloperModeHint =>
      'Trong phiên dùng ứng dụng này: bản thử nghiệm, tệp trên điện thoại và ảnh chưa ký.';

  @override
  String get otaPickFile => 'Chọn tệp firmware';

  @override
  String otaLocalFile(String name) {
    return 'Tệp: $name';
  }

  @override
  String otaLocalVersion(String version) {
    return 'Phiên bản trong tệp: $version';
  }

  @override
  String get otaLocalSigned => 'Ảnh đã ký';

  @override
  String get otaLocalUnsigned => 'Ảnh chưa ký: bo mạch có kiểm tra chữ ký sẽ từ chối.';

  @override
  String get otaLocalInvalid => 'Không phải ảnh firmware: bo mạch sẽ từ chối.';

  @override
  String get otaUpdateFirmwareAction => 'Cập nhật firmware';
}
