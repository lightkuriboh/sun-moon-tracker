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

  @override
  String get compassSensorCalibration => 'コンパスセンサーキャリブレーション';

  @override
  String get wavePhoneFigure8 => 'スマートフォンを8の字（∞）に振ってください';

  @override
  String get figure8Instruction =>
      'スマートフォンをしっかり持ち、手首を3D空間で回転させながら、空中で8の字（∞）を5〜10秒間スムーズに描いてください。';

  @override
  String get figure8Note =>
      '💡 カメラのAF磁石や金属ケースが磁気センサーに干渉することがあります。3D回転によりAndroidのキャリブレーション球がリセットされます。';

  @override
  String sensorStatus(String status) {
    return 'センサー状態: $status';
  }

  @override
  String get accHigh => '高精度（調整済）';

  @override
  String get accMedium => '中精度';

  @override
  String get accLow => '低精度（要キャリブレーション）';

  @override
  String get accUnreliable => '未調整（スマートフォンを8の字に振る）';

  @override
  String get calibDoneBtn => '完了';

  @override
  String get compassHeadingTrim => 'コンパス方位角微調整';

  @override
  String currentOffset(String offset) {
    return '現在のオフセット: $offset°';
  }

  @override
  String alignToSunAngle(String azimuth) {
    return '現在の方位を太陽に合わせる ($azimuth°)';
  }

  @override
  String get resetBtn => 'リセット';

  @override
  String get uncalibratedWave => 'コンパス未調整 • タップして8の字に振る';

  @override
  String get toolFovSubtitle => '各種焦点距離とセンサーサイズに応じた画角';

  @override
  String get toolFocusStackSubtitle => '被写界深度、過焦点距離、ステップ分布';

  @override
  String get toolNightExposureSubtitle => '星像の流れを防ぐ500ルール＆NPFルール';

  @override
  String get toolNdFilterSubtitle => 'シャッタースピード補正＆バルブ撮影タイマー';

  @override
  String get toolMoonSizeSubtitle => 'センサー上の像直径と望遠フレーム占有率';

  @override
  String get toolSunTerrainSubtitle => '山岳・地形の稜線を太陽が越える仰角';

  @override
  String get toolDistanceBearingSubtitle => 'ランドマークへの測地視線とコンパス方位角';

  @override
  String get meteorRadarTitle => '☄️ 年間主要流星群ステータス';

  @override
  String get meteorRadarSubtitle => 'IMO 流星レーダー';

  @override
  String get cometsTitle => '💫 観測可能な周期彗星';

  @override
  String get cometsSubtitle => '天体暦・近日点・等級';

  @override
  String get stellarsTitle => '✨ 主要恒星と星座';

  @override
  String get stellarsSubtitle => '撮影・航法アステリズム';

  @override
  String get peakTonight => '🔥 今夜極大';

  @override
  String get active => '✨ 活動中';

  @override
  String get inactive => '非活動';

  @override
  String get aboveHorizon => '地平線の上';

  @override
  String get belowHorizon => '地平線の下';

  @override
  String get peakZhr => '極大時ZHR';

  @override
  String get radiant => '放射点';

  @override
  String get todayBtn => '今日';

  @override
  String get filterBarTitle => '表示切替:';
}
