# PlateExplorer

En Android-prototyp för lokal avläsning av svenska och norska registreringsnummer.
Tryck på **Starta kameran** för att börja. En grön ram markerar en möjlig skylt.
Bilder och registreringsnummer sparas inte på disk och skickas
inte till någon server.

## Språk och skyltmotor

Öppna kugghjulet för att välja **Systemspråk**, **Svenska** eller **English**.
Appen följer telefonens språk från början och använder engelska som reserv.
Språkvalet påverkar bara gränssnittet. Förvalet läser svenska standardnummer
som ABC 123 och ABC 12X samt norska standardnummer som ST 38026.

Slå på **Inställningar → Fler skyltformat** för att även läsa personliga skyltar
som TECKEN och 7TECKEN. Det bredare filtret
kan ge fler felträffar. Det fungerar med båda motorerna och bekräftelselägena.
OCR-modellen läser A–Z och 0–9. Den återger inte mellanslag, bindestreck eller
Å, Ä och Ö. Appen bestämmer inte land eller skylttyp. Finska KLM-387 visas
därför som KLM 387 även med standardfiltret.

Under **Inställningar → Utvecklarinställningar → Skyltmotor** finns följande val.

| Motor | Funktion |
| --- | --- |
| **YOLO + Fast Plate OCR** (förval) | YOLO hittar skylten. Fast Plate OCR läser utsnittet utan perspektivkorrigering och kan beskära bort hållaren. |
| YOLO + Fast Plate OCR med perspektivkorrigering (experimentellt läge) | Appen försöker hitta fyra hörn, räta upp skylten och kontrollera bildkvaliteten före OCR. Orange ram betyder att utsnittet avvisades. |
| Egen tränad modell | Avstängd tills en egen modell för att hitta skyltar finns. |
| Egen tränad modell + egen tränad OCR | Avstängd tills båda egna modellerna finns. |

Appen kommer ihåg språk, motor, formatfilter och bekräftelseläge lokalt. Om en tidigare vald
motor har tagits bort används förvalet. En aktiv kamera pausas i
inställningarna och startar igen när du går tillbaka. Byte av motor, formatfilter eller
bekräftelseläge rensar den senaste bekräftelsen. Aktiva val visas under appnamnet.

## Jämför bekräftelselägen

Öppna [bildspelet](testbilder/index.html) i en webbläsare på en annan skärm.
Tryck på **F** för helskärm och bläddra med piltangenterna. **Esc** visar
kontrollerna igen. **Visa facit** visar resultatet för en bild.

- Bild 7–10, 15 och 16 har personliga skyltar. Jämför med **Fler skyltformat** av och på.
- Bild 21 och 23 har ett litet M som kan hamna mitt i OCR-texten. Appen tar bort det om utsnittet är grönt, nästan kvadratiskt och resterande tecken ger ett svenskt standardnummer. Jämför med 22 och 24.
- Bild 25 och 26 är finska. Bild 27 och 28 ska ge **ST 38026** och **EK 76832** även med **Fler skyltformat** avstängt.

[Facit](testbilder/facit.csv) visar rå OCR och simulerad bekräftelse med
samma läsning tre gånger. Bilderna ingår enbart i Androids testpaket.

1. Börja med **YOLO + Fast Plate OCR** och **Tre i rad**. Rikta kameran mot en stillastående skylt framifrån och snett från sidan.
2. Byt till **Viktad teckenröstning** under **Bekräftelse** och upprepa från samma avstånd och vinklar. Jämför tid till bekräftelse, missar och felavläsningar.
3. Båda metoderna fungerar även i det experimentella perspektivläget. Ljusa bakgrunder, skymda kanter och reflexer kan göra att läget avvisar en skylt som standardläget läser.

## Kör på telefon

Använd Flutter 3.50.3, Android SDK och en Android-telefon med USB-felsökning.
Första bygget kräver nätåtkomst till pub.dev, Google Maven, Maven Central,
Gradle och GitHub Releases. Gradle hämtar två ONNX-filer på sammanlagt cirka
13 MB, verifierar SHA-256 och paketerar dem i APK:n. Efter `flutter clean`
hämtas filerna på nytt. Båda lägena fungerar offline.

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
- ONNX Runtime kör [YOLOv9-t 512](https://github.com/ankandrew/open-image-models/releases/tag/assets). Bilden roteras och skalas med bibehållna proportioner. Detektorns rutor räknas tillbaka till originalbildens koordinater.
- [FastPlateOCR CCT-S v2 Global](https://github.com/ankandrew/fast-plate-ocr/releases/tag/arg-plates) läser upp till fyra av de säkraste utsnitten från originalbilden. Android skickar text, position, eventuella teckenpoäng, status, vy-id och tid till Flutter. Bilderna stannar i Androids arbetsminne.
- **Tre i rad** kräver samma godkända nummer tre gånger i följd med högst 750 ms mellan träffarna.
- **Viktad teckenröstning** kopplar ihop överlappande ramar för varje skylt. Bara avläsningar med samma antal tecken får rösta ihop. Varje position behöver minst tre träffar i de senaste fem bilderna inom 1,2 sekunder. Tecken med poäng under 0,5 avstår. Vinnaren behöver minst 60 % av vikten och minst 0,7 i snitt. Det sammanvägda numret måste klara det valda formatfiltret. Räknaren visar hur långt den minst säkra positionen har kommit.
- Inget fordonsregister används. Ett bekräftat nummer innebär att avläsningarna stämmer överens.

## Kod och tester

Från `apps/mobile` finns skannervyn i `lib/main.dart`, inställningarna i
`lib/features/settings/` och formatfiltret i `lib/features/scanner/plate_reader.dart`.
Ändra översättningar i `lib/l10n/app_*.arb` och kör `flutter gen-l10n`. I Android-paketet
`com.plateexplorer.plate_explorer` hanterar `MainActivity.kt` CameraX och
ramen i förhandsvisningen. `PlateScanner.kt` väljer motor och kör ONNX-modellerna.
`PlateRectifier.kt` hittar hörnen i det experimentella läget.

```sh
flutter analyze
flutter test
flutter build apk --debug
# Med ansluten Android-enhet
cd android
./gradlew :app:connectedDebugAndroidTest
```

Dart- och widgettesterna täcker format, tidsföljder, språk och motorbyten.
Android-testerna kör båda lägena på syntetiska skyltar i tre storlekar och fyra rotationer, en
tom bild och vanlig text. Perspektivläget testas också med en sned skylt. Kamerans fokus och ramens placering i den levande
förhandsvisningen behöver kontrolleras på telefon.

## Modelllicenser

Utgivaren anger [MIT för FastPlateOCR:s modellvikter](https://github.com/ankandrew/fast-plate-ocr/issues/98).
För YOLOv9 anger utgivaren MIT för projektet men är
[osäker på villkoren för vikterna](https://github.com/ankandrew/open-image-models/issues/14).
Klargör villkoren före distribution. Modellprojektens gemensamma licenstext
följer med i `assets/models/ankandrew-LICENSE.txt`.
