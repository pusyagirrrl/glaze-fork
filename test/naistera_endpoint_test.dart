import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glaze_flutter/features/image_gen/image_gen_models.dart';
import 'package:glaze_flutter/features/image_gen/image_gen_settings_codec.dart';
import 'package:glaze_flutter/features/image_gen/services/image_gen_connection_service.dart';
import 'package:glaze_flutter/features/image_gen/services/image_gen_dispatcher.dart';
import 'package:glaze_flutter/features/image_gen/services/naistera_image_provider.dart';

/// Part of what https://novelai.api.aniworldai.org/api/models answers.
const _aniworld = {
  'models': [
    {
      'id': 'novelai-v5-medium',
      'name': 'NovelAI Diffusion V5 Full · Medium',
      'references': false,
      'negative_prompt': true,
      'parameters': {
        'steps': {'min': 14, 'max': 14, 'default': 14},
        'sampler': {
          'choices': ['k_euler_ancestral'],
          'default': 'k_euler_ancestral',
        },
        'scale': {'min': 0, 'max': 10, 'default': 7},
        'cfg_rescale': null,
      },
    },
    {
      'id': 'qwen-image-2.1',
      'name': 'Qwen-Image-2.1',
      'references': true,
      'negative_prompt': false,
      'parameters': null,
    },
  ],
};

void main() {
  test('an address is taken in any form people paste it', () {
    const base = 'https://novelai.api.aniworldai.org';
    for (final typed in [
      base,
      ' $base/ ',
      '$base/api',
      '$base/api/generate',
      '$base/v1/',
      'novelai.api.aniworldai.org',
    ]) {
      expect(NaisteraConstants.normalizeEndpoint(typed), base, reason: typed);
    }
    expect(NaisteraConstants.normalizeEndpoint('  '), 'https://naistera.org');
  });

  test('the check, the models and the pictures all use the address', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final paths = <String>[];
    final bodies = <Map<String, dynamic>>[];
    server.listen((request) async {
      paths.add('${request.method} ${request.uri.path}');
      final raw = await utf8.decoder.bind(request).join();
      if (raw.isNotEmpty) bodies.add(jsonDecode(raw) as Map<String, dynamic>);
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({..._aniworld, 'data_url': 'data:image/png;base64,AQI='}),
      );
      await request.response.close();
    });
    final address = 'http://${server.address.host}:${server.port}';

    var settings = ImageGenSettingsCodec.fromJson(
      ImageGenSettingsCodec.toJson(
        ImageGenSettings(
          apiType: ImageGenApiType.naistera,
          naisteraApiKey: 'k',
          naisteraEndpoint: '$address/',
          naisteraNegativePrompt: 'blurry',
          naisteraGeneration: const NaisteraGenerationSettings(steps: 28),
        ),
      ),
    );
    await ImageGenConnectionService().checkConnection(
      settings: settings,
      llmEndpoint: '',
      llmApiKey: '',
    );
    final models = await NaisteraImageProvider(
      baseUrl: NaisteraConstants.normalizeEndpoint(settings.naisteraEndpoint),
    ).fetchModels(apiKey: 'k');

    Future<void> draw(String model) {
      settings = settings.copyWith(
        naisteraModels: models,
        naisteraModel: model,
      );
      return const ImageGenDispatcher().generate(
        settings: settings,
        prompt: 'a cat',
        references: const [
          {'image': 'x', 'mime': 'image/png'},
        ],
        llmEndpoint: '',
        llmApiKey: '',
      );
    }

    await draw('novelai-v5-medium');
    await draw('qwen-image-2.1');

    expect(paths, [
      'GET /api/models',
      'GET /api/models',
      'POST /api/generate',
      'POST /api/generate',
    ]);
    // The service refuses unknown fields and other step counts for Medium.
    expect(bodies.first, {
      'prompt': 'a cat',
      'aspect_ratio': '1:1',
      'model': 'novelai-v5-medium',
      'negative_prompt': 'blurry',
    });
    expect(bodies.last.keys, [
      'prompt',
      'aspect_ratio',
      'model',
      'reference_objects',
    ]);
  });
}
