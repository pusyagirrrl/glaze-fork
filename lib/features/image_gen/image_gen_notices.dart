import 'package:easy_localization/easy_localization.dart';

import '../../core/models/character.dart';
import '../../core/models/persona.dart';
import 'image_gen_capabilities.dart';
import 'image_gen_models.dart';
import 'image_gen_people.dart';

/// Something about the next picture the user may not expect. [key] is the same
/// for as long as it is the same thing.
typedef ImageGenNotice = ({String key, String text});

/// What to tell the user before a picture of [character] and [persona] is
/// drawn: the active style is not for this model, or someone was not set up.
List<ImageGenNotice> imageGenNotices(
  ImageGenSettings settings, {
  Character? character,
  Persona? persona,
}) {
  final takesImages = providerMaxReferences(settings) > 0;
  final style = settings.activeStyle;
  return [
    if (style != null && !imageStyleFits(settings, style))
      (
        key: 'style:${style.id}:${style.format.name}',
        text: 'imggen_style_misfit_notice'.tr(args: [style.name]),
      ),
    if (character != null &&
        settings.isForgotten(
          id: characterPersonId(character.id),
          name: character.name,
          mode: settings.characterMode(character.id, takesImages: takesImages),
          hasAvatar: (character.avatarPath ?? '').isNotEmpty,
          own: character.appearance,
          charId: character.id,
        ))
      (
        key: characterPersonId(character.id),
        text: 'imggen_person_forgotten'.tr(args: [character.name]),
      ),
    if (persona != null &&
        settings.isForgotten(
          id: personaPersonId(persona.id),
          name: persona.name,
          mode: settings.personaMode(persona.id, takesImages: takesImages),
          hasAvatar: (persona.avatarPath ?? '').isNotEmpty,
          own: settings.person(personaPersonId(persona.id)).appearance,
          charId: character?.id,
        ))
      (
        key: personaPersonId(persona.id),
        text: 'imggen_person_forgotten'.tr(args: [persona.name]),
      ),
  ];
}
