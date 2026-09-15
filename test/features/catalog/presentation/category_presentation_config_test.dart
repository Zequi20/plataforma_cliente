import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/catalog/presentation/config/category_presentation_config.dart';
import 'package:y4pido_app/features/catalog/domain/entities/commerce.dart';
import 'package:y4pido_app/features/catalog/presentation/models/category_option.dart';

void main() {
  test('registers the exact discovery category set from the client design', () {
    expect(
      categoryPresentationConfig.map((presentation) => presentation.label),
      [
        'Mercado',
        'Comida',
        'Helados',
        'Tiendas',
        'Bodegas',
        'Florería',
        'Hogar',
        'Farmacia',
        'Servicios',
        'Ferretería',
        'Auxilio Mecánico',
        'Gomería',
        'Corte de Césped',
        'Regalos',
      ],
    );
  });

  test('resolves known category presentation by key or alias', () {
    expect(categoryPresentationFor(' PIZZAS ')?.key, 'comida');
    expect(categoryPresentationFor('Abarrotes')?.key, 'mercado');
    expect(
      categoryPresentationIcon('Servicios'),
      Icons.miscellaneous_services_rounded,
    );
  });

  test('keeps unknown categories valid with presentation fallbacks', () {
    expect(categoryPresentationFor('Mascotas'), isNull);
    expect(categoryPresentationLabel('Mascotas'), 'Mascotas');
    expect(categoryPresentationIcon('Mascotas'), Icons.storefront_outlined);
    expect(categoryPresentationOrder('Mascotas'), 1000);
  });

  test('uses General presentation only when category metadata is empty', () {
    expect(categoryPresentationLabel(''), 'General');
    expect(categoryPresentationIcon(''), Icons.storefront_outlined);
  });

  test(
    'enriches only available categories with known and fallback visuals',
    () {
      final options = enrichWithPresentationConfig([
        const CommerceCategory(id: 'zebra', name: 'Zebra'),
        const CommerceCategory(code: 'FOOD', name: 'Comida'),
        const CommerceCategory(id: 'alpha', name: 'Alpha'),
      ]);

      expect(options.map((option) => option.functionalId), [
        'code:food',
        'id:alpha',
        'id:zebra',
      ]);
      expect(options.first.icon, Icons.local_pizza_rounded);
      expect(options.first.iconColor, Colors.deepOrange);
      expect(options.first.isKnown, isTrue);
      expect(options[1].label, 'Alpha');
      expect(options.last.label, 'Zebra');
      expect(options.last.icon, unknownCategoryPresentation.icon);
      expect(options.last.isKnown, isFalse);
      expect(options.map((option) => option.label), isNot(contains('Helados')));
    },
  );

  test(
    'adds configured visual shortcuts without changing available metadata',
    () {
      final options = enrichWithConfiguredCategoryOptions([
        const CommerceCategory(name: 'Farmacia'),
      ]);

      expect(options.map((option) => option.label), contains('Farmacia'));
      expect(options.map((option) => option.label), contains('Comida'));
      expect(options.map((option) => option.label), contains('Servicios'));
      expect(options, hasLength(categoryPresentationConfig.length));
      expect(
        options.map((option) => option.label),
        isNot(contains('Mascotas')),
      );

      final unavailableKnown = options.firstWhere(
        (option) => option.label == 'Comida',
      );
      expect(unavailableKnown.functionalId, 'presentation:comida');
      expect(unavailableKnown.icon, Icons.local_pizza_rounded);
      expect(unavailableKnown.iconColor, Colors.deepOrange);
      expect(unavailableKnown.isKnown, isTrue);
    },
  );
}
