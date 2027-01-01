# PlateExplorer

En första Android-prototyp för lokal avläsning av svenska registreringsnummer.
Flutter visar förhandsvisning, status och senast bekräftade nummer. Kameran
startar först när du trycker på Starta kameran. Ingen historik, filskrivning av
bilder eller server behövs.

## Kör på telefon

Använd Flutter 3.50.3, JDK 21, Android SDK och en Android-telefon med
USB-felsökning aktiverad. Första bygget behöver nätåtkomst till pub.dev,
Google Maven och Gradle. ML Kits latinska OCR-modell paketeras med appen.

```sh
cd apps/mobile
flutter pub get
flutter devices
flutter run
```

Om flera enheter listas kan du välja telefonen med `flutter run -d ENHETS_ID`.

## Första testet

1. Stå stilla och rikta kameran mot ett testkort med ABC 123. Ge kamerabehörighet.
2. Kontrollera att numret bekräftas efter tre analyserade bilder i rad.
3. Prova ABC 12X och därefter ABC 12O. Det sista ska inte ersätta ABC 12X.
4. Täck kameran. Status ska återgå till sökning. Senast bekräftade nummer står kvar.
5. Prova paus, återstart, nekad behörighet och att växla till en annan app och tillbaka.
6. Jämför i dagsljus med en verklig stillastående skylt och prova sned vinkel.

## Avgränsning

CameraX levererar bildrutor till ML Kit på Android. Text per rad skickas lokalt
till Dart, där PlateReader kräver tre matchande analyser med högst 750 ms
mellan dem. Upprepade fynd av samma synliga skylt bekräftas en gång.
Ingen YOLO-detektor används ännu. Vanlig text med rätt format kan godkännas.
Ingen kontroll mot fordonsregister, landsidentifiering eller stöd för personliga
skyltar. OCR måste läsa numret på en och samma rad.

## Kod och tester

- `apps/mobile/lib/main.dart` hanterar skannervy och livscykel.
- `apps/mobile/lib/features/scanner/plate_reader.dart` innehåller format- och tidskontroller.
- `apps/mobile/android/app/src/main/kotlin/com/plateexplorer/plate_explorer/MainActivity.kt` hanterar CameraX och ML Kit.

Kör från apps/mobile med `flutter analyze` och `dart test/reader_test.dart`.
Testerna täcker textfiltrering och bildruteserier, inte kamerans optiska prestanda.
