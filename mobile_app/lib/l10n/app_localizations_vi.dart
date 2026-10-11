// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appTitle => 'Stellar Vista';

  @override
  String get navArSky => 'AR Bầu trời';

  @override
  String get navEphemeris => 'Lịch thiên văn';

  @override
  String get nav3dCompass => 'La bàn 3D';

  @override
  String get navFieldKit => 'Túi đồ nghề';

  @override
  String get filterBoth => '☀️🌙 Cả hai';

  @override
  String get filterSun => '☀️ Mặt trời';

  @override
  String get filterMoon => '🌙 Mặt trăng';

  @override
  String get filterMilkyWay => '🌌 Dải Ngân Hà';

  @override
  String filterStars(int count) {
    return '✨ Chòm sao ($count)';
  }

  @override
  String get filterMeteors => '☄️ Mưa sao băng';

  @override
  String get filterComets => '💫 Sao chổi';

  @override
  String get filterChoose => 'Chọn';

  @override
  String get sunrise => 'Bình minh';

  @override
  String get sunset => 'Hoàng hôn';

  @override
  String get solarNoon => 'Chính ngọ';

  @override
  String get dayLength => 'Độ dài ngày';

  @override
  String get goldenHourMorning => 'Giờ vàng (Sáng)';

  @override
  String get goldenHourEvening => 'Giờ vàng (Chiều)';

  @override
  String get blueHourMorning => 'Giờ xanh (Sáng)';

  @override
  String get blueHourEvening => 'Giờ xanh (Tối)';

  @override
  String get civilDawn => 'Rạng đông dân dụng';

  @override
  String get civilDusk => 'Hoàng hôn dân dụng';

  @override
  String get nauticalDawn => 'Rạng đông hàng hải';

  @override
  String get nauticalDusk => 'Hoàng hôn hàng hải';

  @override
  String get astronomicalDawn => 'Rạng đông thiên văn';

  @override
  String get astronomicalDusk => 'Hoàng hôn thiên văn';

  @override
  String get moonrise => 'Trăng mọc';

  @override
  String get moonset => 'Trăng lặn';

  @override
  String get moonTransit => 'Trăng qua kinh tuyến';

  @override
  String get moonIllumination => 'Độ chiếu sáng';

  @override
  String get moonAge => 'Tuổi trăng';

  @override
  String get moonPhaseNewMoon => 'Trăng non (Sóc)';

  @override
  String get moonPhaseWaxingCrescent => 'Trăng lưỡi liềm đầu tháng';

  @override
  String get moonPhaseFirstQuarter => 'Bán nguyệt đầu tháng';

  @override
  String get moonPhaseWaxingGibbous => 'Trăng trương đầu tháng';

  @override
  String get moonPhaseFullMoon => 'Trăng tròn (Vọng)';

  @override
  String get moonPhaseWaningGibbous => 'Trăng trương cuối tháng';

  @override
  String get moonPhaseLastQuarter => 'Bán nguyệt cuối tháng';

  @override
  String get moonPhaseWaningCrescent => 'Trăng lưỡi liềm cuối tháng';

  @override
  String get photoTipGoldenHour =>
      '✨ Giờ Vàng Lý Tưởng: Ánh sáng hổ phách ấm áp với bóng đổ dài đậm chất điện ảnh.';

  @override
  String get photoTipBlueHour =>
      '🌌 Giờ Xanh Tuyệt Mỹ: Bầu trời xanh chàm kết hợp hài hòa với ánh đèn đô thị.';

  @override
  String get photoTipNightAstro =>
      '⭐ Cửa sổ chụp Thiên văn: Bầu trời đêm tĩnh mịch với độ giao thoa ánh trăng tối thiểu.';

  @override
  String get photoTipDaylight =>
      '☀️ Ban ngày rực rỡ: Độ tương phản cao, thích hợp chụp phong cảnh với kính lọc phân cực.';

  @override
  String get daysUnit => 'ngày';

  @override
  String get hoursUnit => 'giờ';

  @override
  String get minutesUnit => 'phút';

  @override
  String get fieldKitTitle => 'Túi đồ nghề dã ngoại';

  @override
  String get fovCalcTitle => 'Tính góc nhìn (FOV)';

  @override
  String get focusStackCalcTitle => 'Tính chồng nét (Focus Stack)';

  @override
  String get nightExposureCalcTitle => 'Tính phơi sáng ban đêm';

  @override
  String get ndFilterCalcTitle => 'Tính kính lọc ND';

  @override
  String get apparentSizeCalcTitle => 'Kích thước biểu kiến Mặt trăng';

  @override
  String get sunTerrainCalcTitle => 'Góc khuất địa hình & Mặt trời';

  @override
  String get distanceBearingCalcTitle => 'Khoảng cách & Phương vị';

  @override
  String get calculateBtn => 'Tính toán';

  @override
  String get resultsTitle => 'Kết quả';

  @override
  String get pressBackAgainToExit => 'Nhấn quay lại lần nữa để thoát';
}
