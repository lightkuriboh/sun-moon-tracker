import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/feature_gate_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FeatureConfig Data Model & Enums', () {
    test('Parses FeatureState from string case-insensitively', () {
      expect(FeatureState.fromString('enabled'), FeatureState.enabled);
      expect(FeatureState.fromString('ENABLED'), FeatureState.enabled);
      expect(FeatureState.fromString('disabled'), FeatureState.disabled);
      expect(FeatureState.fromString('locked'), FeatureState.locked);
      expect(FeatureState.fromString('trial'), FeatureState.trial);
      expect(FeatureState.fromString('unknown_state'), FeatureState.enabled);
      expect(FeatureState.fromString(null), FeatureState.enabled);
    });

    test('Parses FeatureTier from string case-insensitively', () {
      expect(FeatureTier.fromString('free'), FeatureTier.free);
      expect(FeatureTier.fromString('pro'), FeatureTier.pro);
      expect(FeatureTier.fromString('premium'), FeatureTier.premium);
      expect(FeatureTier.fromString('PRO'), FeatureTier.pro);
      expect(FeatureTier.fromString(null), FeatureTier.free);
    });

    test('FeatureConfig serialization to/from JSON and copyWith', () {
      final config = FeatureConfig(
        id: 'meteor_showers',
        displayNameKey: 'feature_meteor_showers',
        category: 'celestial',
        state: FeatureState.locked,
        tier: FeatureTier.pro,
        icon: '☄️',
      );

      final json = config.toJson();
      expect(json['id'], 'meteor_showers');
      expect(json['state'], 'locked');
      expect(json['tier'], 'pro');

      final reconstructed = FeatureConfig.fromJson(json);
      expect(reconstructed.id, config.id);
      expect(reconstructed.state, FeatureState.locked);
      expect(reconstructed.tier, FeatureTier.pro);
      expect(reconstructed.icon, '☄️');

      final updated = config.copyWith(state: FeatureState.enabled);
      expect(updated.state, FeatureState.enabled);
      expect(updated.id, config.id);
    });
  });

  group('FeatureGateService & Config Sources', () {
    late FeatureGateService service;

    setUp(() {
      service = FeatureGateService();
      service.reset();
    });

    tearDown(() {
      service.reset();
    });

    test('Initializes with InMemoryConfigSource and gates properly', () async {
      final mockSource = InMemoryConfigSource({
        'sun_tracking': const FeatureConfig(
          id: 'sun_tracking',
          displayNameKey: 'feature_sun_tracking',
          category: 'celestial',
          state: FeatureState.enabled,
        ),
        'pro_tool': const FeatureConfig(
          id: 'pro_tool',
          displayNameKey: 'feature_pro_tool',
          category: 'tools',
          state: FeatureState.locked,
          tier: FeatureTier.pro,
        ),
        'beta_feature': const FeatureConfig(
          id: 'beta_feature',
          displayNameKey: 'feature_beta',
          category: 'tools',
          state: FeatureState.disabled,
        ),
      });

      await service.initialize(source: mockSource);
      expect(service.isInitialized, isTrue);

      expect(service.isEnabled('sun_tracking'), isTrue);
      expect(service.isLocked('sun_tracking'), isFalse);

      expect(service.isEnabled('pro_tool'), isFalse);
      expect(service.isLocked('pro_tool'), isTrue);

      expect(service.isEnabled('beta_feature'), isFalse);
      expect(service.isLocked('beta_feature'), isFalse);

      expect(service.isEnabled('non_existent'), isFalse);
      expect(service.isLocked('non_existent'), isFalse);
      expect(service.getFeature('non_existent'), isNull);

      final celestialFeatures = service.getByCategory('celestial');
      expect(celestialFeatures.length, 1);
      expect(celestialFeatures.first.id, 'sun_tracking');

      final allFeatures = service.getAllFeatures();
      expect(allFeatures.length, 3);
    });

    test('Allows runtime unlocking / state changes', () async {
      const initialJson = '''
      {
        "schema_version": 1,
        "features": {
          "fov_calc": {
            "id": "fov_calc",
            "display_name_key": "feature_fov_calc",
            "category": "tools",
            "state": "locked",
            "tier": "pro"
          }
        }
      }
      ''';

      await service.initialize(jsonStringOverride: initialJson);
      expect(service.isLocked('fov_calc'), isTrue);
      expect(service.isEnabled('fov_calc'), isFalse);

      // Simulate purchasing/unlocking the feature
      service.setFeatureState('fov_calc', FeatureState.enabled);
      expect(service.isLocked('fov_calc'), isFalse);
      expect(service.isEnabled('fov_calc'), isTrue);
    });

    test('OfflineJsonConfigSource loads fallback when asset path is invalid', () async {
      const invalidSource = OfflineJsonConfigSource(assetPath: 'assets/non_existent.json');
      final configs = await invalidSource.loadConfig();

      expect(configs.isNotEmpty, isTrue);
      expect(configs.containsKey('sun_tracking'), isTrue);
      expect(configs.containsKey('fov_calculator'), isTrue);
    });
  });
}
