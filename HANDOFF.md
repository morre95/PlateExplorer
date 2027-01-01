# PlateExplorer – överlämning till Codex CLI

Uppdaterad 2027-01-01. Arbeta i `~/dart/PlateExplorer` och kommunicera på svenska.

## Nästa uppgift

Jämför de fyra valbara motorerna med den bakre mobilkameran på **samma stillastående svenska registreringsskylt**. Alla fyra har läst syntetiska bilder på en fysisk telefon. Förhandsvisning, tid till bekräftelse och felträffar i verklig trafikmiljö återstår att kontrollera. Vänta med design, poäng, databas, konton, molntjänster och iOS tills kameratestet är gjort.

## Aktuellt i appen

Kugghjulet öppnar **Inställningar → Utvecklarinställningar → Skyltmotor**. Vald motor står under appnamnet. Alla lägen använder samma svenska formatfilter. Båda Fast Plate OCR-motorerna kan användas med båda bekräftelselägena.

| Val | Id till Android | Beteende |
| --- | --- | --- |
| Google ML Kit | `mlKit` | Förval vid nyinstallation. Läser hela bilden. Ramen följer en möjlig textrad. Även tryckt text kan ge träff. |
| YOLO + Google ML Kit | `yoloMlKit` | YOLO hittar skyltar. ML Kit läser utsnitt med marginal i originalbilden. |
| YOLO + Fast Plate OCR | `yoloFastPlate` | Tidigare ONNX-kedja. Fast Plate OCR kan även beskära bort hållaren. |
| YOLO + Fast Plate OCR med perspektivkorrigering | `yoloPerspective` | Samma ONNX-modeller. Beräkna fyra hörn från skyltens kanter, räta upp och kvalitetskontrollera före OCR. Orange ram vid avvisning. |
| Egen tränad modell | `custom` | Avstängd. Modell saknas. |
| Egen tränad modell + egen tränad OCR | `customOcr` | Avstängd. Båda modellerna saknas. |

- Under **Språk** finns Systemspråk, Svenska och English. Appen följer telefonens språk från början, med engelska som reserv. Även status och felmeddelanden byter språk. Språkvalet ändrar inte vilka registreringsnummer som godkänns.
- Under **Bekräftelse** finns **Tre i rad** (`consecutive`, förval) och **Viktad teckenröstning** (`weighted`). ML Kit använder alltid Tre i rad och behåller tidigare val för Fast Plate OCR. Vald metod visas under motorn vid skanning med Fast Plate OCR.
- Bara språk, motor och bekräftelseläge sparas lokalt med `SharedPreferencesAsync`. Okända eller avstängda motorer återställs till Google ML Kit vid inläsning. Kameravyn tas bort i inställningarna och återskapas vid återgång om kameran var igång. En ny session börjar med noll träffar. Vid byte av motor eller bekräftelseläge rensas också senast bekräftade nummer.
- När egna modeller finns, lägg till dem i `PlateScanner.create`, testa på telefon och aktivera motsvarande val i `ScannerEngine.available`. Håll Dart-namn, sparade id:n och Android-fabriken synkroniserade.

## Börja i rätt repo

- Den första Android-prototypen finns i `8d37069` och ONNX-versionen i `8944715`. Kontrollera aktuell arbetskopia för motorval och språkstöd.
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
flutter gen-l10n
flutter analyze
dart test/reader_test.dart
flutter test
flutter build apk --debug
```

Med ansluten Android-telefon och godkänd USB-felsökning, kör från `apps/mobile` i följande ordning. Gradles enhetstester kan avinstallera appen efteråt, så starta appen sist. Om telefon saknas, slutför ändå APK-bygget och rapportera filens sökväg. Markera kameratest som återstående.

```bash
(cd android && ./gradlew :app:connectedDebugAndroidTest :app:lintDebug)
flutter build apk --release --target-platform android-arm64
flutter run -d ENHETS_ID
```

Första bygget kräver nätåtkomst för beroenden och GitHub Releases. Gradle hämtar och SHA-256-kontrollerar två ONNX-filer i `build/app/generated/plateAssets/models/`. Efter `flutter clean` hämtas de igen. ML Kits latinska textmodell följer också med i APK:n. På denna dator användes `ANDROID_HOME` och `ANDROID_SDK_ROOT` satta till `$HOME/Android/Sdk`, `JAVA_HOME=/usr/lib/jvm/java-21-openjdk` för fristående Gradle och Android Studios JBR 25 för Flutter.

## Verifierat hittills

- Flutter 3.50.3, Dart 3.14.3. `flutter doctor -v`, `flutter analyze`, `dart test/reader_test.dart` och `flutter test` gick igenom. 15 tester totalt, varav fem för format, fem för teckenröstning och fem för inställningar och kamerakanalen. Widgettesterna simulerar kamerakanalen, språkbyte och motorbyte. Flutter varnar för att den befintliga Kotlin-pluginen behöver migreras inför framtida versioner.
- Debug-APK byggd i `apps/mobile/build/app/outputs/flutter-apk/app-debug.apk`. Appen installerades och startades via `flutter run` på Samsung SM-S921B, Android 17 (API 37). Kameran startas manuellt. Även releasebygget för ARM64 gick igenom. Projektet använder ännu debugnyckeln även för release.
- Android Lint rapporterade 0 fel och 10 varningar om beroendeversioner, en äldre resurskatalog och förslag på Kotlin-funktioner. Båda APK-filerna innehöll rätt ONNX-filer enligt SHA-256 samt ML Kit-modellen. Release saknar `android.permission.INTERNET` enligt `aapt2 dump permissions`. Debug har behörigheten för Flutter-verktygen.
- Sju instrumenterade tester gick igenom på samma telefon. Alla fyra motorer läste ABC 123 eller ABC 12X vid tre storlekar och fyra rotationer, totalt 48 lyckade läsningar. YOLO-lägenas rutor täckte över 95 % av skyltens yta. Testet kräver IoU över 0,75 för båda Fast Plate OCR-lägena och över 0,50 för den ursprungliga YOLO-rutan. För ML Kits textrad kontrolleras att mittpunkten ligger i skylten och att IoU är över 0,40.
- Perspektivläget läste också ABC 12X på en syntetisk sned skylt med högst tio pixlars avvikelse per hörnkoordinat. Kvalitetskontrollen avvisade en tom skylt och ett för litet utsnitt. En grå yta utan hörn avvisades.
- Tom bild och texten PARKING gav inga träffar. Bara ML Kit på helbild läste ABC 123 som fristående text mot vit bakgrund. Testerna kontrollerar även små utsnitt vid bildkanten och att en ej implementerad motor avvisas. Bilderna ritas i minnet utan kamera. ML Kit delade ibland upp numret som `ABC 1 23`. Därför tar `MlKitScanner` bort mellanrum inom varje textrad innan den skickas vidare. Olika rader hålls isär.
- Vid den tidigare ONNX-jämförelsen tog YOLOv9-t 512 och Fast Plate OCR cirka 130 ms per syntetisk bild efter uppvärmning. 416 var snabbare men gav vidare rutor. Tiden gäller ursprungsläget utan perspektivkorrigering.

## Kodkarta

Alla sökvägar nedan utgår från `apps/mobile`.

- `lib/main.dart` – Flutter-vy, språk, start/paus, kamerabehörighet, livscykel, senast bekräftad skylt. AndroidView och MethodChannel använder `plate_explorer/camera`. Motorns id skickas med `creationParams`. Android skickar felkoder som översätts i Flutter.
- `lib/features/settings/` – inställningsvy och val av språk och motor. `lib/l10n/app_en.arb` och `app_sv.arb` är källor för översättningar. `l10n.yaml` styr genereringen. Genererade Dart-filer ignoreras av Git.
- `android/app/src/main/kotlin/com/plateexplorer/plate_explorer/MainActivity.kt` – behörigheter, CameraX 1.6.2, bakre kamera, analys på separat tråd och ramar via sensorns koordinater till PreviewView. Högst cirka åtta analyser per sekund. Skickar text, detektionsstatus, vy-id och monoton tid till Dart även när ingen skylt finns. Kanalen skickar även `observations` med text, position och teckenpoäng samt eventuell avvisningsorsak `rejection`.
- `PlateRectifier.kt` – beräknar hörnen från ytterkanter och ljuskontrast i ett litet rättvänt utsnitt. Ingen extra tränad modell. Vid svaga kanter, reflexer eller ljus bakgrund kan perspektivläget missa en skylt som standardläget läser.
- `PlateScanner.kt` i samma paket – motorfabrik, ONNX Runtime 1.28.0, YOLOv9-t 512 med inbyggd NMS och FastPlateOCR CCT-S v2 Global. Detektion från 0,25. Upp till fyra utsnitt från originalbilden per analys. Fast Plate OCR kräver minst 0,5 per teckenposition i förvalt läge. Röstningen kan använda enskilda säkra tecken. Bildstorlek, färgordning och alfabet är kopplade till de valda modellfilerna.
- `MlKitScanner.kt` – Google ML Kit Text Recognition 16.0.1. Kan användas som fristående skanner eller för OCR av YOLO-utsnitt. Väntar på resultat på kamerans arbetstråd. Textrutor i rättvänd bild transformeras tillbaka till kamerabufferten.
- `android/app/src/androidTest/kotlin/com/plateexplorer/plate_explorer/PlateScannerTest.kt` – verkliga modellkörningar på syntetiskt underlag.
- `lib/features/scanner/plate_reader.dart` – standardformat ABC 123 och ABC 12X. Förvalet kräver tre matchande analyser i följd, högst 750 ms mellan träffar. Samma rad två gånger i en bild räknas en gång. En kontinuerligt synlig skylt bekräftas bara en gång.
- `test/voting_test.dart` – läsfel i olika positioner, svaga röster, flera skyltar och tidsgränser. Viktad röstning matchar ramar en till en med IoU ≥ 0,3. Per skylt används de senaste fem bilderna inom 1,2 s. Varje tecken behöver tre röster på minst 0,5, minst 60 % av vikten och minst 0,7 i snitt. Formatkontroll sker efter sammanvägning. Trösklarna är utgångsvärden för utvärdering.
- `test/reader_test.dart` – format, otillåtna tecken, avbrott, dubbletter och flera samtidiga skyltar.
- `test/settings_test.dart` – motorval, lagring, språk, fel och ny kamerasession vid byte.
- `android/app/build.gradle.kts` och `android/app/src/main/AndroidManifest.xml` – Android-beroenden och kamerabehörighet. `android/app/src/release/AndroidManifest.xml` tar bort internetbehörigheten som följer med ML Kits Data Transport-beroende.

Inga bilder eller registreringsnummer ska sparas eller skickas till en server. Undvik att skriva riktiga registreringsnummer i loggar. Kontrollera YOLO-vikternas licens före distribution. Se källor i README.

## Acceptanstest på telefon

1. Kontrollera språkval, att de två egna alternativen är grå och att valen finns kvar efter omstart. Ge kamerabehörighet. Kontrollera att förhandsvisningen är rättvänd och uppdateras.
2. Visa ett skyltliknande testkort med ABC 123. Kontrollera ramens läge i stående och liggande läge, kontrollera stabil bekräftelse och byt sedan till ABC 12X.
3. Prova ABC 12O med bokstaven O sist. Om OCR läser O som noll, skilj det från ett fel i formatfiltret. Kontrollera också vanlig text och en tom bild.
4. Täck kameran. Status ska återgå till sökning medan senaste bekräftelsen står kvar. Prova paus, återstart, nekad behörighet och bakgrund/återgång. Byt motor under skanning och kontrollera att bekräftelsen nollställs och att kameran återupptas.
5. Testa stillastående i dagsljus med en verklig skylt. Anteckna telefonmodell, Android-version, avstånd, tid till träff, missar och falska träffar. Skilj på fungerande testkort och verkliga skyltar.
6. Jämför först med och utan perspektivkorrigering med Tre i rad. Upprepa därefter med Viktad teckenröstning. Orange ram i perspektivläget betyder att en skylt hittats men att hörnen eller bildkvaliteten inte räckte.
7. Utan ram, kontrollera fokus, rotation, kameraupplösning och detektion. Vid korrekt ram men utebliven bekräftelse, kontrollera beskärning, teckensäkerhet, formatfilter och tid mellan analyser.

Rapportera ändrade filer, byggresultat, genomförda tester och kvarvarande osäkerheter. Uppdatera gärna denna fil med observerade resultat.

## Senare produktidé

En avläsning ska kunna ge framsteg i tre parallella lekar. Klassisk svensk 001–999 i ordning, länder och regioner samt unika registreringsnummer per jurisdiktion. En tidigare sedd skylt ska fortfarande kunna ge rätt nummer i den klassiska leken. Prioritera fortsatt lokal behandling.
