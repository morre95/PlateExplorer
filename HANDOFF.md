# PlateExplorer – överlämning till Codex CLI

Uppdaterad 2027-01-01. Arbeta i `~/dart/PlateExplorer` och kommunicera på svenska.

## Nästa uppgift

Testa den bakre mobilkameran mot en riktig, stillastående svensk registreringsskylt. Båda ONNX-modellerna har körts på telefonen med syntetiska bilder. Kontrollera särskilt att ramen ligger rätt i den levande förhandsvisningen och att numret bekräftas. Vänta med design, poäng, databas, konton, molntjänster och iOS tills kameratestet är gjort.

## Börja i rätt repo

- Den första Android-prototypen finns i `8d37069`. Läs aktuellt git-status för arbetet med ONNX.
- **PlateExplorer.patch är redan applicerad.** Verifierat med `git apply --reverse --check`. Applicera den inte igen. Läs aktuellt git-status innan du ändrar något. Bevara lokala ändringar och LICENSE. Undvik reset, clean och att skapa om projektet.
- Den gamla Codex-arbetskopian har en lokal Git-remote. Använd den bara som referens. Hämta inte in dess genererade byggfiler eller tillfälliga SDK-sökvägar.

## Körordning

Kör kommandona stegvis och lös första konkreta felet. Läs eventuella lokala AGENTS.md.

```bash
cd ~/dart/PlateExplorer
git status --short --branch --untracked-files=all
cd apps/mobile
flutter --version
flutter doctor -v
flutter devices
flutter pub get
flutter analyze
dart test/reader_test.dart
flutter test
flutter build apk --debug
```

Om en fysisk Android-telefon är ansluten och godkänd för USB-felsökning, kör `flutter run -d ENHETS_ID` med dess ID från `flutter devices`. Om telefon saknas, slutför ändå APK-bygget och rapportera filens sökväg. Markera kameratest som återstående.

Första bygget kräver nätåtkomst för beroenden och GitHub Releases. Gradle hämtar och SHA-256-kontrollerar två ONNX-filer i `build/app/generated/plateAssets/models/`. De följer med i APK:n. Efter `flutter clean` hämtas de igen. På denna dator användes `ANDROID_HOME` och `ANDROID_SDK_ROOT` satta till `$HOME/Android/Sdk`, JDK 21 för fristående Gradle och Android Studios JBR 25 för Flutter.

## Verifierat hittills

- Flutter 3.50.3, Dart 3.14.3. `flutter doctor -v`, `flutter analyze`, `dart test/reader_test.dart` och `flutter test` gick igenom. Fem Dart-tester. Flutter varnar för att den befintliga Kotlin-pluginen behöver migreras inför framtida versioner.
- Debug-APK byggd i `apps/mobile/build/app/outputs/flutter-apk/app-debug.apk`. Appen installerades och startades via `flutter run` på Samsung SM-S921B, Android 17 (API 37). Kameran startas manuellt. Även releasebygget för ARM64 gick igenom. Projektet använder ännu debugnyckeln även för release.
- Android Lint rapporterade 0 fel och 9 varningar om beroendeversioner, en äldre resurskatalog och förslag på Kotlin-funktioner. Båda APK-filerna innehöll rätt ONNX-filer enligt SHA-256.
- Tre instrumenterade tester gick igenom på samma telefon. Tolv syntetiska bilder med ABC 123 eller ABC 12X i tre storlekar och fyra rotationer gav korrekt text. Detekterad ruta täckte över 95 % av skyltens yta och skärningsarean delad med unionens area (IoU) var över 0,75. Tom bild och vanlig text gav inga detektioner. Testerna använder bitmapp i minnet och kräver ingen kamerabehörighet. Kör om med `./gradlew :app:connectedDebugAndroidTest` från `apps/mobile/android`.
- Under jämförelsen tog YOLOv9-t 512 och OCR cirka 130 ms per syntetisk bild efter uppvärmning. 416 var snabbare men gav vidare rutor. Verklig tid från kamerabild till bekräftelse är ännu okänd.

## Kodkarta

Alla sökvägar nedan utgår från `apps/mobile`.

- `lib/main.dart` – Flutter-vy, start/paus, kamerabehörighet, livscykel, senast bekräftad skylt. AndroidView och MethodChannel använder `plate_explorer/camera`.
- `android/app/src/main/kotlin/com/plateexplorer/plate_explorer/MainActivity.kt` – behörigheter, CameraX 1.6.2, bakre kamera, analys på separat tråd och ramar via sensorns koordinater till PreviewView. Högst cirka åtta analyser per sekund. Skickar text, detektionsstatus, vy-id och monoton tid till Dart även när ingen skylt finns.
- `PlateScanner.kt` i samma paket – ONNX Runtime 1.28.0, YOLOv9-t 512 med inbyggd NMS och FastPlateOCR CCT-S v2 Global. Detektion från 0,25. Upp till fyra utsnitt från originalbilden per analys. OCR kräver minst 0,5 per teckenposition. Bildstorlek, färgordning och alfabet är kopplade till de valda modellfilerna.
- `android/app/src/androidTest/kotlin/com/plateexplorer/plate_explorer/PlateScannerTest.kt` – verkliga modellkörningar på syntetiskt underlag.
- `lib/features/scanner/plate_reader.dart` – standardformat ABC 123 och ABC 12X. Tre matchande analyser i följd, högst 750 ms mellan träffar. Samma rad två gånger i en bild räknas en gång. En kontinuerligt synlig skylt bekräftas bara en gång.
- `test/reader_test.dart` – format, otillåtna tecken, avbrott, dubbletter och flera samtidiga skyltar.
- `android/app/build.gradle.kts` och `android/app/src/main/AndroidManifest.xml` – Android-beroenden och kamerabehörighet.

Inga bilder eller registreringsnummer ska sparas eller skickas till en server. Undvik att skriva riktiga registreringsnummer i loggar. Kontrollera YOLO-vikternas licens före distribution. Se källor i README.

## Acceptanstest på telefon

1. Ge kamerabehörighet. Kontrollera att förhandsvisningen är rättvänd och uppdateras.
2. Visa ett skyltliknande testkort med ABC 123. Kontrollera ramens läge i stående och liggande läge, kontrollera stabil bekräftelse och byt sedan till ABC 12X.
3. Prova ABC 12O med bokstaven O sist. Om OCR läser O som noll, skilj det från ett fel i formatfiltret. Kontrollera också vanlig text och en tom bild.
4. Täck kameran. Status ska återgå till sökning medan senaste bekräftelsen står kvar. Prova paus, återstart, nekad behörighet och bakgrund/återgång.
5. Testa stillastående i dagsljus med en verklig skylt. Anteckna telefonmodell, Android-version, avstånd, tid till träff, missar och falska träffar. Skilj på fungerande testkort och verkliga skyltar.
6. Utan ram, kontrollera fokus, rotation, kameraupplösning och detektion. Vid korrekt ram men utebliven bekräftelse, kontrollera beskärning, teckensäkerhet, formatfilter och tid mellan analyser.

Rapportera ändrade filer, byggresultat, genomförda tester och kvarvarande osäkerheter. Uppdatera gärna denna fil med observerade resultat.

## Senare produktidé

En avläsning ska kunna ge framsteg i tre parallella lekar. Klassisk svensk 001–999 i ordning, länder och regioner samt unika registreringsnummer per jurisdiktion. En tidigare sedd skylt ska fortfarande kunna ge rätt nummer i den klassiska leken. Prioritera fortsatt lokal behandling.
