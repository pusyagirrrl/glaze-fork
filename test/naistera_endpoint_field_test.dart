import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glaze_flutter/features/image_gen/image_gen_models.dart';
import 'package:glaze_flutter/features/image_gen/widgets/connection_fields.dart';

void main() {
  testWidgets('another address forgets the models of the old one', (
    tester,
  ) async {
    var settings = const ImageGenSettings(
      naisteraModels: [NaisteraModelInfo(id: 'novelai-v5')],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, setState) => ListView(
              children: buildNaisteraConnectionFields(
                settings,
                (next) => setState(() => settings = next),
              ),
            ),
          ),
        ),
      ),
    );
    final field = find.byType(TextField).last;
    await tester.enterText(field, 'https://naistera.org/');
    await tester.pumpAndSettle();
    expect(settings.naisteraModels, hasLength(1));

    await tester.enterText(field, 'https://novelai.api.aniworldai.org');
    await tester.pumpAndSettle();
    expect(settings.naisteraEndpoint, 'https://novelai.api.aniworldai.org');
    expect(settings.naisteraModels, isEmpty);
  });
}
