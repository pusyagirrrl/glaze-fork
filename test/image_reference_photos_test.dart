import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glaze_flutter/core/models/character.dart';
import 'package:glaze_flutter/core/models/persona.dart';
import 'package:glaze_flutter/core/services/image_storage_service.dart';
import 'package:glaze_flutter/features/image_gen/image_appearance_note.dart';
import 'package:glaze_flutter/features/image_gen/image_gen_models.dart';
import 'package:glaze_flutter/features/image_gen/services/image_gen_http.dart';
import 'package:glaze_flutter/features/image_gen/services/image_gen_service.dart';
import 'package:glaze_flutter/features/image_gen/services/image_tag_markup.dart';
import 'package:glaze_flutter/features/image_gen/services/openai_image_provider.dart';
import 'package:glaze_flutter/features/image_gen/services/reference_refusal.dart';
import 'package:glaze_flutter/features/image_gen/services/routmy_image_provider.dart';
import 'package:image/image.dart' as img;

typedef _Request = ({String path, String body});

void main() {
  late Directory dir;
  late String photo;
  late String other;
  late List<_Request> requests;

  setUp(() {
    requests = [];
    dir = Directory.systemTemp.createTempSync('refs');
    addTearDown(() => dir.deleteSync(recursive: true));
    photo = '${dir.path}/photo.jpg';
    File(photo).writeAsBytesSync(img.encodeJpg(img.Image(width: 8, height: 8)));
    other = '${dir.path}/other.png';
    File(other).writeAsBytesSync(img.encodePng(img.Image(width: 9, height: 9)));
  });

  /// A service that answers each request with the status [answer] gives it.
  Future<String> serve(int Function(_Request request) answer) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((raw) async {
      final bytes = await raw.fold(<int>[], (all, part) => all..addAll(part));
      final request = (path: raw.uri.path, body: latin1.decode(bytes));
      requests.add(request);
      raw.response
        ..statusCode = answer(request)
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'data': [
              {'b64_json': 'iVBORw0KGgo='},
            ],
          }),
        );
      await raw.response.close();
    });
    return 'http://127.0.0.1:${server.port}/v1';
  }

  bool isEdit(_Request r) => r.path.endsWith('/edits');
  bool asksFidelity(_Request r) => r.body.contains('input_fidelity');

  Future<void> draw(String endpoint, String model, {List<String>? photos}) =>
      OpenaiImageProvider().generate(
        endpoint: endpoint,
        apiKey: 'k',
        model: model,
        prompt: 'cafe',
        size: '1024x1024',
        quality: 'auto',
        referenceImages:
            photos ?? [base64Encode(File(photo).readAsBytesSync())],
      );

  group('the photos under OpenAI', () {
    test('go to edits in their real format', () async {
      await draw(await serve((_) => 200), 'gpt-image-2');
      expect(requests.single.path, '/v1/images/edits');
      expect(requests.single.body, contains('image/jpeg'));
      expect(requests.single.body, contains('reference-0.jpeg'));
      expect(asksFidelity(requests.single), isFalse);
    });

    test('go in the usual request without edits, then at once', () async {
      final endpoint = await serve((r) => isEdit(r) ? 404 : 200);
      final one = base64Encode(File(photo).readAsBytesSync());
      await draw(endpoint, 'nano-banana-3', photos: [one, one]);
      expect(requests.map(isEdit), [true, false]);
      final images = (jsonDecode(requests.last.body) as Map)['image'] as List;
      expect(images, hasLength(2));
      expect(images.first, startsWith('data:image/jpeg;base64,'));

      requests.clear();
      await draw(endpoint, 'nano-banana-3');
      expect(requests.map(isEdit), [false]);
      expect(
        (jsonDecode(requests.last.body) as Map)['image'],
        startsWith('data:image/jpeg'),
      );
    });

    test('are asked to be kept closely while the service allows it', () async {
      final endpoint = await serve((r) => asksFidelity(r) ? 400 : 200);
      await draw(endpoint, 'gpt-image-1.5');
      expect(requests.map(asksFidelity), [true, false]);
      expect(requests.every(isEdit), isTrue);
      requests.clear();
      await draw(endpoint, 'gpt-image-1.5');
      expect(requests.map(asksFidelity), [false]);
    });

    for (final status in [401, 402, 403, 429, 500]) {
      test('are not sent again after $status', () async {
        final endpoint = await serve((_) => status);
        await expectLater(
          draw(endpoint, 'gpt-image-1.5'),
          throwsA(isA<DioException>()),
        );
        expect(requests, hasLength(1));
      });
    }

    test('are refused when neither way takes them', () async {
      final endpoint = await serve((_) => 400);
      await expectLater(
        draw(endpoint, 'nano-banana-3'),
        throwsA(isA<ReferencesRefused>()),
      );
      expect(requests.map(isEdit), [true, false]);
    });
  });

  test('refused content is not asked for again', () {
    DioException error(Object data) {
      final options = RequestOptions();
      return DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 400,
          data: data,
        ),
      );
    }

    expect(refusesRequestForm(error({'error': 'unknown field'})), isTrue);
    expect(refusesRequestForm(error({'code': 'moderation_blocked'})), isFalse);
  });

  test('a photo is made smaller, never larger', () {
    (int, int) sizeOf(Uint8List bytes) {
      final picture = img.decodeImage(bytes)!;
      return (picture.width, picture.height);
    }

    Uint8List png(int w, int h) =>
        img.encodePng(img.Image(width: w, height: h));
    expect(sizeOf(shrinkReference((png(1000, 2560), 1280))!), (500, 1280));
    expect(sizeOf(shrinkReference((png(300, 200), 1280))!), (300, 200));
    expect(shrinkReference((Uint8List.fromList([1, 2]), 1280)), isNull);
    expect(ImageGenHttp.imageMimeOf(png(1, 1)), 'image/png');
  });

  group('who is in the picture', () {
    Character anna() => Character(id: 'c', name: 'Anna', avatarPath: photo);
    Persona oleg() => Persona(id: 'p', name: 'Oleg', avatarPath: other);
    const both = [
      ImagePerson(id: 'char:c', mode: ImagePersonMode.image),
      ImagePerson(id: 'persona:p', mode: ImagePersonMode.image),
    ];

    ImageGenSettings settings(
      String endpoint, {
      String model = 'gpt-image-2',
    }) => ImageGenSettings(
      enabled: true,
      useSameEndpoint: false,
      customEndpoint: endpoint,
      customModel: model,
      people: both,
    );

    Future<(String, int)> run(
      Object? people, {
      int Function(_Request)? answer,
    }) async {
      var refused = 0;
      final endpoint = await serve(answer ?? (_) => 200);
      final result = await ImageGenService(ImageStorageService(dir.path))
          .processMessageImages(
            text:
                '[IMG:GEN:${jsonEncode({'prompt': 'A cafe.', 'people': ?people})}]',
            settings: settings(endpoint),
            llmEndpoint: '',
            llmApiKey: '',
            llmModel: '',
            character: anna(),
            persona: oleg(),
            onReferencesRefused: () => refused++,
          );
      return (result, refused);
    }

    test('everyone, numbered, when the tag does not say', () async {
      await run(null);
      final body = requests.single.body;
      expect(body, contains('Reference image 1 shows "Anna".'));
      expect(body, contains('Reference image 2 shows "Oleg".'));
      expect('image[]'.allMatches(body), hasLength(2));
    });

    test('only those the tag names', () async {
      await run('user');
      final body = requests.single.body;
      expect(body, contains('Reference image 1 shows "Oleg".'));
      expect(body, isNot(contains('Anna')));
      expect('filename='.allMatches(body), hasLength(1));
    });

    test('nobody', () async {
      await run('none');
      expect(requests.single.path, '/v1/images/generations');
      expect((jsonDecode(requests.single.body) as Map)['prompt'], 'A cafe.');
    });

    test('is drawn without photos when they are refused, and said', () async {
      final (text, refused) = await run(
        null,
        answer: (r) => isEdit(r) || r.body.contains('"image"') ? 400 : 200,
      );
      expect(refused, 1);
      expect(ImageTagMarkup.extractImageResultPaths(text), hasLength(1));
      expect(requests.last.body, isNot(contains('Reference image 1')));
    });

    test('is asked of the model that writes the tag', () {
      final note = imagePeopleNote(
        settings('https://x.example'),
        character: anna(),
        persona: oleg(),
      );
      expect(note, contains('"char" is Anna'));
      expect(note, contains('"user" is Oleg'));
      expect(
        imagePeopleNote(
          settings('https://x.example', model: 'dall-e-3'),
          character: anna(),
        ),
        isEmpty,
      );
      expect(
        imagePeopleNote(
          settings('https://x.example').copyWith(people: const []),
          character: null,
        ),
        isEmpty,
      );
    });

    test('is read from the tag', () {
      expect(peopleOfImageTag(null), isNull);
      expect(peopleOfImageTag(''), isNull);
      expect(peopleOfImageTag('none'), isEmpty);
      expect(peopleOfImageTag('char, user'), {'char', 'user'});
      expect(peopleOfImageTag(const ['{{char}}', 'User']), {'char', 'user'});
      expect(peopleOfImageTag('Bob'), isNull);
    });
  });
}
