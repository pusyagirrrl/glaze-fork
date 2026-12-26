import 'package:flutter_test/flutter_test.dart';
import 'package:glaze_flutter/core/models/character.dart';
import 'package:glaze_flutter/core/models/persona.dart';
import 'package:glaze_flutter/features/image_gen/image_gen_models.dart';
import 'package:glaze_flutter/features/image_gen/image_gen_notices.dart';
import 'package:glaze_flutter/features/image_gen/image_gen_people.dart';

void main() {
  const nikolai = Character(id: 'n', name: 'Nikolai', appearance: 'grey hair');
  const andrey = Character(id: 'a', name: 'Andrey');
  const alice = Persona(id: 'alice', name: 'Alice');
  const alina = Persona(id: 'alina', name: 'Alina', avatarPath: 'a.png');

  final filled = ImageGenSettings(
    apiType: ImageGenApiType.gemini,
    people: [
      ImagePerson(id: characterPersonId('n'), mode: ImagePersonMode.text),
      ImagePerson(
        id: personaPersonId('alice'),
        mode: ImagePersonMode.text,
        tags: '1girl',
      ),
    ],
  );

  List<String> keys(
    ImageGenSettings settings,
    Character character,
    Persona persona,
  ) => [
    for (final notice in imageGenNotices(
      settings,
      character: character,
      persona: persona,
    ))
      notice.key,
  ];

  test('names the one who is not set up', () {
    expect(keys(filled, nikolai, alice), isEmpty);
    expect(keys(filled, nikolai, alina), ['persona:alina']);
    expect(keys(filled, andrey, alice), ['char:a']);
  });

  test('says nothing to those who do not use it', () {
    expect(keys(const ImageGenSettings(), andrey, alina), isEmpty);
  });

  test('says nothing about someone who is sent or switched off', () {
    // The shared switch sends the avatar.
    expect(
      keys(filled.copyWith(sendUserAvatar: true), nikolai, alina),
      isEmpty,
    );
    expect(
      keys(
        filled.withPerson(
          ImagePerson(id: personaPersonId('alina'), mode: ImagePersonMode.off),
        ),
        nikolai,
        alina,
      ),
      isEmpty,
    );
    expect(
      keys(
        filled.copyWith(
          references: const [ReferenceImage(name: 'Alina', imageData: 'x')],
        ),
        nikolai,
        alina,
      ),
      isEmpty,
    );
  });

  test('names a style of the other kind', () {
    final styled = filled.copyWith(
      styles: const [
        ImageStyle(id: 's', name: 'S', format: ImageStyleFormat.tags),
      ],
      activeStyleId: 's',
    );
    expect(keys(styled, nikolai, alice), ['style:s:tags']);
    expect(
      keys(styled.copyWith(apiType: ImageGenApiType.a1111), nikolai, alice),
      isEmpty,
    );
  });
}
