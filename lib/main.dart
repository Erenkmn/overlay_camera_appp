import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:share_plus/share_plus.dart';

List<CameraDescription> cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  cameras = await availableCameras();
  runApp(const PoseApp());
}

// ---------------------------------------------------------------------------
// Dil: telefon Türkçe ise Türkçe, değilse İngilizce
// ---------------------------------------------------------------------------

bool get _turkceMi => ui.PlatformDispatcher.instance.locale.languageCode == 'tr';

String metin(String trMetin, String enMetin) => _turkceMi ? trMetin : enMetin;

// ---------------------------------------------------------------------------
// Renkler
// ---------------------------------------------------------------------------

const Color _arkaPlan = Color(0xFF0B0B0F);
const Color _panel = Color(0xFF16161D);
const Color _vurgu = Color(0xFF00E5FF); // neon cyan (aktif ikonlar, slider)

const Color _neonMor = Color(0xFF7B2FFF);
const Color _neonPembe = Color(0xFFFF2E9A);
const Color _neonTuruncu = Color(0xFFFFB347);
const Color _neonCyan = Color(0xFF00E5FF);

const LinearGradient _gradientMarka = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [_neonMor, _neonPembe, _neonTuruncu],
);

class PoseApp extends StatelessWidget {
  const PoseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Pose!',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _arkaPlan,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _vurgu,
          brightness: Brightness.dark,
        ),
      ),
      home: const HomePage(),
    );
  }
}

// ---------------------------------------------------------------------------
// Süresiz neon dikdörtgen tüneli
//
// Performans notları:
//  - Blur (MaskFilter) yok: her karede pahalı, kasmanın asıl sebebi buydu.
//  - Sadece tünelin kendi katmanı (RepaintBoundary) yeniden çizilir.
//  - Painter, Listenable'ı doğrudan dinler: her karede widget ağacı yeniden kurulmaz.
//  - Ticker TickerMode ile durdurulabilir: başka sayfa açılınca tünel durur.
// ---------------------------------------------------------------------------

// Tünelin "aktif süresi". Ticker durunca bu da durur, geri gelince
// kaldığı yerden devam eder (sıçrama olmaz).
class _SureBildirici extends ChangeNotifier {
  double sure = 0;

  void ilerlet(double delta) {
    sure += delta;
    notifyListeners();
  }
}

class NeonTunel extends StatefulWidget {
  const NeonTunel({super.key});

  @override
  State<NeonTunel> createState() => _NeonTunelState();
}

class _NeonTunelState extends State<NeonTunel>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _SureBildirici _bildirici = _SureBildirici();
  double _sonToplam = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final toplam = elapsed.inMicroseconds / 1000000.0;
      final delta = toplam - _sonToplam;
      _sonToplam = toplam;
      // Ticker durdurulup açıldığında oluşan büyük boşluğu sınırla
      _bildirici.ilerlet(math.min(delta, 0.05));
    });
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _bildirici.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _TunelPainter(_bildirici),
        size: Size.infinite,
      ),
    );
  }
}

class _TunelPainter extends CustomPainter {
  final _SureBildirici bildirici;

  _TunelPainter(this.bildirici) : super(repaint: bildirici);

  static const List<Color> _renkler = [
    Color(0xFFB266FF), // neon mor
    Color(0xFF00E5FF), // neon cyan
    Color(0xFFFF2E9A), // neon pembe
    Color(0xFFFFB347), // neon turuncu
    Color(0xFF3D5AFE), // neon mavi
    Color(0xFF7CFF6B), // neon yeşil
  ];

  // Paint nesneleri bir kez oluşturulur, her karede yeniden alloc edilmez
  final Paint _parilti = Paint()..style = PaintingStyle.stroke;
  final Paint _cizgi = Paint()..style = PaintingStyle.stroke;

  // Toplam ilerleme (döngü sayısı): başta hızlı, sonra yavaş ama asla durmayan akış.
  double _ilerleme(double t) {
    const v0 = 1.4; // başlangıç hızı (döngü/sn)
    const vInf = 0.07; // sonsuz zamandaki yavaş hız
    const tau = 0.9; // yavaşlama süresi sabiti
    return vInf * t + (v0 - vInf) * tau * (1 - math.exp(-t / tau));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const adet = 10;
    final ilerleme = _ilerleme(bildirici.sure);
    final merkez = size.center(Offset.zero);

    for (int i = 0; i < adet; i++) {
      // 0 = uzak ve küçük, 1 = yakın ve ekranı aşan büyüklük
      final d = (i / adet + ilerleme) % 1.0;
      final olcek = 0.06 + math.pow(d, 2.0).toDouble() * 1.5;

      final rect = Rect.fromCenter(
        center: merkez,
        width: size.width * olcek,
        height: size.height * olcek,
      );

      // Başta ve sonda solarak kaybolur
      final opak = (d < 0.25 ? d / 0.25 : (1 - d) / 0.75)
          .clamp(0.0, 1.0)
          .toDouble();

      final renk = _renkler[i % _renkler.length];
      final kalinlik = 1.0 + 4.0 * d;

      // Parıltı: blur yok, daha geniş ve şeffaf bir çizgi
      _parilti.strokeWidth = kalinlik * 4;
      _parilti.color = renk.withValues(alpha: 0.18 * opak);
      canvas.drawRect(rect, _parilti);

      // Keskin neon çizgi
      _cizgi.strokeWidth = kalinlik;
      _cizgi.color = renk.withValues(alpha: opak);
      canvas.drawRect(rect, _cizgi);
    }
  }

  @override
  bool shouldRepaint(covariant _TunelPainter oldDelegate) =>
      oldDelegate.bildirici != bildirici;
}

// ---------------------------------------------------------------------------
// Ana ekran: tünel arka planda, Pose! büyüyerek sabitlenir, butonlar sonra gelir
// ---------------------------------------------------------------------------

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _yaziCtrl;
  late final Animation<double> _yaziOlcek;
  late final Animation<double> _yaziOpak;
  bool _butonlarGorunur = false;

  // Başka sayfa açılınca tünel durur, geri dönünce devam eder
  bool _tunelAktif = true;

  @override
  void initState() {
    super.initState();
    _yaziCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _yaziOlcek = Tween<double>(begin: 0.2, end: 1.0).animate(
      CurvedAnimation(parent: _yaziCtrl, curve: Curves.easeOutBack),
    );
    _yaziOpak = CurvedAnimation(parent: _yaziCtrl, curve: Curves.easeOut);

    Future.delayed(const Duration(milliseconds: 2800), () {
      if (mounted) _yaziCtrl.forward();
    });
    Future.delayed(const Duration(milliseconds: 4200), () {
      if (mounted) setState(() => _butonlarGorunur = true);
    });
  }

  @override
  void dispose() {
    _yaziCtrl.dispose();
    super.dispose();
  }

  // Yeni sayfa açarken tüneli durdur, dönünce tekrar başlat
  void _sayfayaGit(Widget sayfa) {
    setState(() => _tunelAktif = false);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => sayfa),
    ).then((_) {
      if (mounted) setState(() => _tunelAktif = true);
    });
  }

  Future<void> _resimSec(BuildContext context) async {
    final XFile? secilen =
        await ImagePicker().pickImage(source: ImageSource.gallery);
    if (secilen == null || !context.mounted) return;

    final durum = await Permission.camera.request();
    if (!context.mounted) return;
    if (!durum.isGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(metin(
            'Kamerayı kullanmak için izin gerekli.',
            'Camera permission is required.',
          )),
          action: durum.isPermanentlyDenied
              ? SnackBarAction(
                  label: metin('Ayarlar', 'Settings'),
                  onPressed: openAppSettings,
                )
              : null,
        ),
      );
      return;
    }

    _sayfayaGit(CameraOverlayPage(referansResim: File(secilen.path)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Süresiz neon tünel (arka plan). Başka sayfadayken durur.
          TickerMode(
            enabled: _tunelAktif,
            child: const NeonTunel(),
          ),

          // Alt kısmı okunur yapan karartma
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.center,
                    colors: [Color(0xE6000000), Colors.transparent],
                  ),
                ),
              ),
            ),
          ),

          // Ortadaki "Pose!" yazısı: büyüyerek sabitlenir
          Center(
            child: RepaintBoundary(
              child: FadeTransition(
                opacity: _yaziOpak,
                child: ScaleTransition(
                  scale: _yaziOlcek,
                  child: const Text(
                    'Pose!',
                    style: TextStyle(
                      fontSize: 88,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -2,
                      color: Colors.white,
                      shadows: [
                        Shadow(blurRadius: 24, color: _neonCyan),
                        Shadow(blurRadius: 48, color: _neonPembe),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Alt kısım: açıklama + butonlar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              child: AnimatedOpacity(
                opacity: _butonlarGorunur ? 1 : 0,
                duration: const Duration(milliseconds: 700),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        metin(
                          'Referans fotoğrafını seç,\naynı pozu yakala.',
                          'Pick a reference photo,\ncapture the same pose.',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          height: 1.4,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: _gradientMarka,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: _neonMor.withValues(alpha: 0.4),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _resimSec(context),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.image_outlined,
                                      color: Colors.white),
                                  const SizedBox(width: 8),
                                  Text(
                                    metin('Resim Seç', 'Pick Image'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: () => _sayfayaGit(const GalleryPage()),
                        icon: const Icon(Icons.photo_library_outlined,
                            color: Colors.white60),
                        label: Text(
                          metin('Galeri', 'Gallery'),
                          style: const TextStyle(color: Colors.white60),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kamera + overlay ekranı
// ---------------------------------------------------------------------------

enum _OranModu { tam, dort3, kare }

class CameraOverlayPage extends StatefulWidget {
  final File referansResim;

  const CameraOverlayPage({super.key, required this.referansResim});

  @override
  State<CameraOverlayPage> createState() => _CameraOverlayPageState();
}

class _CameraOverlayPageState extends State<CameraOverlayPage>
    with WidgetsBindingObserver {
  CameraController? _controller;
  CameraDescription? _kamera;

  late File _referans = widget.referansResim;
  File? _sonCekim;

  double _seffaflik = 0.5;
  double _zoom = 1.0;
  double _maksZoom = 1.0;
  double? _baslangicZoom;

  FlashMode _flas = FlashMode.off;
  bool _kaydediliyor = false;
  bool _flasYanibi = false;
  bool _kameraGecisiVar = false;
  String? _hata;

  bool _overlayAynalandi = false;
  Offset _overlayOffset = Offset.zero;
  _OranModu _oranModu = _OranModu.tam;

  int _zamanlayici = 0; // 0 = kapalı, yoksa saniye
  int? _geriSayim;
  bool _geriSayimIptal = false;
  bool _kilavuz = false;

  static const List<FlashMode> _flasSirasi = [
    FlashMode.off,
    FlashMode.auto,
    FlashMode.always,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _kamera = _varsayilanKamera();
    _kameraBaslat(_kamera);
  }

  CameraDescription? _varsayilanKamera() {
    if (cameras.isEmpty) return null;
    for (final k in cameras) {
      if (k.lensDirection == CameraLensDirection.back) return k;
    }
    return cameras.first;
  }

  CameraDescription? _digerKamera() {
    if (cameras.length < 2 || _kamera == null) return null;
    final yon = _kamera!.lensDirection;
    for (final k in cameras) {
      if (k.lensDirection != yon) return k;
    }
    return null;
  }

  // Önce eski kamera kapanır, kısa bekleme, sonra yeni kamera açılır.
  Future<void> _kameraBaslat(CameraDescription? kamera) async {
    if (kamera == null) {
      if (mounted) {
        setState(() => _hata = metin(
              'Bu cihazda kullanılabilir kamera bulunamadı.',
              'No usable camera found on this device.',
            ));
      }
      return;
    }
    if (_kameraGecisiVar) return;
    _kameraGecisiVar = true;

    final eski = _controller;
    if (mounted) {
      setState(() {
        _controller = null;
        _hata = null;
        _kamera = kamera;
      });
    }

    try {
      await eski?.dispose();
    } catch (_) {}
    await Future.delayed(const Duration(milliseconds: 400));

    final presetler = kamera.lensDirection == CameraLensDirection.front
        ? [ResolutionPreset.medium, ResolutionPreset.low]
        : [ResolutionPreset.high, ResolutionPreset.medium];

    for (final preset in presetler) {
      final yeni = CameraController(kamera, preset, enableAudio: false);
      try {
        await yeni.initialize();

        try {
          _maksZoom = await yeni.getMaxZoomLevel();
        } catch (_) {
          _maksZoom = 1.0;
        }
        if (_maksZoom.isNaN || _maksZoom < 1.0) _maksZoom = 1.0;
        _zoom = 1.0;

        try {
          await yeni.setFlashMode(_flas);
        } catch (_) {}

        if (!mounted) {
          await yeni.dispose();
          _kameraGecisiVar = false;
          return;
        }
        setState(() => _controller = yeni);
        _kameraGecisiVar = false;
        return;
      } catch (e, s) {
        debugPrint('KAMERA HATA ($preset): $e\n$s');
        try {
          await yeni.dispose();
        } catch (_) {}
        await Future.delayed(const Duration(milliseconds: 300));
      }
    }

    _kameraGecisiVar = false;
    if (mounted) {
      setState(() => _hata = metin(
            'Kamera açılamadı. Tekrar dene.',
            'Could not open camera. Try again.',
          ));
    }
  }

  Future<void> _kameraDegistir() async {
    final yeni = _digerKamera();
    if (yeni == null || _kameraGecisiVar) return;
    if (yeni.lensDirection == CameraLensDirection.front) {
      _flas = FlashMode.off;
    }
    await _kameraBaslat(yeni);
  }

  IconData get _flasIkon {
    switch (_flas) {
      case FlashMode.off:
        return Icons.flash_off_rounded;
      case FlashMode.auto:
        return Icons.flash_auto_rounded;
      case FlashMode.always:
        return Icons.flash_on_rounded;
      case FlashMode.torch:
        return Icons.highlight_rounded;
    }
  }

  Future<void> _flasDegistir() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      _bilgi(metin('Kamera hazır değil.', 'Camera is not ready.'));
      return;
    }

    if (_kamera?.lensDirection == CameraLensDirection.front) {
      _bilgi(metin(
        'Ön kamerada flaş kullanılamaz.',
        'Flash is not available on the front camera.',
      ));
      return;
    }

    final sonraki =
        _flasSirasi[(_flasSirasi.indexOf(_flas) + 1) % _flasSirasi.length];
    try {
      await c.setFlashMode(sonraki);
      setState(() => _flas = sonraki);
    } catch (_) {
      _bilgi(metin(
        'Bu kamerada flaş desteklenmiyor.',
        'Flash is not supported on this camera.',
      ));
    }
  }

  Future<void> _zoomAyarla(double deger) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final z = deger.clamp(1.0, _maksZoom).toDouble();
    setState(() => _zoom = z);
    try {
      await c.setZoomLevel(z);
    } catch (_) {}
  }

  void _olcekBasla(ScaleStartDetails detay) {
    _baslangicZoom = _zoom;
  }

  void _olcekGuncelle(ScaleUpdateDetails detay) {
    if (detay.pointerCount >= 2 && _maksZoom > 1.01) {
      _zoomAyarla((_baslangicZoom ?? 1.0) * detay.scale);
    } else if (detay.pointerCount == 1) {
      setState(() => _overlayOffset += detay.focalPointDelta);
    }
  }

  // Deklanşör: zamanlayıcı varsa geri sayım, geri sayım sürerken basılırsa iptal
  Future<void> _deklansorBasildi() async {
    if (_geriSayim != null) {
      _geriSayimIptal = true;
      setState(() => _geriSayim = null);
      return;
    }
    if (_zamanlayici == 0) {
      await _fotografCek();
      return;
    }

    _geriSayimIptal = false;
    for (int i = _zamanlayici; i > 0; i--) {
      if (!mounted || _geriSayimIptal) return;
      setState(() => _geriSayim = i);
      await Future.delayed(const Duration(seconds: 1));
    }
    if (!mounted || _geriSayimIptal) return;
    setState(() => _geriSayim = null);
    await _fotografCek();
  }

  Future<void> _fotografCek() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _kaydediliyor) return;

    setState(() => _kaydediliyor = true);
    try {
      final XFile foto = await c.takePicture();
      _sonCekim = File(foto.path);

      if (mounted) setState(() => _flasYanibi = true);
      await Future.delayed(const Duration(milliseconds: 120));
      if (mounted) setState(() => _flasYanibi = false);

      try {
        await Gal.putImage(foto.path, album: 'Pose!');
      } on GalException {
        await Gal.putImage(foto.path);
      }

      _bilgi(metin(
        'Fotoğraf galeriye kaydedildi ✓',
        'Photo saved to gallery ✓',
      ));

      await _kameraBaslat(_kamera);
    } catch (e) {
      _bilgi(metin(
        'Fotoğraf kaydedilemedi: $e',
        'Could not save photo: $e',
      ));
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  void _bilgi(String mesaj) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(mesaj),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1600),
        ),
      );
  }

  void _oranDegistir() {
    setState(() {
      _oranModu =
          _OranModu.values[(_oranModu.index + 1) % _OranModu.values.length];
    });
  }

  IconData get _oranIkon {
    switch (_oranModu) {
      case _OranModu.tam:
        return Icons.fullscreen_rounded;
      case _OranModu.dort3:
        return Icons.crop_portrait_rounded;
      case _OranModu.kare:
        return Icons.crop_square_rounded;
    }
  }

  void _galeriyeGit() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const GalleryPage()),
    );
  }

  // Referans işlemleri
  void _referansiOrtala() {
    setState(() => _overlayOffset = Offset.zero);
  }

  Future<void> _referansiDegistir() async {
    final secilen = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (secilen == null || !mounted) return;
    setState(() {
      _referans = File(secilen.path);
      _overlayOffset = Offset.zero;
    });
  }

  void _sonCekimiReferansYap() {
    final f = _sonCekim;
    if (f == null) {
      _bilgi(metin(
        'Bu oturumda henüz çekim yok.',
        'No photo taken in this session yet.',
      ));
      return;
    }
    setState(() {
      _referans = f;
      _overlayOffset = Offset.zero;
    });
  }

  // Üç nokta menüsü: alt sayfa
  void _menuAc() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      metin('Zamanlayıcı', 'Timer'),
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [0, 3, 5, 10].map((s) {
                        return ChoiceChip(
                          label: Text(
                            s == 0
                                ? metin('Kapalı', 'Off')
                                : metin('$s sn', '$s s'),
                          ),
                          selected: _zamanlayici == s,
                          selectedColor: _vurgu,
                          labelStyle: TextStyle(
                            color: _zamanlayici == s
                                ? _arkaPlan
                                : Colors.white,
                          ),
                          onSelected: (_) {
                            setState(() => _zamanlayici = s);
                            setSheet(() {});
                          },
                        );
                      }).toList(),
                    ),
                    const Divider(color: Colors.white12, height: 28),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(metin('Kılavuz çizgileri', 'Grid lines')),
                      value: _kilavuz,
                      onChanged: (v) {
                        setState(() => _kilavuz = v);
                        setSheet(() {});
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.center_focus_strong_rounded),
                      title: Text(
                        metin('Referansı ortala', 'Center reference'),
                      ),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _referansiOrtala();
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.image_search_rounded),
                      title: Text(
                        metin('Referansı değiştir', 'Change reference'),
                      ),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _referansiDegistir();
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history_rounded),
                      title: Text(
                        metin(
                          'Son çekimi referans yap',
                          'Use last photo as reference',
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _sonCekimiReferansYap();
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (state == AppLifecycleState.paused) {
      if (c != null && c.value.isInitialized) {
        c.dispose();
        if (mounted) setState(() => _controller = null);
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && !_kameraGecisiVar) {
        _kameraBaslat(_kamera);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Arayüz parçaları
  // -------------------------------------------------------------------------

  Widget _yuvarlakButon({
    required IconData icon,
    VoidCallback? onTap,
    bool aktif = false,
  }) {
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(
            icon,
            size: 24,
            color: onTap == null
                ? Colors.white24
                : (aktif ? _vurgu : Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _sliderSatiri({
    required IconData ikon,
    required String etiket,
    required String degerText,
    required double deger,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        Icon(ikon, size: 18, color: Colors.white54),
        const SizedBox(width: 8),
        SizedBox(
          width: 84,
          child: Text(
            etiket,
            style: const TextStyle(fontSize: 12, color: Colors.white60),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              activeTrackColor: _vurgu,
              thumbColor: _vurgu,
            ),
            child: Slider(
              value: deger,
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 46,
          child: Text(
            degerText,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
        ),
      ],
    );
  }

  Widget _deklansor(bool hazir) {
    final pasif = (_kaydediliyor || !hazir) && _geriSayim == null;
    return GestureDetector(
      onTap: pasif ? null : _deklansorBasildi,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: pasif ? Colors.white38 : Colors.white,
            width: 4,
          ),
        ),
        padding: const EdgeInsets.all(5),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: pasif ? Colors.white24 : Colors.white,
          ),
          child: _kaydediliyor
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.black54,
                  ),
                )
              : null,
        ),
      ),
    );
  }

  Widget _kameraOnizleme(CameraController c) {
    final boyut = c.value.previewSize;
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: boyut?.height ?? 1080,
          height: boyut?.width ?? 1920,
          child: CameraPreview(c, key: ValueKey(c)),
        ),
      ),
    );
  }

  Widget _yukleniyorVeyaHata() {
    if (_hata != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_rounded,
                size: 56,
                color: Colors.white38,
              ),
              const SizedBox(height: 16),
              Text(
                _hata!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: Colors.white70),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => _kameraBaslat(_kamera ?? _varsayilanKamera()),
                child: Text(metin('Tekrar Dene', 'Retry')),
              ),
            ],
          ),
        ),
      );
    }
    return const Center(
      child: SizedBox(
        width: 36,
        height: 36,
        child: CircularProgressIndicator(
          strokeWidth: 3,
          color: _vurgu,
        ),
      ),
    );
  }

  Widget _kameraKatmani() {
    final c = _controller;
    final hazir = c != null && c.value.isInitialized;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (hazir) _kameraOnizleme(c) else _yukleniyorVeyaHata(),
        if (hazir)
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: _seffaflik,
                child: Transform.translate(
                  offset: _overlayOffset,
                  child: Transform(
                    alignment: Alignment.center,
                    transform: _overlayAynalandi
                        ? (Matrix4.identity()..scale(-1.0, 1.0, 1.0))
                        : Matrix4.identity(),
                    child: Image.file(
                      _referans,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (hazir && _kilavuz)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _KilavuzPainter()),
            ),
          ),
        if (hazir)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onScaleStart: _olcekBasla,
              onScaleUpdate: _olcekGuncelle,
            ),
          ),
      ],
    );
  }

  Widget _oranliGoster(Widget child) {
    switch (_oranModu) {
      case _OranModu.tam:
        return child;
      case _OranModu.dort3:
        return AspectRatio(aspectRatio: 3 / 4, child: ClipRect(child: child));
      case _OranModu.kare:
        return AspectRatio(aspectRatio: 1, child: ClipRect(child: child));
    }
  }

  // Üst bar: yarı şeffaf, kameranın üstünde
  Widget _ustBar() {
    final hazir = _controller != null && _controller!.value.isInitialized;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.6),
            Colors.transparent,
          ],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 20),
      child: Row(
        children: [
          _yuvarlakButon(
            icon: Icons.arrow_back_rounded,
            onTap: () => Navigator.pop(context),
          ),
          const Spacer(),
          _yuvarlakButon(
            icon: Icons.flip_rounded,
            onTap: () =>
                setState(() => _overlayAynalandi = !_overlayAynalandi),
            aktif: _overlayAynalandi,
          ),
          const SizedBox(width: 8),
          _yuvarlakButon(icon: _oranIkon, onTap: _oranDegistir),
          const SizedBox(width: 8),
          _yuvarlakButon(
            icon: _flasIkon,
            onTap: hazir ? _flasDegistir : null,
            aktif: _flas != FlashMode.off,
          ),
          const SizedBox(width: 8),
          _yuvarlakButon(icon: Icons.more_horiz_rounded, onTap: _menuAc),
        ],
      ),
    );
  }

  // Alt bar: yarı şeffaf, kameranın üstünde
  Widget _altBar(bool hazir, CameraDescription? digerKamera) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            _panel.withValues(alpha: 0.9),
            _panel.withValues(alpha: 0.55),
            Colors.transparent,
          ],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _sliderSatiri(
            ikon: Icons.opacity_rounded,
            etiket: metin('Referans', 'Reference'),
            degerText: '${(_seffaflik * 100).round()}%',
            deger: _seffaflik,
            min: 0,
            max: 1,
            onChanged: (v) => setState(() => _seffaflik = v),
          ),
          if (_maksZoom > 1.01)
            _sliderSatiri(
              ikon: Icons.zoom_out_rounded,
              etiket: metin('Yakınlaştırma', 'Zoom'),
              degerText: '${_zoom.toStringAsFixed(1)}x',
              deger: _zoom.clamp(1.0, _maksZoom).toDouble(),
              min: 1.0,
              max: _maksZoom,
              onChanged: _zoomAyarla,
            ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _yuvarlakButon(
                icon: Icons.photo_library_rounded,
                onTap: _galeriyeGit,
              ),
              _deklansor(hazir),
              _yuvarlakButon(
                icon: Icons.flip_camera_android_rounded,
                onTap: (digerKamera != null && hazir && !_kameraGecisiVar)
                    ? _kameraDegistir
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hazir = _controller != null && _controller!.value.isInitialized;
    final digerKamera = _digerKamera();

    // Kamera sayfasında tünel yok: kamera açılırken sadece küçük gösterge var.
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Kamera: oran modu burada uygulanır
          Center(child: _oranliGoster(_kameraKatmani())),

          // Üst bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(bottom: false, child: _ustBar()),
          ),

          // Geri sayım (dokunuşu engellemez)
          if (_geriSayim != null)
            IgnorePointer(
              child: Center(
                child: Text(
                  '$_geriSayim',
                  style: const TextStyle(
                    fontSize: 120,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    shadows: [Shadow(blurRadius: 16, color: Colors.black54)],
                  ),
                ),
              ),
            ),

          // Alt bar
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(top: false, child: _altBar(hazir, digerKamera)),
          ),

          // Flaş animasyonu
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _flasYanibi ? 0.85 : 0.0,
              duration: const Duration(milliseconds: 100),
              child: Container(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

// Üçte bir kılavuz çizgileri
class _KilavuzPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (int i = 1; i < 3; i++) {
      final x = size.width * i / 3;
      final y = size.height * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// Galeri ekranı
// ---------------------------------------------------------------------------

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  List<AssetEntity> _fotograflar = [];
  bool _yukleniyor = true;
  String? _hata;

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  Future<void> _yukle() async {
    final izin = await PhotoManager.requestPermissionExtend();
    if (!izin.isAuth && !izin.hasAccess) {
      setState(() {
        _hata = metin(
          'Galeriye erişim izni verilmedi.',
          'Gallery access was not granted.',
        );
        _yukleniyor = false;
      });
      return;
    }

    try {
      final albumler = await PhotoManager.getAssetPathList(
        type: RequestType.image,
      );

      AssetPathEntity? hedef;
      for (final a in albumler) {
        if (a.name == 'Pose!') {
          hedef = a;
          break;
        }
      }
      hedef ??= albumler.isNotEmpty ? albumler.first : null;

      if (hedef == null) {
        setState(() {
          _fotograflar = [];
          _yukleniyor = false;
        });
        return;
      }

      final liste = await hedef.getAssetListPaged(page: 0, size: 200);
      setState(() {
        _fotograflar = liste;
        _yukleniyor = false;
      });
    } catch (e) {
      setState(() {
        _hata = metin(
          'Fotoğraflar yüklenemedi: $e',
          'Could not load photos: $e',
        );
        _yukleniyor = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _arkaPlan,
      appBar: AppBar(
        backgroundColor: _arkaPlan,
        title: Text(metin('Galeri', 'Gallery')),
      ),
      body: RefreshIndicator(
        onRefresh: () {
          setState(() => _yukleniyor = true);
          return _yukle();
        },
        child: _icerik(),
      ),
    );
  }

  Widget _icerik() {
    if (_yukleniyor) {
      return const Center(child: CircularProgressIndicator(color: _vurgu));
    }
    if (_hata != null) {
      return ListView(
        children: [
          const SizedBox(height: 120),
          const Icon(Icons.lock_outline_rounded,
              size: 56, color: Colors.white38),
          const SizedBox(height: 16),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _hata!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: FilledButton(
              onPressed: openAppSettings,
              child: Text(metin('Ayarları Aç', 'Open Settings')),
            ),
          ),
        ],
      );
    }
    if (_fotograflar.isEmpty) {
      return Center(
        child: Text(
          metin('Henüz fotoğraf yok.', 'No photos yet.'),
          style: const TextStyle(color: Colors.white54),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: _fotograflar.length,
      itemBuilder: (context, i) {
        final foto = _fotograflar[i];
        return GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FotoDetayPage(asset: foto),
            ),
          ),
          child: FutureBuilder<Uint8List?>(
            future: foto.thumbnailDataWithSize(const ThumbnailSize(300, 300)),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return Container(color: Colors.white10);
              }
              return Image.memory(snapshot.data!, fit: BoxFit.cover);
            },
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Fotoğraf detayı: tam ekran, yakınlaştırılabilir, paylaşılabilir
// ---------------------------------------------------------------------------

class FotoDetayPage extends StatelessWidget {
  final AssetEntity asset;

  const FotoDetayPage({super.key, required this.asset});

  Future<void> _paylas(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final dosya = await asset.file;
    if (dosya == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(metin(
            'Fotoğraf paylaşılamadı.',
            'Could not share photo.',
          )),
        ),
      );
      return;
    }
    await Share.shareXFiles(
      [XFile(dosya.path)],
      text: metin('Pose! ile çekildi', 'Taken with Pose!'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            onPressed: () => _paylas(context),
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: FutureBuilder<Uint8List?>(
            future: asset.originBytes,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const CircularProgressIndicator(color: _vurgu);
              }
              return Image.memory(snapshot.data!);
            },
          ),
        ),
      ),
    );
  }
}
