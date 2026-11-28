import 'package:flutter_test/flutter_test.dart';
import 'package:raices_frontend/main.dart';
import 'package:raices_frontend/mock_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('muestra las secciones principales', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      RaicesApp(preferences: preferences, data: MockData(preferences)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Descubre San Lorenzo'), findsOneWidget);
    expect(find.text('Pasaporte'), findsOneWidget);
  });
}
