// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Stellar Vista';

  @override
  String get navArSky => 'AR 天空视图';

  @override
  String get navEphemeris => '天文历';

  @override
  String get nav3dCompass => '3D 罗盘';

  @override
  String get navFieldKit => '实地工具包';

  @override
  String get filterBoth => '☀️🌙 两者';

  @override
  String get filterSun => '☀️ 太阳';

  @override
  String get filterMoon => '🌙 月球';

  @override
  String get filterMilkyWay => '🌌 银河';

  @override
  String filterStars(int count) {
    return '✨ 星座 ($count)';
  }

  @override
  String get filterMeteors => '☄️ 流星雨';

  @override
  String get filterComets => '💫 彗星';

  @override
  String get filterChoose => '选择';

  @override
  String get sunrise => '日出';

  @override
  String get sunset => '日落';

  @override
  String get solarNoon => '正午';

  @override
  String get dayLength => '昼长';

  @override
  String get goldenHourMorning => '晨间黄金时刻';

  @override
  String get goldenHourEvening => '傍晚黄金时刻';

  @override
  String get blueHourMorning => '晨间蓝调时刻';

  @override
  String get blueHourEvening => '傍晚蓝调时刻';

  @override
  String get civilDawn => '民用晨光';

  @override
  String get civilDusk => '民用昏影';

  @override
  String get nauticalDawn => '航海晨光';

  @override
  String get nauticalDusk => '航海昏影';

  @override
  String get astronomicalDawn => '天文晨光';

  @override
  String get astronomicalDusk => '天文昏影';

  @override
  String get moonrise => '月出';

  @override
  String get moonset => '月落';

  @override
  String get moonTransit => '月中天';

  @override
  String get moonIllumination => '月相照度';

  @override
  String get moonAge => '月龄';

  @override
  String get moonPhaseNewMoon => '新月 (朔)';

  @override
  String get moonPhaseWaxingCrescent => '蛾眉月';

  @override
  String get moonPhaseFirstQuarter => '上弦月';

  @override
  String get moonPhaseWaxingGibbous => '盈凸月';

  @override
  String get moonPhaseFullMoon => '满月 (望)';

  @override
  String get moonPhaseWaningGibbous => '亏凸月';

  @override
  String get moonPhaseLastQuarter => '下弦月';

  @override
  String get moonPhaseWaningCrescent => '残月';

  @override
  String get photoTipGoldenHour => '✨ 黄金时刻：温暖方向性琥珀色光线，伴随电影级长阴影。';

  @override
  String get photoTipBlueHour => '🌌 蓝调时刻：深邃湛蓝天空与城市地景环境光达到平衡。';

  @override
  String get photoTipNightAstro => '⭐ 天文摄影窗口：天文昏影或无月光干扰的纯净夜空。';

  @override
  String get photoTipDaylight => '☀️ 日间日光：高反差明亮光照，适合偏振风景创作。';

  @override
  String get daysUnit => '天';

  @override
  String get hoursUnit => '小时';

  @override
  String get minutesUnit => '分';

  @override
  String get fieldKitTitle => '实地工具包';

  @override
  String get fovCalcTitle => '视场 (FOV) 计算器';

  @override
  String get focusStackCalcTitle => '景深合成计算器';

  @override
  String get nightExposureCalcTitle => '星空曝光计算器';

  @override
  String get ndFilterCalcTitle => '减光镜 (ND) 计算器';

  @override
  String get apparentSizeCalcTitle => '月球视大小计算器';

  @override
  String get sunTerrainCalcTitle => '太阳与地形仰角';

  @override
  String get distanceBearingCalcTitle => '距离与方位角';

  @override
  String get calculateBtn => '计算';

  @override
  String get resultsTitle => '计算结果';

  @override
  String get pressBackAgainToExit => '再次点击返回键退出应用';

  @override
  String get compassSensorCalibration => '指南针传感器校准';

  @override
  String get wavePhoneFigure8 => '以 8 字形（∞）旋转挥动手机';

  @override
  String get figure8Instruction => '握紧手机并在空中平稳绘制无限符号（∞）5至10秒，同时在三维空间中转动手腕。';

  @override
  String get figure8Note => '💡 相机自动对焦电磁铁与金属手机壳会暂时干扰磁力计。流畅的三维旋转可重置校准球体。';

  @override
  String sensorStatus(String status) {
    return '传感器状态: $status';
  }

  @override
  String get accHigh => '高精度（已校准）';

  @override
  String get accMedium => '中等精度';

  @override
  String get accLow => '低精度（需要校准）';

  @override
  String get accUnreliable => '未校准（请挥动手机画 8 字）';

  @override
  String get calibDoneBtn => '完成';

  @override
  String get compassHeadingTrim => '指南针航向微调';

  @override
  String currentOffset(String offset) {
    return '当前偏移: $offset°';
  }

  @override
  String alignToSunAngle(String azimuth) {
    return '对齐当前航向至太阳 ($azimuth°)';
  }

  @override
  String get resetBtn => '重置';

  @override
  String get uncalibratedWave => '指南针未校准 • 点击挥动 ∞';

  @override
  String get toolFovSubtitle => '各种焦距与传感器尺寸的视场角范围';

  @override
  String get toolFocusStackSubtitle => '景深、超焦距与焦点层叠步长分布';

  @override
  String get toolNightExposureSubtitle => '避免星空拖尾的 500 法则与 NPF 精确法则';

  @override
  String get toolNdFilterSubtitle => '长曝光快门速度折算与 B 门计时';

  @override
  String get toolMoonSizeSubtitle => '感光元件成像直径与长焦画幅覆盖率';

  @override
  String get toolSunTerrainSubtitle => '山峰与地形遮挡太阳的最小仰角';

  @override
  String get toolDistanceBearingSubtitle => '地标视线测地距离与罗盘方位角';

  @override
  String get meteorRadarTitle => '☄️ 年度主要流星雨状态';

  @override
  String get meteorRadarSubtitle => 'IMO 流星雷达';

  @override
  String get cometsTitle => '💫 可观测与周期彗星';

  @override
  String get cometsSubtitle => '历表、近日点与星等';

  @override
  String get stellarsTitle => '✨ 亮星与星座';

  @override
  String get stellarsSubtitle => '摄影与导航星象';

  @override
  String get peakTonight => '🔥 今晚极大期';

  @override
  String get active => '✨ 活动中';

  @override
  String get inactive => '非活跃';

  @override
  String get aboveHorizon => '地平线以上';

  @override
  String get belowHorizon => '地平线以下';

  @override
  String get peakZhr => '极大期 ZHR';

  @override
  String get radiant => '辐射点';

  @override
  String get todayBtn => '今天';

  @override
  String get filterBarTitle => '过滤:';
}

/// The translations for Chinese, as used in China (`zh_CN`).
class AppLocalizationsZhCn extends AppLocalizationsZh {
  AppLocalizationsZhCn() : super('zh_CN');

  @override
  String get appTitle => 'Stellar Vista';

  @override
  String get navArSky => 'AR 天空视图';

  @override
  String get navEphemeris => '天文历';

  @override
  String get nav3dCompass => '3D 罗盘';

  @override
  String get navFieldKit => '实地工具包';

  @override
  String get filterBoth => '☀️🌙 两者';

  @override
  String get filterSun => '☀️ 太阳';

  @override
  String get filterMoon => '🌙 月球';

  @override
  String get filterMilkyWay => '🌌 银河';

  @override
  String filterStars(int count) {
    return '✨ 星座 ($count)';
  }

  @override
  String get filterMeteors => '☄️ 流星雨';

  @override
  String get filterComets => '💫 彗星';

  @override
  String get filterChoose => '选择';

  @override
  String get sunrise => '日出';

  @override
  String get sunset => '日落';

  @override
  String get solarNoon => '正午';

  @override
  String get dayLength => '昼长';

  @override
  String get goldenHourMorning => '晨间黄金时刻';

  @override
  String get goldenHourEvening => '傍晚黄金时刻';

  @override
  String get blueHourMorning => '晨间蓝调时刻';

  @override
  String get blueHourEvening => '傍晚蓝调时刻';

  @override
  String get civilDawn => '民用晨光';

  @override
  String get civilDusk => '民用昏影';

  @override
  String get nauticalDawn => '航海晨光';

  @override
  String get nauticalDusk => '航海昏影';

  @override
  String get astronomicalDawn => '天文晨光';

  @override
  String get astronomicalDusk => '天文昏影';

  @override
  String get moonrise => '月出';

  @override
  String get moonset => '月落';

  @override
  String get moonTransit => '月中天';

  @override
  String get moonIllumination => '月相照度';

  @override
  String get moonAge => '月龄';

  @override
  String get moonPhaseNewMoon => '新月 (朔)';

  @override
  String get moonPhaseWaxingCrescent => '蛾眉月';

  @override
  String get moonPhaseFirstQuarter => '上弦月';

  @override
  String get moonPhaseWaxingGibbous => '盈凸月';

  @override
  String get moonPhaseFullMoon => '满月 (望)';

  @override
  String get moonPhaseWaningGibbous => '亏凸月';

  @override
  String get moonPhaseLastQuarter => '下弦月';

  @override
  String get moonPhaseWaningCrescent => '残月';

  @override
  String get photoTipGoldenHour => '✨ 黄金时刻：温暖方向性琥珀色光线，伴随电影级长阴影。';

  @override
  String get photoTipBlueHour => '🌌 蓝调时刻：深邃湛蓝天空与城市地景环境光达到平衡。';

  @override
  String get photoTipNightAstro => '⭐ 天文摄影窗口：天文昏影或无月光干扰的纯净夜空。';

  @override
  String get photoTipDaylight => '☀️ 日间日光：高反差明亮光照，适合偏振风景创作。';

  @override
  String get daysUnit => '天';

  @override
  String get hoursUnit => '小时';

  @override
  String get minutesUnit => '分';

  @override
  String get fieldKitTitle => '实地工具包';

  @override
  String get fovCalcTitle => '视场 (FOV) 计算器';

  @override
  String get focusStackCalcTitle => '景深合成计算器';

  @override
  String get nightExposureCalcTitle => '星空曝光计算器';

  @override
  String get ndFilterCalcTitle => '减光镜 (ND) 计算器';

  @override
  String get apparentSizeCalcTitle => '月球视大小计算器';

  @override
  String get sunTerrainCalcTitle => '太阳与地形仰角';

  @override
  String get distanceBearingCalcTitle => '距离与方位角';

  @override
  String get calculateBtn => '计算';

  @override
  String get resultsTitle => '计算结果';

  @override
  String get pressBackAgainToExit => '再次点击返回键退出应用';

  @override
  String get compassSensorCalibration => '指南针传感器校准';

  @override
  String get wavePhoneFigure8 => '以 8 字形（∞）旋转挥动手机';

  @override
  String get figure8Instruction => '握紧手机并在空中平稳绘制无限符号（∞）5至10秒，同时在三维空间中转动手腕。';

  @override
  String get figure8Note => '💡 相机自动对焦电磁铁与金属手机壳会暂时干扰磁力计。流畅的三维旋转可重置校准球体。';

  @override
  String sensorStatus(String status) {
    return '传感器状态: $status';
  }

  @override
  String get accHigh => '高精度（已校准）';

  @override
  String get accMedium => '中等精度';

  @override
  String get accLow => '低精度（需要校准）';

  @override
  String get accUnreliable => '未校准（请挥动手机画 8 字）';

  @override
  String get calibDoneBtn => '完成';

  @override
  String get compassHeadingTrim => '指南针航向微调';

  @override
  String currentOffset(String offset) {
    return '当前偏移: $offset°';
  }

  @override
  String alignToSunAngle(String azimuth) {
    return '对齐当前航向至太阳 ($azimuth°)';
  }

  @override
  String get resetBtn => '重置';

  @override
  String get uncalibratedWave => '指南针未校准 • 点击挥动 ∞';

  @override
  String get toolFovSubtitle => '各种焦距与传感器尺寸的视场角范围';

  @override
  String get toolFocusStackSubtitle => '景深、超焦距与焦点层叠步长分布';

  @override
  String get toolNightExposureSubtitle => '避免星空拖尾的 500 法则与 NPF 精确法则';

  @override
  String get toolNdFilterSubtitle => '长曝光快门速度折算与 B 门计时';

  @override
  String get toolMoonSizeSubtitle => '感光元件成像直径与长焦画幅覆盖率';

  @override
  String get toolSunTerrainSubtitle => '山峰与地形遮挡太阳的最小仰角';

  @override
  String get toolDistanceBearingSubtitle => '地标视线测地距离与罗盘方位角';

  @override
  String get meteorRadarTitle => '☄️ 年度主要流星雨状态';

  @override
  String get meteorRadarSubtitle => 'IMO 流星雷达';

  @override
  String get cometsTitle => '💫 可观测与周期彗星';

  @override
  String get cometsSubtitle => '历表、近日点与星等';

  @override
  String get stellarsTitle => '✨ 亮星与星座';

  @override
  String get stellarsSubtitle => '摄影与导航星象';

  @override
  String get peakTonight => '🔥 今晚极大期';

  @override
  String get active => '✨ 活动中';

  @override
  String get inactive => '非活跃';

  @override
  String get aboveHorizon => '地平线以上';

  @override
  String get belowHorizon => '地平线以下';

  @override
  String get peakZhr => '极大期 ZHR';

  @override
  String get radiant => '辐射点';

  @override
  String get todayBtn => '今天';

  @override
  String get filterBarTitle => '过滤:';
}

/// The translations for Chinese, as used in Taiwan (`zh_TW`).
class AppLocalizationsZhTw extends AppLocalizationsZh {
  AppLocalizationsZhTw() : super('zh_TW');

  @override
  String get appTitle => 'Stellar Vista';

  @override
  String get navArSky => 'AR 天空視圖';

  @override
  String get navEphemeris => '天文曆';

  @override
  String get nav3dCompass => '3D 羅盤';

  @override
  String get navFieldKit => '實地工具包';

  @override
  String get filterBoth => '☀️🌙 兩者';

  @override
  String get filterSun => '☀️ 太陽';

  @override
  String get filterMoon => '🌙 月球';

  @override
  String get filterMilkyWay => '🌌 銀河';

  @override
  String filterStars(int count) {
    return '✨ 星座 ($count)';
  }

  @override
  String get filterMeteors => '☄️ 流星雨';

  @override
  String get filterComets => '💫 彗星';

  @override
  String get filterChoose => '選擇';

  @override
  String get sunrise => '日出';

  @override
  String get sunset => '日落';

  @override
  String get solarNoon => '正午';

  @override
  String get dayLength => '白晝時長';

  @override
  String get goldenHourMorning => '晨間黃金時刻';

  @override
  String get goldenHourEvening => '傍晚黃金時刻';

  @override
  String get blueHourMorning => '晨間藍調時刻';

  @override
  String get blueHourEvening => '傍晚藍調時刻';

  @override
  String get civilDawn => '民用晨光';

  @override
  String get civilDusk => '民用昏影';

  @override
  String get nauticalDawn => '航海晨光';

  @override
  String get nauticalDusk => '航海昏影';

  @override
  String get astronomicalDawn => '天文晨光';

  @override
  String get astronomicalDusk => '天文昏影';

  @override
  String get moonrise => '月出';

  @override
  String get moonset => '月落';

  @override
  String get moonTransit => '月中天';

  @override
  String get moonIllumination => '月相照明度';

  @override
  String get moonAge => '月齡';

  @override
  String get moonPhaseNewMoon => '新月 (朔)';

  @override
  String get moonPhaseWaxingCrescent => '蛾眉月';

  @override
  String get moonPhaseFirstQuarter => '上弦月';

  @override
  String get moonPhaseWaxingGibbous => '盈凸月';

  @override
  String get moonPhaseFullMoon => '滿月 (望)';

  @override
  String get moonPhaseWaningGibbous => '虧凸月';

  @override
  String get moonPhaseLastQuarter => '下弦月';

  @override
  String get moonPhaseWaningCrescent => '殘月';

  @override
  String get photoTipGoldenHour => '✨ 黃金時刻：溫暖方向性琥珀光線，伴隨電影般拉長陰影。';

  @override
  String get photoTipBlueHour => '🌌 藍調時刻：深邃湛藍天空與城市及地景環境光達到完美平衡。';

  @override
  String get photoTipNightAstro => '⭐ 天文攝影時段：天文昏影或無月光干擾的暗夜天空。';

  @override
  String get photoTipDaylight => '☀️ 日間日光：高反差對比光照，適合偏光風景創作。';

  @override
  String get daysUnit => '天';

  @override
  String get hoursUnit => '小時';

  @override
  String get minutesUnit => '分';

  @override
  String get fieldKitTitle => '實地工具包';

  @override
  String get fovCalcTitle => '視角 (FOV) 計算器';

  @override
  String get focusStackCalcTitle => '景深合成計算器';

  @override
  String get nightExposureCalcTitle => '星空曝光計算器';

  @override
  String get ndFilterCalcTitle => '減光鏡 (ND) 計算器';

  @override
  String get apparentSizeCalcTitle => '月球視大小計算器';

  @override
  String get sunTerrainCalcTitle => '太陽與地形仰角';

  @override
  String get distanceBearingCalcTitle => '距離與方位角';

  @override
  String get calculateBtn => '計算';

  @override
  String get resultsTitle => '計算結果';

  @override
  String get pressBackAgainToExit => '再次點擊返回鍵結束應用程式';

  @override
  String get compassSensorCalibration => '指南針感測器校準';

  @override
  String get wavePhoneFigure8 => '以 8 字形（∞）旋轉揮動手機';

  @override
  String get figure8Instruction => '握緊手機並在空中平穩繪製無限符號（∞）5至10秒，同時在三維空間中轉動手腕。';

  @override
  String get figure8Note => '💡 相機自動對焦電磁鐵與金屬手機殼會暫時干擾磁力計。流暢的三維旋轉可重設校準球體。';

  @override
  String sensorStatus(String status) {
    return '感測器狀態: $status';
  }

  @override
  String get accHigh => '高精度（已校準）';

  @override
  String get accMedium => '中等精度';

  @override
  String get accLow => '低精度（需要校準）';

  @override
  String get accUnreliable => '未校準（請揮動手機畫 8 字）';

  @override
  String get calibDoneBtn => '完成';

  @override
  String get compassHeadingTrim => '指南針航向微調';

  @override
  String currentOffset(String offset) {
    return '目前偏移: $offset°';
  }

  @override
  String alignToSunAngle(String azimuth) {
    return '對齊目前航向至太陽 ($azimuth°)';
  }

  @override
  String get resetBtn => '重設';

  @override
  String get uncalibratedWave => '指南針未校準 • 點擊揮動 ∞';

  @override
  String get toolFovSubtitle => '各種焦距與感光元件尺寸的視角範圍';

  @override
  String get toolFocusStackSubtitle => '景深、超焦距與焦點疊加步長分佈';

  @override
  String get toolNightExposureSubtitle => '避免星空拖尾的 500 法則與 NPF 精確法則';

  @override
  String get toolNdFilterSubtitle => '長曝光快門速度折算與 B 門計時';

  @override
  String get toolMoonSizeSubtitle => '感光元件成像直徑與長焦畫幅覆蓋率';

  @override
  String get toolSunTerrainSubtitle => '山峰與地形遮擋太陽的最小仰角';

  @override
  String get toolDistanceBearingSubtitle => '地標視線測地距離與羅盤方位角';

  @override
  String get meteorRadarTitle => '☄️ 年度主要流星雨狀態';

  @override
  String get meteorRadarSubtitle => 'IMO 流星雷達';

  @override
  String get cometsTitle => '💫 可觀測與週期彗星';

  @override
  String get cometsSubtitle => '曆表、近日點與星等';

  @override
  String get stellarsTitle => '✨ 亮星與星座';

  @override
  String get stellarsSubtitle => '攝影與導航星象';

  @override
  String get peakTonight => '🔥 今晚極大期';

  @override
  String get active => '✨ 活動中';

  @override
  String get inactive => '非活躍';

  @override
  String get aboveHorizon => '地平線以上';

  @override
  String get belowHorizon => '地平線以下';

  @override
  String get peakZhr => '極大期 ZHR';

  @override
  String get radiant => '輻射點';

  @override
  String get todayBtn => '今天';

  @override
  String get filterBarTitle => '過濾:';
}
