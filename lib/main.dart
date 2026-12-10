import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

List<CameraDescription> cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  cameras = await availableCameras();
  runApp(const PoseApp());
}

const Color _arkaPlan = Color(0xFF0B0B0F);
const Color _panel = Color(0xFF16161D);
const Color _vurgu = Color(0xFFFFD166);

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
// Açılış ekranı
// ---------------------------------------------------------------------------

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Future<void> _resimSec(BuildContext context) async {
    final XFile? secilen =
        await ImagePicker().pickImage(source: ImageSource.gallery);
    if (secilen == null || !context.mounted) return;

    // Kamera iznini resim seçildikten sonra iste
    final durum = await Permission.camera.request();
    if (!context.mounted) return;
    if (!durum.isGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Kamerayı kullanmak için izin gerekli.'),
          action: durum.isPermanentlyDenied
              ? SnackBarAction(label: 'Ayarlar', onPressed: openAppSettings)
              : null,
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CameraOverlayPage(referansResim: File(secilen.path)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF17171F), _arkaPlan],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    color: _vurgu,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: const Icon(
                    Icons.photo_camera_front_rounded,
                    size: 56,
                    color: _arkaPlan,
                  ),
                ),
                const SizedBox(height: 28),
                const Text(
                  'Pose!',
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.5,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Referans fotoğrafını seç,\naynı pozu yakala.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.4,
                    color: Colors.white60,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _resimSec(context),
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('Resim Seç'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _vurgu,
                      foregroundColor: _arkaPlan,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      textStyle: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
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

  double _seffaflik = 0.5; // referans resmin opaklığı
  double _zoom = 1.0;
  double _maksZoom = 1.0;
  double? _baslangicZoom;

  FlashMode _flas = FlashMode.off;
  bool _kaydediliyor = false;
  bool _flasYanibi = false;
  String? _hata;

  bool _overlayAynalandi = false;
  Offset _overlayOffset = Offset.zero;
  _OranModu _oranModu = _OranModu.tam;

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

  Future<void> _kameraBaslat(CameraDescription? kamera) async {
    if (kamera == null) {
      setState(() {
        _hata = 'Bu cihazda kullanılabilir kamera bulunamadı.';
      });
      return;
    }

    final eski = _controller;
    setState(() {
      _controller = null;
      _hata = null;
    });

    final yeni = CameraController(
      kamera,
      kamera.lensDirection == CameraLensDirection.front
          ? ResolutionPreset.medium
          : ResolutionPreset.high,
      enableAudio: false,
    );

    try {
      await yeni.initialize();

      // Zoom sınırlarını al (desteklenmiyorsa 1.0'da kal)
      try {
        _maksZoom = await yeni.getMaxZoomLevel();
      } catch (_) {
        _maksZoom = 1.0;
      }
      if (_maksZoom.isNaN || _maksZoom < 1.0) _maksZoom = 1.0;
      _zoom = 1.0;

      // Seçili flaş modunu yeni kameraya uygula
      try {
        await yeni.setFlashMode(_flas);
      } catch (_) {
        // Kamera flaş desteklemiyorsa sessizce geç
      }

      await eski?.dispose();

      if (!mounted) {
        await yeni.dispose();
        return;
      }
      setState(() {
        _kamera = kamera;
        _controller = yeni;
      });
    } catch (e, s) {
      await yeni.dispose();
      debugPrint('KAMERA HATA: $e\n$s');
      if (mounted) {
        setState(() => _hata = 'Kamera başlatılamadı: $e');
      }
    }
  }

  Future<void> _kameraDegistir() async {
    final yeni = _digerKamera();
    if (yeni == null) return;
    // Ön kameraya geçerken flaş desteği çoğunlukla yoktur; kapalıya al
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
    if (c == null || !c.value.isInitialized) return;

    if (_kamera?.lensDirection == CameraLensDirection.front) {
      _bilgi('Ön kamerada flaş kullanılamaz.');
      return;
    }

    final sonraki =
        _flasSirasi[(_flasSirasi.indexOf(_flas) + 1) % _flasSirasi.length];
    try {
      await c.setFlashMode(sonraki);
      setState(() => _flas = sonraki);
    } catch (_) {
      _bilgi('Bu kamerada flaş desteklenmiyor.');
    }
  }

  Future<void> _zoomAyarla(double deger) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final z = deger.clamp(1.0, _maksZoom).toDouble();
    setState(() => _zoom = z);
    try {
      await c.setZoomLevel(z);
    } catch (_) {
      // Zoom desteklenmiyorsa sessizce geç
    }
  }

  void _olcekBasla(ScaleStartDetails detay) {
    _baslangicZoom = _zoom;
  }

  void _olcekGuncelle(ScaleUpdateDetails detay) {
    if (detay.pointerCount >= 2 && _maksZoom > 1.01) {
      _zoomAyarla((_baslangicZoom ?? 1.0) * detay.scale);
    } else if (detay.pointerCount == 1) {
      // Tek parmak: referans resmi sürükle (konumlandır)
      setState(() => _overlayOffset += detay.focalPointDelta);
    }
  }

  Future<void> _fotografCek() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _kaydediliyor) return;

    setState(() => _kaydediliyor = true);
    try {
      final XFile foto = await c.takePicture();

      // Çekimden sonra preview donmasın diye tazele
      try {
        await c.pausePreview();
        await c.resumePreview();
      } catch (_) {}

      // Kısa beyaz flaş animasyonu
      if (mounted) setState(() => _flasYanibi = true);
      await Future.delayed(const Duration(milliseconds: 120));
      if (mounted) setState(() => _flasYanibi = false);

      try {
        await Gal.putImage(foto.path, album: 'Pose!');
      } on GalException {
        // Albüm oluşturulamazsa varsayılan konuma kaydet
        await Gal.putImage(foto.path);
      }

      _bilgi('Fotoğraf galeriye kaydedildi ✓');
    } catch (e) {
      _bilgi('Fotoğraf kaydedilemedi: $e');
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;

    if (state == AppLifecycleState.inactive) {
      c.dispose();
      if (mounted) setState(() => _controller = null);
    } else if (state == AppLifecycleState.resumed) {
      _kameraBaslat(_kamera);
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
    Color? renk,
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
            color: aktif ? _vurgu : (renk ?? Colors.white),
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
              thumbShape:
                  const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape:
                  const RoundSliderOverlayShape(overlayRadius: 14),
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

  Widget _deklansor() {
    return GestureDetector(
      onTap: _kaydediliyor ? null : _fotografCek,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 4),
        ),
        padding: const EdgeInsets.all(5),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _kaydediliyor ? Colors.white38 : Colors.white,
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
          child: CameraPreview(c),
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
                child: const Text('Tekrar Dene'),
              ),
            ],
          ),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator(color: _vurgu));
  }

  // Kamera önizlemesi + referans resim katmanı + dokunma algılayıcısı.
  // Oran moduna göre sarmalanmak üzere ayrı bir widget olarak tutuluyor.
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
                      widget.referansResim,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ),

        // Tek parmak: resmi sürükle / iki parmak: zoom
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

  // Seçili orana göre kamera katmanını sarar (tam ekran / 3:4 / 1:1).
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

  Widget _altPanel(CameraController c) {
    final digerKamera = _digerKamera();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _sliderSatiri(
            ikon: Icons.opacity_rounded,
            etiket: 'Referans',
            degerText: '${(_seffaflik * 100).round()}%',
            deger: _seffaflik,
            min: 0,
            max: 1,
            onChanged: (v) => setState(() => _seffaflik = v),
          ),
          if (_maksZoom > 1.01)
            _sliderSatiri(
              ikon: Icons.zoom_out_rounded,
              etiket: 'Yakınlaştırma',
              degerText: '${_zoom.toStringAsFixed(1)}x',
              deger: _zoom.clamp(1.0, _maksZoom).toDouble(),
              min: 1.0,
              max: _maksZoom,
              onChanged: _zoomAyarla,
            ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _yuvarlakButon(
                icon: Icons.flip_rounded,
                onTap: () =>
                    setState(() => _overlayAynalandi = !_overlayAynalandi),
                aktif: _overlayAynalandi,
              ),
              const SizedBox(width: 16),
              _yuvarlakButon(
                icon: _oranIkon,
                onTap: _oranDegistir,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (digerKamera != null)
                _yuvarlakButon(
                  icon: Icons.flip_camera_android_rounded,
                  onTap: _kameraDegistir,
                )
              else
                const SizedBox(width: 44),
              _deklansor(),
              _yuvarlakButon(
                icon: _flasIkon,
                onTap: _flasDegistir,
                aktif: _flas != FlashMode.off,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final hazir = c != null && c.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.black),
          Center(child: _oranliGoster(_kameraKatmani())),

          // Flaş animasyonu
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _flasYanibi ? 0.85 : 0.0,
              duration: const Duration(milliseconds: 100),
              child: Container(color: Colors.white),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Row(
                    children: [
                      _yuvarlakButon(
                        icon: Icons.arrow_back_rounded,
                        onTap: () => Navigator.pop(context),
                      ),
                      const Expanded(
                        child: Text(
                          'Pose!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            shadows: [
                              Shadow(blurRadius: 8, color: Colors.black54),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 44),
                    ],
                  ),
                ),
                const Spacer(),
                if (hazir) _altPanel(c),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
