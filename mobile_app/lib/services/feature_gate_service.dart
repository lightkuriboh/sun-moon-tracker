import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum FeatureState {
  enabled,
  disabled,
  locked,
  trial;

  static FeatureState fromString(String? val) {
    switch (val?.toLowerCase()) {
      case 'disabled':
        return FeatureState.disabled;
      case 'locked':
        return FeatureState.locked;
      case 'trial':
        return FeatureState.trial;
      case 'enabled':
      default:
        return FeatureState.enabled;
    }
  }
}

enum FeatureTier {
  free,
  pro,
  premium;

  static FeatureTier fromString(String? val) {
    switch (val?.toLowerCase()) {
      case 'pro':
        return FeatureTier.pro;
      case 'premium':
        return FeatureTier.premium;
      case 'free':
      default:
        return FeatureTier.free;
    }
  }
}

class FeatureConfig {
  final String id;
  final String displayNameKey;
  final String category;
  final FeatureState state;
  final FeatureTier tier;
  final String icon;

  const FeatureConfig({
    required this.id,
    required this.displayNameKey,
    required this.category,
    this.state = FeatureState.enabled,
    this.tier = FeatureTier.free,
    this.icon = '✨',
  });

  factory FeatureConfig.fromJson(Map<String, dynamic> json) {
    return FeatureConfig(
      id: json['id'] as String? ?? '',
      displayNameKey: json['display_name_key'] as String? ?? '',
      category: json['category'] as String? ?? 'general',
      state: FeatureState.fromString(json['state'] as String?),
      tier: FeatureTier.fromString(json['tier'] as String?),
      icon: json['icon'] as String? ?? '✨',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'display_name_key': displayNameKey,
        'category': category,
        'state': state.name,
        'tier': tier.name,
        'icon': icon,
      };

  FeatureConfig copyWith({
    String? id,
    String? displayNameKey,
    String? category,
    FeatureState? state,
    FeatureTier? tier,
    String? icon,
  }) {
    return FeatureConfig(
      id: id ?? this.id,
      displayNameKey: displayNameKey ?? this.displayNameKey,
      category: category ?? this.category,
      state: state ?? this.state,
      tier: tier ?? this.tier,
      icon: icon ?? this.icon,
    );
  }
}

abstract class FeatureConfigSource {
  Future<Map<String, FeatureConfig>> loadConfig();
}

class OfflineJsonConfigSource implements FeatureConfigSource {
  final String assetPath;

  const OfflineJsonConfigSource({this.assetPath = 'assets/feature_config.json'});

  @override
  Future<Map<String, FeatureConfig>> loadConfig() async {
    try {
      final jsonStr = await rootBundle.loadString(assetPath);
      return parseFeatureConfigJson(jsonStr);
    } catch (_) {
      // Fallback to built-in default offline config map
      return _buildDefaultFallbackConfig();
    }
  }
}

class InMemoryConfigSource implements FeatureConfigSource {
  final Map<String, FeatureConfig> configs;

  const InMemoryConfigSource(this.configs);

  @override
  Future<Map<String, FeatureConfig>> loadConfig() async => Map.from(configs);
}

Map<String, FeatureConfig> parseFeatureConfigJson(String jsonStr) {
  final Map<String, dynamic> data = jsonDecode(jsonStr) as Map<String, dynamic>;
  final featuresMap = data['features'] as Map<String, dynamic>? ?? {};

  final result = <String, FeatureConfig>{};
  for (final entry in featuresMap.entries) {
    if (entry.value is Map<String, dynamic>) {
      result[entry.key] =
          FeatureConfig.fromJson(entry.value as Map<String, dynamic>);
    }
  }
  return result;
}

Map<String, FeatureConfig> _buildDefaultFallbackConfig() {
  const defaults = [
    FeatureConfig(id: 'sun_tracking', displayNameKey: 'feature_sun_tracking', category: 'celestial', icon: '☀️'),
    FeatureConfig(id: 'moon_tracking', displayNameKey: 'feature_moon_tracking', category: 'celestial', icon: '🌙'),
    FeatureConfig(id: 'milky_way', displayNameKey: 'feature_milky_way', category: 'celestial', icon: '🌌'),
    FeatureConfig(id: 'constellations', displayNameKey: 'feature_constellations', category: 'celestial', icon: '✨'),
    FeatureConfig(id: 'meteor_showers', displayNameKey: 'feature_meteor_showers', category: 'celestial', icon: '☄️'),
    FeatureConfig(id: 'comets', displayNameKey: 'feature_comets', category: 'celestial', icon: '💫'),
    FeatureConfig(id: 'fov_calculator', displayNameKey: 'feature_fov_calculator', category: 'tools', icon: '📐'),
    FeatureConfig(id: 'focus_stack_calculator', displayNameKey: 'feature_focus_stack_calculator', category: 'tools', icon: '🔍'),
    FeatureConfig(id: 'night_exposure_calculator', displayNameKey: 'feature_night_exposure_calculator', category: 'tools', icon: '🌟'),
    FeatureConfig(id: 'nd_filter_calculator', displayNameKey: 'feature_nd_filter_calculator', category: 'tools', icon: '🔆'),
    FeatureConfig(id: 'apparent_size_calculator', displayNameKey: 'feature_apparent_size_calculator', category: 'tools', icon: '📏'),
    FeatureConfig(id: 'sun_terrain_calculator', displayNameKey: 'feature_sun_terrain_calculator', category: 'tools', icon: '🏔️'),
    FeatureConfig(id: 'distance_bearing_calculator', displayNameKey: 'feature_distance_bearing_calculator', category: 'tools', icon: '🧭'),
  ];
  return {for (final f in defaults) f.id: f};
}

/// Service managing configurable feature toggles and paywalls.
class FeatureGateService {
  static final FeatureGateService _instance = FeatureGateService._internal();

  factory FeatureGateService() => _instance;

  FeatureGateService._internal();

  final Map<String, FeatureConfig> _features = {};
  bool _initialized = false;

  bool get isInitialized => _initialized;

  Future<void> initialize({
    FeatureConfigSource? source,
    String? jsonStringOverride,
  }) async {
    _features.clear();
    if (jsonStringOverride != null) {
      _features.addAll(parseFeatureConfigJson(jsonStringOverride));
    } else {
      final configSource = source ?? const OfflineJsonConfigSource();
      _features.addAll(await configSource.loadConfig());
    }
    _initialized = true;
  }

  bool isEnabled(String featureId) {
    final feature = _features[featureId];
    if (feature == null) return false;
    return feature.state == FeatureState.enabled;
  }

  bool isLocked(String featureId) {
    final feature = _features[featureId];
    if (feature == null) return false;
    return feature.state == FeatureState.locked;
  }

  FeatureConfig? getFeature(String featureId) => _features[featureId];

  List<FeatureConfig> getByCategory(String category) {
    return _features.values.where((f) => f.category == category).toList();
  }

  List<FeatureConfig> getAllFeatures() => _features.values.toList();

  void setFeatureState(String featureId, FeatureState state) {
    final existing = _features[featureId];
    if (existing != null) {
      _features[featureId] = existing.copyWith(state: state);
    }
  }

  @visibleForTesting
  void reset() {
    _features.clear();
    _initialized = false;
  }
}
