# PlateExplorer

En Android-prototyp för lokal avläsning av svenska registreringsnummer.
Tryck på **Starta kameran** för att börja. En grön ram markerar en möjlig skylt
eller textrad. Bilder och registreringsnummer sparas inte på disk och skickas
inte till någon server.

## Språk och skyltmotor

Öppna kugghjulet för att välja **Systemspråk**, **Svenska** eller **English**.
Appen följer telefonens språk från början och använder engelska som reserv.
Språkvalet påverkar gränssnittet. Alla motorer läser svenska standardnummer.

Under **Inställningar → Utvecklarinställningar → Skyltmotor** finns följande val.

| Motor | Vad den gröna ramen visar |
| --- | --- |
| Google ML Kit (förval) | En textrad som liknar ett registreringsnummer, var som helst i bilden. Även tryckt text kan ge träff. |
| YOLO + Google ML Kit | En skylt som YOLO hittar. ML Kit läser utsnittet. |
| YOLO + Fast Plate OCR | En skylt som YOLO hittar. Fast Plate OCR läser utsnittet och kan beskära bort hållaren. |
| YOLO + Fast Plate OCR med perspektivkorrigering | Konturen av en skylt efter att fyra hörn hittats. Bilden rätas upp och kvalitetskontrolleras före OCR. Orange ram visar att hörnen eller bildkvaliteten inte räckte. |

Båda alternativen för egentränade modeller är avstängda tills modellerna är
klara. Appen kommer ihåg språk, motor och bekräftelseläge lokalt. En aktiv kamera pausas i
inställningarna och startar igen när du går tillbaka. Byte av motor eller
bekräftelseläge rensar den senaste bekräftelsen. Aktiva val visas under appnamnet.

## Jämför perspektivkorrigering och teckenröstning

1. Välj **YOLO + Fast Plate OCR** och **Tre i rad** som referens. Rikta kameran mot samma stillastående skylt framifrån och snett från sidan.
2. Byt bara motor till **YOLO + Fast Plate OCR med perspektivkorrigering**. Jämför ramens läge, felavläsningar och tid till bekräftelse. Hörnen beräknas från kanterna i YOLO-utsnittet. Ljusa bakgrunder, skymda kanter och reflexer kan störa beräkningen.
3. Välj **Viktad teckenröstning** under **Bekräftelse** och prova båda motorerna igen. Jämför särskilt om enstaka läsfel bryter avläsningen. Båda ML Kit-lägena använder alltid **Tre i rad**. Ditt val av röstning finns kvar när du återgår till Fast Plate OCR.

## Kör på telefon

Använd Flutter 3.50.3, Android SDK och en Android-telefon med USB-felsökning.
Första bygget kräver nätåtkomst till pub.dev, Google Maven, Maven Central,
Gradle och GitHub Releases. Gradle hämtar två ONNX-filer på sammanlagt cirka
13 MB, verifierar SHA-256 och paketerar dem i APK:n. Efter `flutter clean`
hämtas filerna på nytt. Även [ML Kits latinska textmodell](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)
ingår i APK:n. Alla fyra motorer fungerar offline.

```sh
cd apps/mobile
flutter pub get
flutter devices
flutter run -d ENHETS_ID
```

## Första testet

1. Ge kamerabehörighet och rikta kameran mot en stillastående skylt eller ett skyltliknande testkort med ABC 123. Prova samma motiv med varje motor.
2. Kontrollera att ramen följer skylten när telefonen vrids. I förvalt läge ska numret bekräftas efter tre matchande analyser i rad.
3. Prova ABC 12X och därefter ABC 12O. Formatfiltret avvisar O sist, men OCR kan förväxla bokstaven med en nolla.
4. Täck kameran. Status ska återgå till sökning och senast bekräftade nummer stå kvar.
5. Prova paus, återstart, nekad behörighet och att växla till en annan app och tillbaka.
6. Jämför i dagsljus med en verklig stillastående skylt. Variera avstånd och vinkel.

## Så fungerar avläsningen

- CameraX använder den bakre kameran. En bakgrundstråd analyserar högst cirka åtta bilder per sekund. Förhandsvisningen körs separat.
- Google ML Kit läser hela bilden i standardläget. Appen filtrerar bort ovidkommande textrader och tar bort extra mellanslag inom varje rad.
- I YOLO-lägena kör ONNX Runtime [YOLOv9-t 512](https://github.com/ankandrew/open-image-models/releases/tag/assets). Bilden roteras och skalas med bibehållna proportioner. Detektorns rutor räknas tillbaka till originalbildens koordinater.
- ML Kit eller [FastPlateOCR CCT-S v2 Global](https://github.com/ankandrew/fast-plate-ocr/releases/tag/arg-plates) läser upp till fyra av de säkraste utsnitten från originalbilden. Android skickar text, position, eventuella teckenpoäng, status, vy-id och tid till Flutter. Bilderna stannar i Androids arbetsminne.
- **Tre i rad** kräver samma giltiga svenska nummer tre gånger i följd med högst 750 ms mellan träffarna.
- **Viktad teckenröstning** kopplar ihop överlappande ramar för varje skylt. Varje position behöver minst tre träffar i de senaste fem bilderna inom 1,2 sekunder. Tecken med poäng under 0,5 avstår. Vinnaren behöver minst 60 % av vikten och minst 0,7 i snitt. Det sammanvägda numret måste klara det svenska formatfiltret. Räknaren visar hur långt den minst säkra positionen har kommit.
- Inget fordonsregister används. Appen identifierar inte land eller personliga skyltar.

## Kod och tester

Från `apps/mobile` finns skannervyn i `lib/main.dart`, inställningarna i
`lib/features/settings/` och formatfiltret i `lib/features/scanner/plate_reader.dart`.
Ändra översättningar i `lib/l10n/app_*.arb` och kör `flutter gen-l10n`. I Android-paketet
`com.plateexplorer.plate_explorer` hanterar `MainActivity.kt` CameraX och
ramen i förhandsvisningen. `PlateScanner.kt` väljer motor och kör ONNX-modellerna.
`PlateRectifier.kt` hittar hörnen. `MlKitScanner.kt` läser helbilder och utsnitt.

```sh
flutter analyze
flutter test
flutter build apk --debug
# Med ansluten Android-enhet
cd android
./gradlew :app:connectedDebugAndroidTest
```

Dart- och widgettesterna täcker format, tidsföljder, språk och motorbyten.
Android-testerna kör de fyra motorerna på syntetiska skyltar i tre storlekar och fyra rotationer, en
tom bild och vanlig text. Perspektivläget testas också med en sned skylt. Kamerans fokus och ramens placering i den levande
förhandsvisningen behöver kontrolleras på telefon.

## Modelllicenser

Utgivaren anger [MIT för FastPlateOCR:s modellvikter](https://github.com/ankandrew/fast-plate-ocr/issues/98).
För YOLOv9 anger utgivaren MIT för projektet men är
[osäker på villkoren för vikterna](https://github.com/ankandrew/open-image-models/issues/14).
Klargör villkoren före distribution. Modellprojektens gemensamma licenstext
följer med i `assets/models/ankandrew-LICENSE.txt`.
