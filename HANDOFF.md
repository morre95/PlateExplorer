# PlateExplorer – överlämning till Codex CLI

Uppdaterad 2027-01-01. Arbeta i `~/dart/PlateExplorer` och kommunicera på svenska.

## Nästa uppgift

Bygg och felsök den befintliga Flutter-prototypen för Android. Målet är att bekräfta att den bakre mobilkameran kan läsa svenska registreringsnummer i realtid. Håll gränssnittet enkelt. Vänta med design, poäng, databas, konton, molntjänster och iOS tills kameratestet är gjort.

## Börja i rätt repo

- Vid överlämningen stod `main` på `8e0d7d7ce656f056dd93641fc0841a41ec376848`. README.md var ändrad och apps/ ospårad. Hela prototypen ligger alltså i arbetskatalogen och finns ännu inte i HEAD.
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

Första bygget kräver nätåtkomst för beroenden. Flutter 3.50.3 och Dart 3.14.3 användes i arbetskopian. På denna dator finns både Java 27 och JDK 21. Kontrollera vilken JDK Flutter faktiskt använder. Vid kompatibilitetsfel kan du testa JDK 21 i terminalsessionen med `export JAVA_HOME=/usr/lib/jvm/java-21-openjdk` och `export PATH="$JAVA_HOME/bin:$PATH"`. Kontrollera också Android SDK-sökvägen. Installerade plattformar fanns under `$HOME/Android/Sdk`, medan miljövariablerna pekade på `/opt/android-sdk`.

## Verifierat hittills

I den tidigare arbetskopian gick `flutter analyze --no-pub`, fem Dart-tester via `dart test/reader_test.dart` och `flutter build bundle --debug --no-pub` igenom. Flutter-bundlen verifierar inte Kotlin eller Android-paketeringen.

Gradle stoppades före kompilering av felet ”Could not determine a usable wildcard IP for this machine”. Flutter-testköraren fick inte öppna en socket på 127.0.0.1. Den tidigare sandlådan saknade också DNS-åtkomst. Prova först i CLI-miljön innan du ändrar beroenden. Ingen fungerande APK eller fysisk kameraavläsning är verifierad vid överlämningen.

## Kodkarta

Alla sökvägar nedan utgår från `apps/mobile`.

- `lib/main.dart` – Flutter-vy, start/paus, kamerabehörighet, livscykel, senast bekräftad skylt. AndroidView och MethodChannel använder `plate_explorer/camera`.
- `android/app/src/main/kotlin/com/plateexplorer/plate_explorer/MainActivity.kt` – behörigheter, PreviewView, CameraX 1.6.2 och bundlad ML Kit Text Recognition 16.0.1. Bakre kameran, högst cirka åtta analyser per sekund. Native-koden skickar textrader, vy-id och monoton tid i millisekunder till Dart.
- `lib/features/scanner/plate_reader.dart` – standardformat ABC 123 och ABC 12X. Tre matchande analyser i följd, högst 750 ms mellan träffar. Samma rad två gånger i en bild räknas en gång. En kontinuerligt synlig skylt bekräftas bara en gång.
- `test/reader_test.dart` – format, otillåtna tecken, avbrott, dubbletter och flera samtidiga skyltar.
- `android/app/build.gradle.kts` och `android/app/src/main/AndroidManifest.xml` – Android-beroenden och kamerabehörighet.

ML Kit är ett första lokalt OCR-test. Ingen separat skyltdetektor finns. All text som liknar en svensk skylt kan godkännas, och numret behöver läsas som en sammanhängande rad. Inga bilder eller registreringsnummer ska sparas eller skickas till en server. Undvik att skriva riktiga registreringsnummer i loggar.

## Acceptanstest på telefon

1. Ge kamerabehörighet. Kontrollera att förhandsvisningen är rättvänd och uppdateras.
2. Visa ett testkort med ABC 123. Kontrollera stabil bekräftelse och byt sedan till ABC 12X.
3. Prova ABC 12O med bokstaven O sist. Om OCR läser O som noll, skilj det från ett fel i formatfiltret. Kontrollera också vanlig text och en tom bild.
4. Täck kameran. Status ska återgå till sökning medan senaste bekräftelsen står kvar. Prova paus, återstart, nekad behörighet och bakgrund/återgång.
5. Testa stillastående i dagsljus med en verklig skylt. Anteckna telefonmodell, Android-version, avstånd, tid till träff, missar och falska träffar. Skilj på fungerande testkort och verkliga skyltar.
6. Om resultatet är svagt, kontrollera först fokus, rotation, bildupplösning och om ML Kit delar upp texten. Jämför därefter vid behov med ONNX Runtime, en liten skyltdetektor och Fast Plate OCR. Kontrollera modelllicenser före distribution.

Rapportera ändrade filer, byggresultat, genomförda tester och kvarvarande osäkerheter. Uppdatera gärna denna fil med observerade resultat.

## Senare produktidé

En avläsning ska kunna ge framsteg i tre parallella lekar. Klassisk svensk 001–999 i ordning, länder och regioner samt unika registreringsnummer per jurisdiktion. En tidigare sedd skylt ska fortfarande kunna ge rätt nummer i den klassiska leken. Prioritera fortsatt lokal behandling.
