# PlateExplorer – överlämning till Codex CLI

Uppdaterad 2027-01-01. Arbeta i `~/dart/PlateExplorer` och kommunicera på svenska.

## Kameratest på telefon

Användaren föredrar **YOLO + Fast Plate OCR utan perspektivkorrigering** efter kameratestet. Med perspektivkorrigering blev ramen runt skylten orange och appen visade ”Kunde inte hitta fyra hörn · Prova en annan vinkel”. Läget gav ingen avläsning i testet.

YOLO hittade skylten. I `FastPlateOcr.readPlate` ger både misslyckad hörnberäkning och misslyckad perspektivtransform felkoden `corners`. Då avbryts läsningen före OCR. Det går inte att avgöra av meddelandet vilken kontroll som misslyckades.

## Nästa uppgift

Jämför **Tre i rad** med **Viktad teckenröstning** i standardläget **YOLO + Fast Plate OCR** på samma stillastående svenska registreringsskylt. Anteckna avstånd, vinkel, tid till bekräftelse, missar och felträffar utan att spara registreringsnumret. Perspektivkorrigering är ett separat experiment. Målet på sikt är att träna egna modeller för skyltdetektion och OCR.

Vänta med design, poäng, databas, konton, molntjänster och iOS tills kameratestet är gjort.

## Aktuellt i appen

Kugghjulet öppnar **Inställningar → Utvecklarinställningar → Skyltmotor**. Vald motor står under appnamnet. Båda motorerna stöder båda bekräftelsemetoderna. Standardfiltret läser svenska och norska standardnummer. **Inställningar → Fler skyltformat** är av från början och lägger till personliga skyltar. Se bild 7–10, 15–16 och 25–28 i `testbilder/index.html`.

| Val | Id till Android | Beteende |
| --- | --- | --- |
| YOLO + Fast Plate OCR | `yoloFastPlate` | Förval. Läser YOLO-utsnittet utan perspektivkorrigering och kan beskära bort hållaren. |
| YOLO + Fast Plate OCR med perspektivkorrigering | `yoloPerspective` | Experimentellt läge. Beräknar fyra hörn, rätar upp och kvalitetskontrollerar före OCR. Orange ram vid avvisning. |
| Egen tränad modell | `custom` | Avstängd. Modell saknas. |
| Egen tränad modell + egen tränad OCR | `customOcr` | Avstängd. Båda modellerna saknas. |

- Under **Språk** finns Systemspråk, Svenska och English. Appen följer telefonens språk från början, med engelska som reserv. Även status och felmeddelanden byter språk. Språkvalet ändrar inte vilka registreringsnummer som godkänns.
- Under **Bekräftelse** finns **Tre i rad** (`consecutive`, förval) och **Viktad teckenröstning** (`weighted`). Vald metod visas under motorn och följer med vid motorbyte.
- Bara språk, motor, formatfilter och bekräftelseläge sparas lokalt med `SharedPreferencesAsync`. Båda ML Kit-motorerna har tagits bort. Sparade `mlKit`, `yoloMlKit`, okända och avstängda val läses som `yoloFastPlate`. Ett sparat `yoloPerspective` respekteras.
- Kameravyn tas bort i inställningarna och återskapas vid återgång om kameran var igång. En ny session börjar med noll träffar. Vid byte av motor, formatfilter eller bekräftelseläge rensas också senast bekräftade nummer.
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

Första bygget kräver nätåtkomst för beroenden och GitHub Releases. Gradle hämtar och SHA-256-kontrollerar två ONNX-filer i `build/app/generated/plateAssets/models/`. Efter `flutter clean` hämtas de igen. På denna dator användes `ANDROID_HOME` och `ANDROID_SDK_ROOT` satta till `$HOME/Android/Sdk`, `JAVA_HOME=/usr/lib/jvm/java-21-openjdk` för fristående Gradle och Android Studios JBR 25 för Flutter.

## Verifierat hittills

- Flutter 3.50.3, Dart 3.14.3. `flutter analyze` och samtliga 21 tester i `flutter test` gick igenom.
- På fysisk Android-telefon läste standardmotorn alla 28 JPG-filer med rätt tecken efter hantering av det lilla M:et på gröna tvåradiga saluvagnsskyltar. Vid återspelning av telefonens avläsningar tre gånger i Dart gav båda bekräftelsemetoderna 22/28 med standardfiltret och 28/28 med Fler skyltformat. De sex personliga skyltarna kräver tillvalet.
- Användaren bekräftade i kameratest att bild 21 och 23 fungerar och att både personliga och norska nummer fungerar med Fler skyltformat. Kontrollera bild 27 och 28 med tillvalet avstängt i den nya versionen.
- Debug och ARM64-release byggda i `apps/mobile/build/app/outputs/flutter-apk/`. Projektet använder ännu debugnyckeln även för release. På en Android 16-emulator (API 36) kontrollerades förvalet och de fyra menyalternativen. Perspektivläget fanns kvar efter omstart och gick att byta tillbaka till standardläget. Den tidigare versionen kördes på Samsung SM-S921B, Android 17 (API 37). Den nya versionen återstår att testa med fysisk kamera.
- Android Lint rapporterade 0 fel och 10 varningar om beroendeversioner, en äldre resurskatalog och förslag på Kotlin-funktioner. Båda APK-filerna innehöll rätt ONNX-filer enligt SHA-256 och saknade ML Kit-filer och ML Kit-referenser i DEX. Release saknar `android.permission.INTERNET` enligt `aapt2 dump permissions`. Debug har behörigheten för Flutter-verktygen.
- Sex instrumenterade tester gick igenom på emulatorn. Båda lägena läste ABC 123 eller ABC 12X vid tre storlekar och fyra rotationer, totalt 24 lyckade läsningar. Rutorna täckte över 95 % av skyltens yta med IoU över 0,75.
- Perspektivläget läste också ABC 12X på en syntetisk sned skylt med högst tio pixlars avvikelse per hörnkoordinat. Kvalitetskontrollen avvisade en tom skylt och ett för litet utsnitt. En grå yta utan hörn avvisades.
- Tom bild, texten PARKING och ABC 123 som fristående text på vit bakgrund gav inga träffar. Borttagna och ännu ej implementerade motorer avvisades i Android. Bilderna ritas i minnet utan kamera.
- Vid den tidigare ONNX-jämförelsen tog YOLOv9-t 512 och Fast Plate OCR cirka 130 ms per syntetisk bild efter uppvärmning. 416 var snabbare men gav vidare rutor. Tiden gäller ursprungsläget utan perspektivkorrigering.

## Kodkarta

Alla sökvägar nedan utgår från `apps/mobile`.

- `lib/main.dart` – Flutter-vy, språk, start/paus, kamerabehörighet, livscykel, senast bekräftad skylt. AndroidView och MethodChannel använder `plate_explorer/camera`. Motorns id skickas med `creationParams`. Android skickar felkoder som översätts i Flutter.
- `lib/features/settings/` – inställningsvy och val av språk och motor. `lib/l10n/app_en.arb` och `app_sv.arb` är källor för översättningar. `l10n.yaml` styr genereringen. Genererade Dart-filer ignoreras av Git.
- `android/app/src/main/kotlin/com/plateexplorer/plate_explorer/MainActivity.kt` – behörigheter, CameraX 1.6.2, bakre kamera, analys på separat tråd och ramar via sensorns koordinater till PreviewView. Högst cirka åtta analyser per sekund. Skickar text, detektionsstatus, vy-id och monoton tid till Dart även när ingen skylt finns. Kanalen skickar även `observations` med text, position och teckenpoäng samt eventuell avvisningsorsak `rejection`.
- `PlateRectifier.kt` – beräknar hörnen från ytterkanter och ljuskontrast i ett litet rättvänt utsnitt. Ingen extra tränad modell. Vid svaga kanter, reflexer eller ljus bakgrund kan perspektivläget missa en skylt som standardläget läser.
- `PlateScanner.kt` i samma paket – motorfabrik, ONNX Runtime 1.28.0, YOLOv9-t 512 med inbyggd NMS och FastPlateOCR CCT-S v2 Global. Detektion från 0,25. Upp till fyra utsnitt från originalbilden per analys. Fast Plate OCR kräver minst 0,5 per teckenposition i förvalt läge. Röstningen kan använda enskilda säkra tecken. Bildstorlek, färgordning och alfabet är kopplade till de valda modellfilerna.
- `android/app/src/androidTest/kotlin/com/plateexplorer/plate_explorer/PlateScannerTest.kt` – verkliga modellkörningar på syntetiskt underlag.
- `lib/features/scanner/plate_reader.dart` – standardformat ABC 123, ABC 12X och AB 12345. Förvalet kräver tre matchande analyser i följd, högst 750 ms mellan träffar. Samma rad två gånger i en bild räknas en gång. En kontinuerligt synlig skylt bekräftas bara en gång.
- `test/voting_test.dart` – läsfel i olika positioner, svaga röster, flera skyltar och tidsgränser. Viktad röstning matchar ramar en till en med IoU ≥ 0,3. Per skylt används de senaste fem bilderna inom 1,2 s. Varje tecken behöver tre röster på minst 0,5, minst 60 % av vikten och minst 0,7 i snitt. Formatkontroll sker efter sammanvägning. Trösklarna är utgångsvärden för utvärdering.
- `test/reader_test.dart` – format, otillåtna tecken, avbrott, dubbletter och flera samtidiga skyltar.
- `test/settings_test.dart` – motorval, lagring, språk, fel och ny kamerasession vid byte.
- `android/app/build.gradle.kts` och `android/app/src/main/AndroidManifest.xml` – Android-beroenden och kamerabehörighet. `android/app/src/release/AndroidManifest.xml` tar bort eventuell internetbehörighet från beroenden.

Inga bilder eller registreringsnummer ska sparas eller skickas till en server. Undvik att skriva riktiga registreringsnummer i loggar. Kontrollera YOLO-vikternas licens före distribution. Se källor i README.

## Acceptanstest på telefon

1. Kontrollera språkval, att de två egna alternativen är grå och att valen finns kvar efter omstart. Ge kamerabehörighet. Kontrollera att förhandsvisningen är rättvänd och uppdateras.
2. Visa ett skyltliknande testkort med ABC 123. Kontrollera ramens läge i stående och liggande läge, kontrollera stabil bekräftelse och byt sedan till ABC 12X.
3. Prova ABC 12O med bokstaven O sist. Om OCR läser O som noll, skilj det från ett fel i formatfiltret. Kontrollera också vanlig text och en tom bild.
4. Täck kameran. Status ska återgå till sökning medan senaste bekräftelsen står kvar. Prova paus, återstart, nekad behörighet och bakgrund/återgång. Byt motor under skanning och kontrollera att bekräftelsen nollställs och att kameran återupptas.
5. Testa stillastående i dagsljus med en verklig skylt. Anteckna telefonmodell, Android-version, avstånd, tid till träff, missar och falska träffar. Skilj på fungerande testkort och verkliga skyltar.
6. Jämför Tre i rad med Viktad teckenröstning i standardläget. Vid separat test av perspektivläget betyder orange ram att en skylt hittats men att hörnen eller bildkvaliteten inte räckte.
7. Utan ram, kontrollera fokus, rotation, kameraupplösning och detektion. Vid korrekt ram men utebliven bekräftelse, kontrollera beskärning, teckensäkerhet, formatfilter och tid mellan analyser.

Rapportera ändrade filer, byggresultat, genomförda tester och kvarvarande osäkerheter. Uppdatera gärna denna fil med observerade resultat.

## Senare produktidé

En avläsning ska kunna ge framsteg i tre parallella lekar. Klassisk svensk 001–999 i ordning, länder och regioner samt unika registreringsnummer per jurisdiktion. En tidigare sedd skylt ska fortfarande kunna ge rätt nummer i den klassiska leken. Prioritera fortsatt lokal behandling.
