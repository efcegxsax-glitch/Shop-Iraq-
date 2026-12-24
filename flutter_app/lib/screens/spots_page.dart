import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart' show iraqGovernorates, normalizeGov;
import '../data/spots.dart';
import '../widgets/common.dart';
import '../widgets/embed/gmap.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show MyProfile;

// أماكن الدراسة (website js/spots.js). Two views: Google Maps itself (its real libraries and
// cafés near the student or in the governorate), and the students' places on a map of our own.

const spTypeIcons = <String, IconData>{
  'lib': Icons.local_library_outlined,
  'cafe': Icons.local_cafe_outlined,
  'hall': Icons.chair_alt_outlined,
  'uni': Icons.school_outlined,
  'other': Icons.place_outlined,
};
const spFeatIcons = <String, IconData>{
  'wifi': Icons.wifi,
  'power': Icons.electrical_services,
  'ac': Icons.ac_unit,
  'quiet': Icons.volume_off_outlined,
  'coffee': Icons.local_drink_outlined,
  'free': Icons.verified_outlined,
};

Color _typeColor(String t) => Color(spTypes[t]?.$2 ?? 0xFFE11D48);
ll.LatLng _ll((double, double) p) => ll.LatLng(p.$1, p.$2);

TileLayer _tiles(String layer) => layer == 'sat'
    ? TileLayer(
        urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
        userAgentPackageName: 'iq.akadmy.app',
        maxZoom: 19,
      )
    : TileLayer(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        userAgentPackageName: 'iq.akadmy.app',
        maxZoom: 19,
      );

List<Widget> _layers(String layer) => [
  _tiles(layer),
  if (layer == 'sat')
    TileLayer(
      urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
      userAgentPackageName: 'iq.akadmy.app',
      maxZoom: 19,
    ),
  SimpleAttributionLayer.singleLink(
    text: layer == 'sat' ? 'Esri' : '© OpenStreetMap',
    alignment: Alignment.topLeft,
  ),
];

Widget spStars(double v, {double size = 14}) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (var i = 1; i <= 5; i++)
      Icon(
        v >= i - .25
            ? Icons.star_rounded
            : v >= i - .75
            ? Icons.star_half_rounded
            : Icons.star_outline_rounded,
        size: size,
        color: const Color(0xFFF59E0B),
      ),
  ],
);

Widget _openTag(({bool open, bool soon, String txt}) st, {bool big = false}) {
  final c = Color(st.open ? (st.soon ? 0xFFD97706 : 0xFF16A34A) : 0xFFDC2626);
  return Container(
    padding: EdgeInsets.symmetric(
      horizontal: big ? 10 : 6,
      vertical: big ? 6 : 2,
    ),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (big) ...[
          Icon(Icons.schedule, size: 16, color: c),
          const SizedBox(width: 6),
        ],
        Text(
          st.txt,
          style: TextStyle(
            color: c,
            fontSize: big ? 13 : 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

Future<(double, double)?> _locate(BuildContext context) async {
  void toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));
  try {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      toast('اسمح للتطبيق يعرف موقعك من الإعدادات');
      return null;
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return (p.latitude, p.longitude);
  } catch (_) {
    toast('ما كدرت أحدد موقعك');
    return null;
  }
}

class SpotsPage extends StatefulWidget {
  const SpotsPage({super.key, this.showTiles = true});

  /// Off in tests (no network for map tiles).
  final bool showTiles;

  @override
  State<SpotsPage> createState() => _SpotsPageState();
}

class _SpotsPageState extends State<SpotsPage> {
  final store = SpotsStore.instance;
  final _map = MapController();
  bool _mapReady = false;
  String gov = 'بغداد',
      view = 'google',
      layer = 'map',
      sel = '',
      gq = 'lib',
      gfocus = '';
  String? _fitted;
  (double, double)? me;
  final SpFilters on = {};
  WebViewController? _web;
  String _webSrc = '';

  bool get _canEmbed => !kIsWeb && WebViewPlatform.instance != null;

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
    store.listen();
    _initGov();
  }

  Future<void> _initGov() async {
    final saved = await SpotsStore.savedGov();
    var g = spGovC.containsKey(saved) ? saved : '';
    if (g.isEmpty && Auth.instance.signedIn) {
      final p = await MyProfile.get();
      final m = normalizeGov('${p['governorate'] ?? ''}'.trim());
      if (spGovC.containsKey(m)) g = m;
    }
    if (!mounted) return;
    setState(() => gov = g.isEmpty ? 'بغداد' : g);
    _google();
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    store.stop();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _fit();
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  // ---------- Google ----------
  ({String q, (double, double) ll, int z}) _gQuery() {
    final x = gfocus.isNotEmpty ? store.spots[gfocus] : null;
    final g = spGq[gq] ?? spGq['lib']!;
    if (x != null) return (q: '${x.lat},${x.lng} (${x.n})', ll: x.ll, z: 17);
    if (me != null) return (q: g.$2, ll: me!, z: 15);
    return (q: '${g.$1} $gov', ll: spGovC[gov]!, z: 13);
  }

  String _gSrc() {
    final g = _gQuery();
    return 'https://maps.google.com/maps?q=${Uri.encodeComponent(g.q)}&ll=${g.ll.$1},${g.ll.$2}&sll=${g.ll.$1},${g.ll.$2}&z=${g.z}&hl=ar${layer == 'sat' ? '&t=k' : ''}&output=embed';
  }

  void _google() {
    if (!_canEmbed || view != 'google') return;
    final src = _gSrc();
    if (src == _webSrc) return;
    _webSrc = src;
    _web ??= WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted);
    _web!.loadRequest(Uri.parse(src));
  }

  void _gOpen() => launchUrl(
    Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(_gQuery().q)}',
    ),
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  );

  // ---------- map ----------
  void _fit({bool force = false}) {
    if (!_mapReady || view != 'app' || !store.loaded) return;
    if (!force && _fitted == gov) return;
    final pts = store.inGov(gov).map((x) => _ll(x.ll)).toList();
    if (pts.isEmpty) {
      if (force) _map.move(_ll(spGovC[gov]!), 12);
      return;
    }
    _fitted = gov;
    if (pts.length == 1) {
      _map.move(pts.first, 15);
    } else {
      _map.fitCamera(
        CameraFit.coordinates(
          coordinates: pts,
          padding: const EdgeInsets.fromLTRB(40, 60, 40, 260),
          maxZoom: 16,
        ),
      );
    }
  }

  void _select(Spot x, {bool fromMap = false}) {
    setState(() => sel = x.id);
    if (view == 'google') {
      setState(() => gfocus = x.id);
      _google();
      _detail(x);
      return;
    }
    if (_mapReady) {
      _map.move(_ll(x.ll), _map.camera.zoom < 15 ? 15 : _map.camera.zoom);
    }
    if (!fromMap) _detail(x);
  }

  Future<void> _detail(Spot x) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SpotDetailPage(id: x.id, me: me),
      ),
    );
  }

  Future<void> _locateMe() async {
    final p = await _locate(context);
    if (p == null || !mounted) return;
    setState(() {
      me = p;
      gfocus = '';
    });
    final near = spNearestGov(p);
    if (near.$1 != gov && near.$2 < 60000) _setGov(near.$1, keepView: true);
    _google();
    if (_mapReady) _map.move(_ll(p), 14);
  }

  void _setGov(String g, {bool keepView = false}) {
    if (!spGovC.containsKey(g)) return;
    setState(() {
      gov = g;
      sel = '';
      gfocus = '';
    });
    SpotsStore.saveGov(g);
    _google();
    if (!keepView) _fit(force: true);
  }

  Future<void> _pickGov() async {
    final counts = <String, int>{};
    for (final x in store.spots.values) {
      counts[x.g] = (counts[x.g] ?? 0) + 1;
    }
    final g = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (bc) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'اختار المحافظة',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final g in spGovC.keys)
                    ChoiceChip(
                      selected: g == gov,
                      label: Text(
                        '$g${counts[g] != null ? ' (${counts[g]})' : ''}',
                      ),
                      onSelected: (_) => Navigator.pop(bc, g),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (g != null) _setGov(g);
  }

  void _toggle(String k) => setState(() {
    on[k] = !(on[k] ?? false);
    if (k == 's_f' && on['s_f']!) on['s_m'] = false;
    if (k == 's_m' && on['s_m']!) on['s_f'] = false;
  });

  Future<void> _add() async {
    if (!Auth.instance.signedIn) {
      _toast('سجّل دخولك حتى تضيف مكان');
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
      return;
    }
    final c = _mapReady ? _map.camera.center : null;
    final start = me != null && spHav(me!, spGovC[gov]!) < 60000
        ? me!
        : c != null
        ? (c.latitude, c.longitude)
        : spGovC[gov]!;
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SpotAddPage(start: start, showTiles: widget.showTiles),
      ),
    );
    if (sent == true && mounted) {
      await showDialog<void>(
        context: context,
        builder: (dc) => AlertDialog(
          icon: const Icon(Icons.celebration_outlined, size: 40),
          title: const Text('وصل المكان، شكراً إلك'),
          content: const Text(
            'الإدارة راح تراجعه، ولمن ينقبل يطلع لكل طلاب المحافظة وتاخذ 50 نقطة.',
            textAlign: TextAlign.center,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dc),
              child: const Text('تمام'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final inGov = store.inGov(gov);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          _top(inGov.length),
          SizedBox(height: 48, child: _filters()),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: view == 'google' ? _googleView() : _appMap(),
                ),
                DraggableScrollableSheet(
                  key: ValueKey(view),
                  initialChildSize: view == 'google' ? .2 : .4,
                  minChildSize: .12,
                  maxChildSize: .92,
                  builder: (_, sc) => _sheet(sc),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _top(int n) {
    final pad = MediaQuery.paddingOf(context).top;
    Widget act(String tip, IconData ic, VoidCallback f) => IconButton(
      tooltip: tip,
      onPressed: f,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: .12),
        foregroundColor: _gold,
      ),
      icon: AkIcon(ic, size: 20),
    );
    Widget seg(String v, String label, IconData ic) {
      final on = view == v;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            setState(() => view = v);
            _google();
            WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
            decoration: BoxDecoration(
              color: on ? _gold : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AkIcon(ic, size: 16, color: on ? _ink : Colors.white70),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: on ? _ink : Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(10, pad + 6, 10, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _Contours())),
          Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'رجوع',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'أماكن الدراسة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'مكتبات ومقاهي هادئة قريبة منك',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: _gold, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  act(
                    layer == 'sat' ? 'خارطة الشوارع' : 'صورة القمر الصناعي',
                    layer == 'sat'
                        ? Icons.map_outlined
                        : Icons.satellite_alt_outlined,
                    () {
                      setState(() => layer = layer == 'sat' ? 'map' : 'sat');
                      _google();
                    },
                  ),
                  const SizedBox(width: 4),
                  act('موقعي', Icons.my_location, _locateMe),
                  const SizedBox(width: 4),
                  act('ضيف مكان', Icons.add_location_alt_outlined, _add),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  InkWell(
                    onTap: _pickGov,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.place,
                            size: 17,
                            color: AppColors.copper,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            gov,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: _ink,
                              fontSize: 13,
                            ),
                          ),
                          const Icon(
                            Icons.expand_more,
                            size: 17,
                            color: AppColors.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        children: [
                          seg('google', 'خارطة Google', Icons.public),
                          seg(
                            'app',
                            'أماكن الطلاب${store.spots.isNotEmpty ? ' ($n)' : ''}',
                            Icons.school_outlined,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    Widget chip(String label, bool onNow, VoidCallback tap, {IconData? icon}) =>
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 6),
          child: Material(
            color: onNow ? _ink : Colors.white,
            shape: StadiumBorder(
              side: BorderSide(color: onNow ? _ink : AppColors.border),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: tap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 11),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      AkIcon(
                        icon,
                        size: 15,
                        color: onNow ? _gold : AppColors.green,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: onNow ? Colors.white : _ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    final x = gfocus.isNotEmpty ? store.spots[gfocus] : null;
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      children: view == 'google'
          ? [
              if (x != null)
                chip(x.n, true, () {
                  setState(() => gfocus = '');
                  _google();
                }, icon: Icons.close),
              for (final e in spGq.entries)
                chip(e.value.$1, x == null && gq == e.key, () {
                  setState(() {
                    gq = e.key;
                    gfocus = '';
                  });
                  _google();
                }, icon: spTypeIcons[e.key]),
              chip(
                'افتحها بـ Google Maps',
                false,
                _gOpen,
                icon: Icons.open_in_new,
              ),
            ]
          : [
              chip(
                'مفتوح هسه',
                on['open'] == true,
                () => _toggle('open'),
                icon: Icons.schedule,
              ),
              for (final k in spTypes.keys.where((k) => k != 'other'))
                chip(
                  spTypes[k]!.$1,
                  on['t_$k'] == true,
                  () => _toggle('t_$k'),
                  icon: spTypeIcons[k],
                ),
              for (final (k, l) in const [
                ('wifi', 'واي فاي'),
                ('power', 'كهرباء'),
                ('ac', 'تبريد'),
                ('free', 'مجاني'),
              ])
                chip(
                  l,
                  on['f_$k'] == true,
                  () => _toggle('f_$k'),
                  icon: spFeatIcons[k],
                ),
              chip('للبنات', on['s_f'] == true, () => _toggle('s_f')),
              chip('للأولاد', on['s_m'] == true, () => _toggle('s_m')),
            ],
    );
  }

  Widget _googleView() {
    if (_canEmbed && _web != null) return WebViewWidget(controller: _web!);
    if (kIsWeb) {
      final f = webIframe(_gSrc());
      if (f != null) return f;
    }
    // the web build (and tests): Google Maps opens outside
    final g = _gQuery();
    return Container(
      color: const Color(0xFFE8F0EA),
      alignment: Alignment.topCenter,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.map_outlined, size: 48, color: AppColors.green),
          const SizedBox(height: 8),
          Text(
            'دوّر على "${g.q}" بخارطة Google',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _gOpen,
            icon: const Icon(Icons.open_in_new),
            label: const Text('افتح خارطة Google'),
          ),
        ],
      ),
    );
  }

  Widget _appMap() {
    final list = store.filtered(gov, on, me, DateTime.now());
    final now = DateTime.now();
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: _ll(spGovC[gov]!),
        initialZoom: 12,
        onMapReady: () {
          _mapReady = true;
          _fitted = null;
          _fit();
        },
        onTap: (_, _) {
          if (sel.isNotEmpty) setState(() => sel = '');
        },
      ),
      children: [
        if (widget.showTiles) ..._layers(layer),
        MarkerLayer(
          markers: [
            for (final x in list)
              Marker(
                point: _ll(x.ll),
                width: 44,
                height: 52,
                alignment: Alignment.topCenter,
                child: GestureDetector(
                  onTap: () => _select(x, fromMap: true),
                  child: _pin(
                    x,
                    store.hereAt(x.id).length,
                    spOpenState(x.h, now)?.open == false,
                  ),
                ),
              ),
            if (me != null)
              Marker(
                point: _ll(me!),
                width: 22,
                height: 22,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x552563EB),
                        blurRadius: 10,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _pin(Spot x, int here, bool closed) {
    final c = _typeColor(x.t), isSel = sel == x.id;
    return Opacity(
      opacity: closed ? .6 : 1,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: isSel ? 40 : 34,
                height: isSel ? 40 : 34,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: x.feat ? const Color(0xFFF59E0B) : Colors.white,
                    width: 3,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x44000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(spTypeIcons[x.t], color: Colors.white, size: 18),
              ),
              CustomPaint(size: const Size(10, 8), painter: _TipPainter(c)),
            ],
          ),
          if (here > 0)
            Positioned(
              top: -4,
              right: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(
                  '$here',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sheet(ScrollController sc) {
    final all = store.inGov(gov);
    final now = DateTime.now();
    final list = store.filtered(gov, on, me, now);
    final nHere = all.fold<int>(0, (a, x) => a + store.hereAt(x.id).length);
    return Material(
      color: AppColors.bg,
      elevation: 12,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: ListView(
        controller: sc,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.green, _ink],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const AkIcon(
                  Icons.local_library_rounded,
                  color: _gold,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      view == 'google'
                          ? 'أماكن أضافها الطلاب بـ$gov (${list.length})'
                          : '${list.length} ${list.length == 1 ? 'مكان' : 'أماكن'} للدراسة بـ$gov',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: _ink,
                      ),
                    ),
                    Row(
                      children: [
                        if (nHere > 0) ...[
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF16A34A),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                        ],
                        Flexible(
                          child: Text(
                            nHere > 0
                                ? '$nHere يدرسون هسه'
                                : me != null
                                ? 'مرتبة حسب الأقرب إلك'
                                : 'اضغط زر الموقع حتى ترتب حسب الأقرب',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: nHere > 0
                                  ? const Color(0xFF16A34A)
                                  : AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!store.loaded)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (all.isEmpty)
            Column(
              children: [
                const SizedBox(height: 8),
                const Icon(
                  Icons.local_library_outlined,
                  size: 44,
                  color: AppColors.muted,
                ),
                Text(
                  'بعد ماكو أماكن بـ$gov',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                    'تعرف مكتبة أو مقهى هادئ تدرس بيه؟ ضيفه وخلي طلاب محافظتك يستفادون، وتاخذ 50 نقطة لمن ينقبل.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _add,
                  icon: const AkIcon(Icons.add),
                  label: const Text('ضيف أول مكان'),
                ),
              ],
            )
          else if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'ماكو مكان بهاي الفلاتر. شيل بعضها.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            )
          else
            for (final x in list) _card(x, now),
        ],
      ),
    );
  }

  Widget _card(Spot x, DateTime now) {
    final c = _typeColor(x.t), st = spOpenState(x.h, now), r = store.rate(x.id);
    final here = store.hereAt(x.id).length;
    final d = me == null ? null : spHav(me!, x.ll);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      elevation: sel == x.id ? 4 : 0,
      shadowColor: c.withValues(alpha: .4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: sel == x.id ? c : (x.feat ? _gold : AppColors.border),
          width: sel == x.id || x.feat ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _select(x),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [c, c.withValues(alpha: .35)],
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 80,
                    height: 80,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (x.img.isNotEmpty)
                          NetImage(x.img, fit: BoxFit.cover)
                        else
                          ColoredBox(
                            color: c.withValues(alpha: .12),
                            child: Icon(spTypeIcons[x.t], color: c, size: 32),
                          ),
                        if (x.feat)
                          const Positioned(
                            top: 4,
                            right: 4,
                            child: _Badge('مميز', AppColors.copper),
                          ),
                        if (here > 0)
                          Positioned(
                            bottom: 4,
                            right: 4,
                            child: _Badge('$here هنا', const Color(0xFF16A34A)),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      x.n,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: _ink,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 8,
                      children: [
                        Text(
                          spTypes[x.t]!.$1,
                          style: TextStyle(
                            color: c,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (d != null)
                          Text(
                            spFmtKm(d),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        if (x.sex != 'all' && spSex[x.sex] != null)
                          Text(
                            spSex[x.sex]!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    if (r.n > 0)
                      Row(
                        children: [
                          spStars(r.avg, size: 13),
                          const SizedBox(width: 4),
                          Text(
                            '${r.avg.toStringAsFixed(1)} (${r.n})',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      )
                    else
                      const Text(
                        'جديد، ما مقيّم بعد',
                        style: TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                    if (st != null) ...[
                      const SizedBox(height: 4),
                      _openTag(st),
                    ],
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final k in spFeats.keys)
                          if (x.hasFeat(k))
                            Tooltip(
                              message: spFeats[k]!,
                              child: Icon(
                                spFeatIcons[k],
                                size: 15,
                                color: AppColors.muted,
                              ),
                            ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _TipPainter extends CustomPainter {
  _TipPainter(this.c);
  final Color c;

  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(
    Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width / 2, s.height)
      ..close(),
    Paint()..color = c,
  );

  @override
  bool shouldRepaint(covariant _TipPainter old) => old.c != c;
}

// ---------------------------------------------------------------------------
// One place
// ---------------------------------------------------------------------------

class SpotDetailPage extends StatefulWidget {
  const SpotDetailPage({super.key, required this.id, this.me});
  final String id;
  final (double, double)? me;

  @override
  State<SpotDetailPage> createState() => _SpotDetailPageState();
}

class _SpotDetailPageState extends State<SpotDetailPage> {
  final store = SpotsStore.instance;
  final _rev = TextEditingController();
  int pick = 0;
  String full = '';
  bool _filled = false, _busy = false;

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
    store.fullImg(widget.id).then((v) {
      if (mounted) setState(() => full = v);
    });
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    _rev.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Map? get _mine {
    final uid = Auth.instance.uid;
    final r = store.rates[widget.id];
    return uid != null && r is Map && r[uid] is Map ? r[uid] as Map : null;
  }

  Future<void> _saveRate(Spot x) async {
    final v = pick > 0
        ? pick
        : (_mine?['s'] is num ? (_mine!['s'] as num).toInt() : 0);
    if (v == 0) return _toast('اختار عدد النجوم');
    setState(() => _busy = true);
    final ok = await store.saveRate(x, v, _rev.text, await MyProfile.get());
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) pick = 0;
    });
    _toast(ok ? 'شكراً، انحفظ تقييمك' : 'ما انحفظ، تأكد من النت');
  }

  Future<void> _here(Spot x) async {
    if (!Auth.instance.signedIn) {
      _toast('سجّل دخولك أول');
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
      return;
    }
    final (ok, nowHere) = await store.toggleHere(x, await MyProfile.get());
    if (!mounted) return;
    _toast(
      !ok
          ? 'ما انحفظ، تأكد من النت'
          : nowHere
          ? 'انضفت، زملائك يشوفون إنك هنا لـ 3 ساعات'
          : 'انشال اسمك من المكان',
    );
  }

  void _share(Spot x) {
    final url =
        'https://www.google.com/maps/search/?api=1&query=${x.lat},${x.lng}';
    SharePlus.instance.share(
      ShareParams(
        title: x.n,
        text:
            '${x.n} (${spTypes[x.t]!.$1}) مكان حلو للدراسة بـ${x.g}، لكيته بتطبيق أكـادمي السادس\n$url',
      ),
    );
  }

  void _zoom(String img) => showDialog<void>(
    context: context,
    builder: (dc) => GestureDetector(
      onTap: () => Navigator.pop(dc),
      child: InteractiveViewer(child: NetImage(img, fit: BoxFit.contain)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final x = store.spots[widget.id];
    if (x == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.place_outlined,
          text: 'هذا المكان ما موجود',
        ),
      );
    }
    final uid = Auth.instance.uid;
    final c = _typeColor(x.t),
        st = spOpenState(x.h, DateTime.now()),
        r = store.rate(x.id);
    final here = store.hereAt(x.id), meHere = here.any((h) => h['u'] == uid);
    final mine = _mine;
    if (!_filled && mine != null) {
      _filled = true;
      _rev.text = '${mine['c'] ?? ''}';
    }
    final d = widget.me == null ? null : spHav(widget.me!, x.ll);
    final img = full.isNotEmpty ? full : x.img;
    final h = x.h;
    final hours = h.isEmpty
        ? ''
        : '${h['a24'] == true ? 'مفتوح 24 ساعة' : '${spHm12(h['o'])} – ${spHm12(h['c'])}'}${h['fri'] == true ? ' · مسدود الجمعة' : ''}';
    final cur = pick > 0
        ? pick
        : (mine?['s'] is num ? (mine!['s'] as num).toInt() : 0);
    Widget h3(String t) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(
        t,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
    );
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 220,
            backgroundColor: c,
            foregroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              background: img.isNotEmpty
                  ? GestureDetector(
                      onTap: () => _zoom(img),
                      child: NetImage(img, fit: BoxFit.cover),
                    )
                  : ColoredBox(
                      color: c.withValues(alpha: .85),
                      child: Icon(
                        spTypeIcons[x.t],
                        color: Colors.white,
                        size: 72,
                      ),
                    ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            sliver: SliverList.list(
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Chip(
                      avatar: Icon(spTypeIcons[x.t], size: 16, color: c),
                      label: Text(spTypes[x.t]!.$1),
                    ),
                    if (x.feat) const Chip(label: Text('مكان مميز')),
                    if (x.sex != 'all' && spSex[x.sex] != null)
                      Chip(label: Text(spSex[x.sex]!)),
                    if (d != null) Chip(label: Text('${spFmtKm(d)} منك')),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  x.n,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.pin_drop_outlined,
                      size: 16,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        x.addr.isNotEmpty ? '${x.addr}، ${x.g}' : x.g,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (r.n > 0)
                  Row(
                    children: [
                      Text(
                        r.avg.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(width: 6),
                      spStars(r.avg, size: 18),
                      const SizedBox(width: 6),
                      Text(
                        '${r.n} تقييم',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ],
                  )
                else
                  const Text(
                    'ما مقيّم بعد، كون أول واحد يقيّمه',
                    style: TextStyle(color: AppColors.muted),
                  ),
                if (st != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _openTag(st, big: true),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(
                          'https://www.google.com/maps/dir/?api=1&destination=${x.lat},${x.lng}',
                        ),
                        mode: LaunchMode.externalApplication,
                        webOnlyWindowName: '_blank',
                      ),
                      icon: const Icon(Icons.navigation_outlined),
                      label: const Text('وديني'),
                    ),
                    (meHere ? FilledButton.tonalIcon : OutlinedButton.icon)(
                      onPressed: () => _here(x),
                      icon: AkIcon(
                        meHere ? Icons.check : Icons.menu_book_outlined,
                      ),
                      label: Text(meHere ? 'أنا هنا' : 'أدرس هنا هسه'),
                    ),
                    if (x.ph.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => launchUrl(Uri.parse('tel:${x.ph}')),
                        icon: const Icon(Icons.call_outlined),
                        label: const Text('اتصل'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _share(x),
                      icon: const AkIcon(Icons.share_outlined),
                      label: const Text('شارك'),
                    ),
                  ],
                ),
                if (here.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        for (final p in here.take(6))
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 2),
                            child: CircleAvatar(
                              radius: 13,
                              backgroundColor: const Color(0xFF16A34A),
                              child: Text(
                                '${p['n'] ?? '؟'}'.trim().isEmpty
                                    ? '؟'
                                    : '${p['n']}'.trim().substring(0, 1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${here.length} ${here.length == 1 ? 'طالب يدرس' : 'طلاب يدرسون'} هنا هسه',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${here.take(3).map((h) => h['n']).join('، ')}${here.length > 3 ? ' وغيرهم' : ''}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                h3('الخدمات'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final k in spFeats.keys)
                      Chip(
                        avatar: Icon(
                          spFeatIcons[k],
                          size: 16,
                          color: x.hasFeat(k)
                              ? AppColors.green
                              : AppColors.border,
                        ),
                        label: Text(
                          spFeats[k]!,
                          style: TextStyle(
                            color: x.hasFeat(k)
                                ? AppColors.text
                                : AppColors.muted,
                            decoration: x.hasFeat(k)
                                ? null
                                : TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                  ],
                ),
                if (hours.isNotEmpty || x.price.isNotEmpty) ...[
                  h3('التفاصيل'),
                  if (hours.isNotEmpty)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_available_outlined),
                      title: const Text('الدوام'),
                      trailing: Text(
                        hours,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  if (x.price.isNotEmpty)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const AkIcon(
                        Icons.account_balance_wallet_outlined,
                      ),
                      title: const Text('السعر'),
                      trailing: Text(
                        x.price,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
                h3('التقييمات'),
                if (uid != null) ...[
                  Row(
                    children: [
                      for (var i = 1; i <= 5; i++)
                        IconButton(
                          tooltip: '$i نجوم',
                          onPressed: () => setState(() => pick = i),
                          icon: Icon(
                            cur >= i
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: const Color(0xFFF59E0B),
                            size: 30,
                          ),
                        ),
                    ],
                  ),
                  TextField(
                    controller: _rev,
                    maxLength: 200,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText:
                          'شلون المكان؟ مثلاً: هادئ الصبح، الكهرباء ما تنكطع',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton(
                      onPressed: _busy ? null : () => _saveRate(x),
                      child: Text(mine != null ? 'حدّث تقييمي' : 'أضف تقييمي'),
                    ),
                  ),
                ],
                if (r.list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text(
                      'ماكو تقييمات بعد.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                for (final v in r.list.take(30))
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: cardDecoration(radius: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${v['n'] ?? 'طالب'}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            spStars((v['s'] as num).toDouble(), size: 12),
                            const Spacer(),
                            if (v['at'] is num)
                              Text(
                                () {
                                  final t = DateTime.fromMillisecondsSinceEpoch(
                                    (v['at'] as num).toInt(),
                                  );
                                  return '${t.year}/${t.month}/${t.day}';
                                }(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.muted,
                                ),
                              ),
                          ],
                        ),
                        if ('${v['c'] ?? ''}'.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text('${v['c']}'),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Suggesting a place: pick the spot on the map, then the form
// ---------------------------------------------------------------------------

class SpotAddPage extends StatefulWidget {
  const SpotAddPage({super.key, required this.start, this.showTiles = true});
  final (double, double) start;
  final bool showTiles;

  @override
  State<SpotAddPage> createState() => _SpotAddPageState();
}

class _SpotAddPageState extends State<SpotAddPage> {
  final _map = MapController();
  String layer = 'map';
  bool _ready = false;

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _done() async {
    final c = _ready ? _map.camera.center : _ll(widget.start);
    if (c.latitude < 29 ||
        c.latitude > 37.5 ||
        c.longitude < 38.5 ||
        c.longitude > 48.8) {
      return _toast('المكان لازم يكون داخل العراق');
    }
    final lat = double.parse(c.latitude.toStringAsFixed(6));
    final lng = double.parse(c.longitude.toStringAsFixed(6));
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SpotFormPage(lat: lat, lng: lng, gov: spNearestGov((lat, lng)).$1),
      ),
    );
    if (sent == true && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('وين المكان؟'),
        actions: [
          IconButton(
            onPressed: () =>
                setState(() => layer = layer == 'sat' ? 'map' : 'sat'),
            icon: Icon(
              layer == 'sat'
                  ? Icons.map_outlined
                  : Icons.satellite_alt_outlined,
            ),
          ),
          IconButton(
            tooltip: 'موقعي',
            onPressed: () async {
              final p = await _locate(context);
              if (p != null && _ready) _map.move(_ll(p), 17);
            },
            icon: const Icon(Icons.my_location),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _ll(widget.start),
              initialZoom: 16,
              onMapReady: () => _ready = true,
            ),
            children: [if (widget.showTiles) ..._layers(layer)],
          ),
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 40),
                child: Icon(
                  Icons.location_on,
                  size: 48,
                  color: Color(0xFFE11D48),
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: const Text(
                  'حرّك الخارطة لحد ما يصير الدبوس فوق المكان بالضبط',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 24,
            left: 24,
            right: 24,
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _done,
                    icon: const AkIcon(Icons.check),
                    label: const Text('هنا المكان'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('إلغاء'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SpotFormPage extends StatefulWidget {
  const SpotFormPage({
    super.key,
    required this.lat,
    required this.lng,
    required this.gov,
  });
  final double lat, lng;
  final String gov;

  @override
  State<SpotFormPage> createState() => _SpotFormPageState();
}

class _SpotFormPageState extends State<SpotFormPage> {
  final _n = TextEditingController(),
      _a = TextEditingController(),
      _p = TextEditingController(),
      _ph = TextEditingController();
  late String g = widget.gov;
  String t = 'lib', sex = 'all', o = '08:00', c = '22:00';
  bool a24 = false, fri = false, _busy = false;
  final f = <String, bool>{};
  String? thumb, fullImg;

  @override
  void dispose() {
    for (final x in [_n, _a, _p, _ph]) {
      x.dispose();
    }
    super.dispose();
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _img() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x == null) return;
    final b = await x.readAsBytes();
    final th = spShrink(b, 520, 78, 80000), fu = spShrink(b, 1400, 82, 400000);
    if (th == null || fu == null) return _toast('ما كدرت أقرا الصورة');
    if (mounted) {
      setState(() {
        thumb = th;
        fullImg = fu;
      });
    }
  }

  Future<void> _time(bool open) async {
    final m = spToMin(open ? o : c) ?? 0;
    final r = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (r == null) return;
    final s =
        '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}';
    setState(() => open ? o = s : c = s);
  }

  Future<void> _send() async {
    final n = _n.text.trim(), ph = _ph.text.replaceAll(RegExp(r'[\s-]'), '');
    if (n.isEmpty) return _toast('اكتب اسم المكان');
    if (ph.isNotEmpty && !RegExp(r'^[+]?[0-9]{7,15}$').hasMatch(ph)) {
      return _toast('رقم الهاتف مو صحيح');
    }
    final uid = Auth.instance.uid;
    if (uid == null) return _toast('سجّل دخولك أول');
    final addr = _a.text.trim(), price = _p.text.trim();
    final rec = <String, dynamic>{
      'n': n.length > 60 ? n.substring(0, 60) : n,
      't': t,
      'g': g,
      'lat': widget.lat,
      'lng': widget.lng,
      'by': uid,
      'at': DateTime.now().millisecondsSinceEpoch,
      'sex': sex,
      'h': {
        if (a24) 'a24': true else ...{'o': o, 'c': c},
        if (fri) 'fri': true,
      },
      if (f.values.any((v) => v))
        'f': {
          for (final e in f.entries)
            if (e.value) e.key: true,
        },
      if (addr.isNotEmpty)
        'addr': addr.length > 150 ? addr.substring(0, 150) : addr,
      if (f['free'] != true && price.isNotEmpty)
        'price': price.length > 40 ? price.substring(0, 40) : price,
      if (ph.isNotEmpty) 'ph': ph,
      'img': ?thumb,
    };
    setState(() => _busy = true);
    final code = await SpotsStore.instance.submit(rec, fullImage: fullImg);
    if (!mounted) return;
    setState(() => _busy = false);
    if (code == 200) {
      Navigator.pop(context, true);
    } else {
      _toast(
        code == 401 || code == 403
            ? 'الإضافة بعدها ما مفعلة، بلّغ الإدارة'
            : 'ما انرسل، تأكد من النت',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(s, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('ضيف مكان للدراسة')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          InkWell(
            onTap: _img,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              height: 150,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.chip,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: thumb != null
                  ? NetImage(thumb!, fit: BoxFit.cover)
                  : const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AkIcon(Icons.photo_camera_outlined, size: 36),
                        Text(
                          'صورة المكان',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'صورة وحدة واضحة من الداخل تفرق هواية',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          label('اسم المكان *'),
          TextField(
            controller: _n,
            maxLength: 60,
            decoration: const InputDecoration(
              hintText: 'مثلاً: مكتبة المتنبي العامة',
              border: OutlineInputBorder(),
            ),
          ),
          label('النوع'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in spTypes.entries)
                ChoiceChip(
                  selected: t == e.key,
                  avatar: Icon(
                    spTypeIcons[e.key],
                    size: 16,
                    color: Color(e.value.$2),
                  ),
                  label: Text(e.value.$1),
                  onSelected: (_) => setState(() => t = e.key),
                ),
            ],
          ),
          label('أقرب نقطة دالة'),
          TextField(
            controller: _a,
            maxLength: 150,
            decoration: const InputDecoration(
              hintText: 'مثلاً: شارع الربيعي، قرب مطعم ...',
              border: OutlineInputBorder(),
            ),
          ),
          label('المحافظة'),
          DropdownButtonFormField<String>(
            initialValue: iraqGovernorates.contains(g) ? g : 'بغداد',
            items: [
              for (final x in spGovC.keys)
                DropdownMenuItem(value: x, child: Text(x)),
            ],
            onChanged: (v) => setState(() => g = v ?? g),
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          label('الدوام'),
          if (!a24)
            Row(
              children: [
                const Text('من'),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: () => _time(true),
                  child: Text(spHm12(o)),
                ),
                const SizedBox(width: 12),
                const Text('إلى'),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: () => _time(false),
                  child: Text(spHm12(c)),
                ),
              ],
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              FilterChip(
                selected: a24,
                label: const Text('مفتوح 24 ساعة'),
                onSelected: (v) => setState(() => a24 = v),
              ),
              FilterChip(
                selected: fri,
                label: const Text('مسدود الجمعة'),
                onSelected: (v) => setState(() => fri = v),
              ),
            ],
          ),
          label('الخدمات'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in spFeats.entries)
                FilterChip(
                  selected: f[e.key] == true,
                  avatar: Icon(spFeatIcons[e.key], size: 16),
                  label: Text(e.value),
                  onSelected: (v) => setState(() => f[e.key] = v),
                ),
            ],
          ),
          label('لمن؟'),
          Wrap(
            spacing: 6,
            children: [
              for (final e in spSex.entries)
                ChoiceChip(
                  selected: sex == e.key,
                  label: Text(e.value),
                  onSelected: (_) => setState(() => sex = e.key),
                ),
            ],
          ),
          if (f['free'] != true) ...[
            label('السعر (اختياري)'),
            TextField(
              controller: _p,
              maxLength: 40,
              decoration: const InputDecoration(
                hintText: 'مثلاً: 2,000 دينار الساعة',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          label('رقم الهاتف (اختياري)'),
          TextField(
            controller: _ph,
            maxLength: 16,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              hintText: '07XXXXXXXXX',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 18,
                color: AppColors.green,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'المكان يطلع للطلاب بعد ما تراجعه الإدارة، ولمن ينقبل تاخذ 50 نقطة.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy ? null : _send,
            icon: const AkIcon(Icons.send),
            label: const Text('أرسل المكان'),
          ),
        ],
      ),
    );
  }
}

class _Contours extends CustomPainter {
  const _Contours();

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: .07);
    for (var i = 1; i <= 5; i++) {
      c.drawOval(
        Rect.fromCenter(
          center: Offset(s.width * .12, s.height * .9),
          width: i * 70.0,
          height: i * 44.0,
        ),
        p,
      );
    }
    final g = Paint()..color = _gold.withValues(alpha: .22);
    c.drawCircle(Offset(s.width * .12, s.height * .9), 4, g);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

const _ink = Color(0xFF0E3522);
const _gold = Color(0xFFE9C987);
