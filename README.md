# PlateExplorer

En Android-prototyp för lokal avläsning av svenska registreringsnummer.
Tryck på **Starta kameran** för att börja. En grön ram visar var appen hittat
en möjlig skylt. Senast bekräftade nummer visas så länge vyn finns kvar.
Bilder och nummer sparas inte på disk och skickas inte till någon server.

## Kör på telefon

Använd Flutter 3.50.3, Android SDK och en Android-telefon med USB-felsökning.
Första bygget kräver nätåtkomst till pub.dev, Google Maven, Maven Central,
Gradle och GitHub Releases. Gradle hämtar två ONNX-filer på sammanlagt cirka
13 MB, verifierar SHA-256 och paketerar dem i APK:n. Efter `flutter clean`
hämtas filerna på nytt. Skanningen fungerar offline.

```sh
cd apps/mobile
flutter pub get
flutter devices
flutter run -d ENHETS_ID
```

## Första testet

1. Ge kamerabehörighet och rikta kameran mot en stillastående skylt eller ett skyltliknande testkort med ABC 123. Lös text på ett papper kan sorteras bort av detektorn.
2. Kontrollera att ramen följer skylten när telefonen vrids. Numret ska bekräftas efter tre matchande analyser i rad.
3. Prova ABC 12X och därefter ABC 12O. Formatfiltret avvisar O sist, men OCR kan förväxla bokstaven med en nolla.
4. Täck kameran. Status ska återgå till sökning och senast bekräftade nummer stå kvar.
5. Prova paus, återstart, nekad behörighet och att växla till en annan app och tillbaka.
6. Jämför i dagsljus med en verklig stillastående skylt. Variera avstånd och vinkel.

## Så fungerar avläsningen

- CameraX använder den bakre kameran. En bakgrundstråd analyserar högst cirka åtta bilder per sekund. Förhandsvisningen körs separat.
- ONNX Runtime för Android kör [YOLOv9-t 512](https://github.com/ankandrew/open-image-models/releases/tag/assets). Bilden roteras och skalas med bibehållna proportioner. Detektorns rutor räknas tillbaka till originalbildens koordinater. Om två tydliga ljusa långkanter syns beskärs också hållaren bort.
- [FastPlateOCR CCT-S v2 Global](https://github.com/ankandrew/fast-plate-ocr/releases/tag/arg-plates) läser upp till fyra av de säkraste utsnitten från originalbilden. Endast text, detektionsstatus, vy-id och tid förs vidare till Flutter. En ram kan därför synas även om numret är oläsligt.
- `PlateReader` kräver tre analyser med samma svenska standardformat och högst 750 ms mellan träffarna. Samma synliga skylt bekräftas en gång. Inget fordonsregister används. Appen identifierar inte land eller personliga skyltar.

## Kod och tester

Från `apps/mobile` finns skannervyn i `lib/main.dart` och formatfiltret i
`lib/features/scanner/plate_reader.dart`. I Android-paketet
`com.plateexplorer.plate_explorer` hanterar `MainActivity.kt` CameraX och
ramen i förhandsvisningen. `PlateScanner.kt` sköter båda ONNX-modellerna.

```sh
flutter analyze
flutter test
flutter build apk --debug
# Med ansluten Android-enhet
cd android
./gradlew :app:connectedDebugAndroidTest
```

Dart-testerna täcker format och tidsföljder. Android-testerna kör de riktiga
modellerna på syntetiska skyltar i tre storlekar och fyra rotationer, en
tom bild och vanlig text. Kamerans fokus och ramens placering i den levande
förhandsvisningen behöver kontrolleras på telefon.

## Modelllicenser

Utgivaren anger [MIT för FastPlateOCR:s modellvikter](https://github.com/ankandrew/fast-plate-ocr/issues/98).
För YOLOv9 anger utgivaren MIT för projektet men är
[osäker på villkoren för vikterna](https://github.com/ankandrew/open-image-models/issues/14).
Klargör villkoren före distribution. Modellprojektens gemensamma licenstext
följer med i `assets/models/ankandrew-LICENSE.txt`.
