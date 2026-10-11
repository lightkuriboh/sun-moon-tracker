// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => 'Stellar Vista';

  @override
  String get navArSky => 'AR スカイ';

  @override
  String get navEphemeris => '天体暦';

  @override
  String get nav3dCompass => '3D コンパス';

  @override
  String get navFieldKit => 'フィールドキット';

  @override
  String get filterBoth => '☀️🌙 両方';

  @override
  String get filterSun => '☀️ 太陽';

  @override
  String get filterMoon => '🌙 月';

  @override
  String get filterMilkyWay => '🌌 天の川';

  @override
  String filterStars(int count) {
    return '✨ 星座 ($count)';
  }

  @override
  String get filterMeteors => '☄️ 流星群';

  @override
  String get filterComets => '💫 彗星';

  @override
  String get filterChoose => '選択';

  @override
  String get sunrise => '日の出';

  @override
  String get sunset => '日の入り';

  @override
  String get solarNoon => '南中時刻';

  @override
  String get dayLength => '昼の長さ';

  @override
  String get goldenHourMorning => '朝のゴールデンアワー';

  @override
  String get goldenHourEvening => '夕方のゴールデンアワー';

  @override
  String get blueHourMorning => '朝のブルーアワー';

  @override
  String get blueHourEvening => '夕方のブルーアワー';

  @override
  String get civilDawn => '市民薄明 (朝)';

  @override
  String get civilDusk => '市民薄明 (夕)';

  @override
  String get nauticalDawn => '航海薄明 (朝)';

  @override
  String get nauticalDusk => '航海薄明 (夕)';

  @override
  String get astronomicalDawn => '天文薄明 (朝)';

  @override
  String get astronomicalDusk => '天文薄明 (夕)';

  @override
  String get moonrise => '月の出';

  @override
  String get moonset => '月の入り';

  @override
  String get moonTransit => '月の南中';

  @override
  String get moonIllumination => '輝面比';

  @override
  String get moonAge => '月齢';

  @override
  String get moonPhaseNewMoon => '新月 (朔)';

  @override
  String get moonPhaseWaxingCrescent => '三日月';

  @override
  String get moonPhaseFirstQuarter => '上弦の月';

  @override
  String get moonPhaseWaxingGibbous => '十三夜';

  @override
  String get moonPhaseFullMoon => '満月 (望)';

  @override
  String get moonPhaseWaningGibbous => '寝待月';

  @override
  String get moonPhaseLastQuarter => '下弦の月';

  @override
  String get moonPhaseWaningCrescent => '有明月';

  @override
  String get photoTipGoldenHour => '✨ ゴールデンアワー：ドラマチックな長い影を伴う暖色の琥珀色の光芒線。';

  @override
  String get photoTipBlueHour => '🌌 ブルーアワー：街や景観の環境光と調和する深いインディゴブルーの空。';

  @override
  String get photoTipNightAstro => '⭐ 天体撮影ウィンドウ：月の干渉が最小限に抑えられた暗夜・天文薄明。';

  @override
  String get photoTipDaylight => '☀️ 日中日光：偏光フィルター風景撮影に最適な高コントラスト照明。';

  @override
  String get daysUnit => '日';

  @override
  String get hoursUnit => '時間';

  @override
  String get minutesUnit => '分';

  @override
  String get fieldKitTitle => 'フィールドキット';

  @override
  String get fovCalcTitle => '画角 (FOV) 計算機';

  @override
  String get focusStackCalcTitle => 'フォーカス合成計算機';

  @override
  String get nightExposureCalcTitle => '星空露光時間計算機';

  @override
  String get ndFilterCalcTitle => 'NDフィルター計算機';

  @override
  String get apparentSizeCalcTitle => '月の見かけサイズ計算機';

  @override
  String get sunTerrainCalcTitle => '地形仰角と太陽遮蔽';

  @override
  String get distanceBearingCalcTitle => '距離と方位角';

  @override
  String get calculateBtn => '計算する';

  @override
  String get resultsTitle => '計算結果';

  @override
  String get pressBackAgainToExit => 'もう一度戻るを押すと終了します';
}
