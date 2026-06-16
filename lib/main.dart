import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const OrderTrackApp());
}

// ─────────────────────────── PALETTE ──────────────────────────────
class AppColors {
  static const bg = Color(0xFFF7F8FA);
  static const card = Color(0xFFFFFFFF);
  static const primary = Color(0xFF111827);
  static const accent = Color(0xFF4F46E5);
  static const secondary = Color(0xFF06B6D4);
  static const success = Color(0xFF10B981);
  static const text = Color(0xFF111827);
  static const subtext = Color(0xFF6B7280);
  static const border = Color(0xFFE5E7EB);
  static const shadow = Color(0x14000000);

  static const accentGlow = Color(0x334F46E5);
  static const successGlow = Color(0x3310B981);
  static const secondaryGlow = Color(0x3306B6D4);
}

// ─────────────────────────── STAGES ───────────────────────────────
enum TrackingStage { placed, packed, inTransit, outForDelivery, delivered }

const _stageLabels = {
  TrackingStage.placed: 'Order Placed',
  TrackingStage.packed: 'Packed',
  TrackingStage.inTransit: 'In Transit',
  TrackingStage.outForDelivery: 'Out For Delivery',
  TrackingStage.delivered: 'Delivered',
};

const _stageSubLabels = {
  TrackingStage.placed: 'Confirmed & processing',
  TrackingStage.packed: 'Carefully wrapped',
  TrackingStage.inTransit: 'On the move',
  TrackingStage.outForDelivery: 'Almost there',
  TrackingStage.delivered: 'Enjoy your order',
};

const _stageIcons = {
  TrackingStage.placed: Icons.receipt_long_rounded,
  TrackingStage.packed: Icons.inventory_2_rounded,
  TrackingStage.inTransit: Icons.local_shipping_rounded,
  TrackingStage.outForDelivery: Icons.two_wheeler_rounded,
  TrackingStage.delivered: Icons.home_rounded,
};

// ─────────────────────────── APP ──────────────────────────────────
class OrderTrackApp extends StatelessWidget {
  const OrderTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Order Tracking',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: AppColors.bg,
      ),
      home: const OrderTrackScreen(),
    );
  }
}

// ─────────────────────────── MAIN SCREEN ──────────────────────────
class OrderTrackScreen extends StatefulWidget {
  const OrderTrackScreen({super.key});

  @override
  State<OrderTrackScreen> createState() => _OrderTrackScreenState();
}

class _OrderTrackScreenState extends State<OrderTrackScreen>
    with TickerProviderStateMixin {
  // Header reveal
  late AnimationController _headerCtrl;
  late Animation<double> _headerFade;
  late Animation<Offset> _headerSlide;

  // Card float
  late AnimationController _cardFloatCtrl;
  late Animation<double> _cardFloat;

  // Package indicator position (0→1 along timeline)
  late AnimationController _packageCtrl;
  late Animation<double> _packagePos;

  // Per-stage node animations
  final List<AnimationController> _nodeCtrl = [];
  final List<Animation<double>> _nodeScale = [];
  final List<Animation<double>> _nodeGlow = [];
  final List<AnimationController> _rippleCtrl = [];
  final List<Animation<double>> _rippleRadius = [];
  final List<Animation<double>> _rippleOpacity = [];

  // Line fill (0→1 between stages i and i+1)
  final List<AnimationController> _lineCtrl = [];
  final List<Animation<double>> _lineFill = [];

  // Delivery success burst
  late AnimationController _successCtrl;
  late Animation<double> _successPulse;
  late Animation<double> _successBurst;
  late Animation<double> _successIconScale;
  late Animation<double> _successTextFade;

  // Background particles
  late AnimationController _particleCtrl;

  // Glow trail on package
  late AnimationController _trailCtrl;
  late Animation<double> _trailGlow;

  // Speed-blur for out-for-delivery
  late AnimationController _speedCtrl;
  late Animation<double> _speedBlur;

  final int _stageCount = TrackingStage.values.length;
  int _currentStageIdx = -1;
  bool _deliveryComplete = false;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _startSequence();
  }

  void _setupAnimations() {
    // Header
    _headerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _headerFade = CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOut);
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(
        CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOutCubic));

    // Card float
    _cardFloatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat(reverse: true);
    _cardFloat = Tween<double>(begin: 0, end: 6).animate(
      CurvedAnimation(parent: _cardFloatCtrl, curve: Curves.easeInOut),
    );

    // Package indicator
    _packageCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _packagePos = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _packageCtrl, curve: Curves.easeInOutCubic),
    );

    // Trail glow
    _trailCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _trailGlow = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _trailCtrl, curve: Curves.easeInOut),
    );

    // Speed blur (for out-for-delivery stage)
    _speedCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _speedBlur = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _speedCtrl, curve: Curves.easeOut),
    );

    // Nodes, ripples, lines
    for (int i = 0; i < _stageCount; i++) {
      final nodeCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 500),
      );
      _nodeCtrl.add(nodeCtrl);
      _nodeScale.add(
        TweenSequence([
          TweenSequenceItem(
            tween: Tween<double>(begin: 1.0, end: 1.5)
                .chain(CurveTween(curve: Curves.easeOut)),
            weight: 40,
          ),
          TweenSequenceItem(
            tween: Tween<double>(begin: 1.5, end: 1.0)
                .chain(CurveTween(curve: Curves.elasticOut)),
            weight: 60,
          ),
        ]).animate(nodeCtrl),
      );
      _nodeGlow.add(
        Tween<double>(begin: 0, end: 1).animate(
          CurvedAnimation(parent: nodeCtrl, curve: Curves.easeOut),
        ),
      );

      final rippleCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 800),
      );
      _rippleCtrl.add(rippleCtrl);
      _rippleRadius.add(
        Tween<double>(begin: 0, end: 40).animate(
          CurvedAnimation(parent: rippleCtrl, curve: Curves.easeOut),
        ),
      );
      _rippleOpacity.add(
        Tween<double>(begin: 0.6, end: 0).animate(
          CurvedAnimation(parent: rippleCtrl, curve: Curves.easeIn),
        ),
      );

      if (i < _stageCount - 1) {
        final lineCtrl = AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 700),
        );
        _lineCtrl.add(lineCtrl);
        _lineFill.add(
          CurvedAnimation(parent: lineCtrl, curve: Curves.easeInOut),
        );
      }
    }

    // Success
    _successCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _successPulse = Tween<double>(begin: 0.8, end: 1.08).animate(
      CurvedAnimation(
        parent: _successCtrl,
        curve: const Interval(0.0, 0.4, curve: Curves.elasticOut),
      ),
    );
    _successBurst = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _successCtrl,
        curve: const Interval(0.1, 0.5, curve: Curves.easeOut),
      ),
    );
    _successIconScale = TweenSequence([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.2)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.2, end: 1.0)
            .chain(CurveTween(curve: Curves.elasticOut)),
        weight: 50,
      ),
    ]).animate(
      CurvedAnimation(
        parent: _successCtrl,
        curve: const Interval(0.2, 0.8),
      ),
    );
    _successTextFade = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _successCtrl,
        curve: const Interval(0.6, 1.0, curve: Curves.easeOut),
      ),
    );

    // Particles
    _particleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
  }

  Future<void> _startSequence() async {
    await Future.delayed(const Duration(milliseconds: 400));
    _headerCtrl.forward();

    await Future.delayed(const Duration(milliseconds: 700));

    for (int i = 0; i < _stageCount; i++) {
      await Future.delayed(const Duration(milliseconds: 300));

      _packageCtrl.animateTo(
        i / (_stageCount - 1),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutCubic,
      );

      if (i == 3) {
        _speedCtrl.forward().then((_) => _speedCtrl.reverse());
      }

      await Future.delayed(const Duration(milliseconds: 550));

      HapticFeedback.lightImpact();

      setState(() => _currentStageIdx = i);
      _nodeCtrl[i].forward();
      _rippleCtrl[i].forward();

      if (i < _stageCount - 1) {
        await Future.delayed(const Duration(milliseconds: 250));
        _lineCtrl[i].forward();
      }

      await Future.delayed(const Duration(milliseconds: 800));
    }

    await Future.delayed(const Duration(milliseconds: 400));
    HapticFeedback.heavyImpact();
    setState(() => _deliveryComplete = true);
    _successCtrl.forward();

    await Future.delayed(const Duration(milliseconds: 600));
    HapticFeedback.mediumImpact();
  }

  @override
  void dispose() {
    _headerCtrl.dispose();
    _cardFloatCtrl.dispose();
    _packageCtrl.dispose();
    _trailCtrl.dispose();
    _speedCtrl.dispose();
    for (final c in _nodeCtrl) {
      c.dispose();
    }
    for (final c in _rippleCtrl) {
      c.dispose();
    }
    for (final c in _lineCtrl) {
      c.dispose();
    }
    _successCtrl.dispose();
    _particleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          const _AmbientBackground(),
          AnimatedBuilder(
            animation: _particleCtrl,
            builder: (_, __) => CustomPaint(
              painter: _ParticlePainter(_particleCtrl.value),
              size: MediaQuery.of(context).size,
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 32),
                  _buildHeader(),
                  const SizedBox(height: 32),
                  _buildPackageCard(),
                  const SizedBox(height: 40),
                  _buildTimeline(),
                  const SizedBox(height: 32),
                  if (_deliveryComplete) _buildSuccessBanner(),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return SlideTransition(
      position: _headerSlide,
      child: FadeTransition(
        opacity: _headerFade,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accentGlow,
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.local_shipping_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'ORDER TRACKING',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                    letterSpacing: 2.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Track your\npackage.',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
                height: 1.1,
                letterSpacing: -1.2,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Real-time updates • Premium tracking',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.subtext,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPackageCard() {
    return AnimatedBuilder(
      animation: _cardFloat,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, -_cardFloat.value),
        child: child,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadow,
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
            BoxShadow(
              color: AppColors.accentGlow.withValues(alpha: 0.06),
              blurRadius: 48,
              offset: const Offset(0, 24),
            ),
          ],
          border: Border.all(color: AppColors.border, width: 0.5),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1E1B4B), Color(0xFF312E81)],
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.15),
                          width: 0.5,
                        ),
                      ),
                      child: const _PackageIllustration(),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _currentStageIdx >= 0
                                  ? _stageLabels[TrackingStage
                                      .values[_currentStageIdx]]!
                                  : 'Processing',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF6EE7B7),
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'MacBook Pro 16"',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '#TRK-2024-8847',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.55),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white38,
                      size: 20,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    _CardStat(
                      label: 'Est. Delivery',
                      value: 'Today, 6 PM',
                      icon: Icons.schedule_rounded,
                      color: AppColors.accent,
                    ),
                    Container(
                      width: 0.5,
                      height: 40,
                      color: AppColors.border,
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                    ),
                    _CardStat(
                      label: 'Distance',
                      value: '2.4 km',
                      icon: Icons.location_on_rounded,
                      color: AppColors.secondary,
                    ),
                    Container(
                      width: 0.5,
                      height: 40,
                      color: AppColors.border,
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                    ),
                    _CardStat(
                      label: 'Weight',
                      value: '2.1 kg',
                      icon: Icons.scale_rounded,
                      color: AppColors.success,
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

  Widget _buildTimeline() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Shipment Progress',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                  letterSpacing: -0.4,
                ),
              ),
              AnimatedBuilder(
                animation: _packageCtrl,
                builder: (_, __) {
                  final pct = (_currentStageIdx + 1) * 100 ~/ _stageCount;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      '$pct%',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accent,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 28),
          LayoutBuilder(
            builder: (context, constraints) {
              return AnimatedBuilder(
                animation: Listenable.merge([
                  _packageCtrl,
                  _trailCtrl,
                  _speedCtrl,
                  ..._nodeCtrl,
                  ..._rippleCtrl,
                  ..._lineCtrl,
                ]),
                builder: (context, _) {
                  return _TimelineWidget(
                    stageCount: _stageCount,
                    currentStageIdx: _currentStageIdx,
                    packagePos: _packagePos.value,
                    trailGlow: _trailGlow.value,
                    speedBlur: _speedBlur.value,
                    nodeScales: _nodeScale.map((a) => a.value).toList(),
                    nodeGlows: _nodeGlow.map((a) => a.value).toList(),
                    rippleRadii: _rippleRadius.map((a) => a.value).toList(),
                    rippleOpacities:
                        _rippleOpacity.map((a) => a.value).toList(),
                    lineFills: _lineFill.map((a) => a.value).toList(),
                    deliveryComplete: _deliveryComplete,
                    successPulse:
                        _deliveryComplete ? _successPulse.value : 1.0,
                    width: constraints.maxWidth,
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessBanner() {
    return AnimatedBuilder(
      animation: _successCtrl,
      builder: (_, __) {
        return Transform.scale(
          scale: _successPulse.value,
          child: Opacity(
            opacity: _successCtrl.value.clamp(0.0, 1.0),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF065F46), Color(0xFF047857)],
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.success.withValues(alpha: 0.35),
                    blurRadius: 32,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Transform.scale(
                    scale: _successIconScale.value,
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.2),
                          width: 1,
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          for (int i = 0; i < 3; i++)
                            Opacity(
                              opacity: ((_successBurst.value - i * 0.2)
                                      .clamp(0.0, 1.0) *
                                  (1 - _successBurst.value * 0.8)),
                              child: Transform.scale(
                                scale: 0.5 +
                                    _successBurst.value * (0.5 + i * 0.3),
                                child: Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.4),
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: FadeTransition(
                      opacity: _successTextFade,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Package Delivered',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Delivered today at 5:47 PM',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _SuccessChip(label: 'Rate Delivery'),
                              const SizedBox(width: 8),
                              _SuccessChip(label: 'View Receipt'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────── TIMELINE WIDGET ──────────────────────
class _TimelineWidget extends StatelessWidget {
  final int stageCount;
  final int currentStageIdx;
  final double packagePos;
  final double trailGlow;
  final double speedBlur;
  final List<double> nodeScales;
  final List<double> nodeGlows;
  final List<double> rippleRadii;
  final List<double> rippleOpacities;
  final List<double> lineFills;
  final bool deliveryComplete;
  final double successPulse;
  final double width;

  const _TimelineWidget({
    required this.stageCount,
    required this.currentStageIdx,
    required this.packagePos,
    required this.trailGlow,
    required this.speedBlur,
    required this.nodeScales,
    required this.nodeGlows,
    required this.rippleRadii,
    required this.rippleOpacities,
    required this.lineFills,
    required this.deliveryComplete,
    required this.successPulse,
    required this.width,
  });

  static const double _nodeSize = 22.0;
  static const double _lineLeft = 11.0;
  static const double _rowHeight = 82.0;

  @override
  Widget build(BuildContext context) {
    final stages = TrackingStage.values;
    final totalHeight = stageCount * _rowHeight;

    return SizedBox(
      height: totalHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Background track line
          Positioned(
            left: _lineLeft,
            top: _rowHeight * 0.5,
            bottom: _rowHeight * 0.5,
            child: Container(
              width: 2,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),

          // Liquid fill lines
          for (int i = 0; i < stageCount - 1; i++)
            _buildLiquidLine(i, totalHeight),

          // Ripple effects behind nodes
          for (int i = 0; i < stageCount; i++)
            if (rippleOpacities[i] > 0)
              Positioned(
                left: _lineLeft - rippleRadii[i],
                top: _rowHeight * i + _rowHeight * 0.5 - rippleRadii[i],
                child: Opacity(
                  opacity: rippleOpacities[i],
                  child: Container(
                    width: rippleRadii[i] * 2,
                    height: rippleRadii[i] * 2,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: i == stageCount - 1
                            ? AppColors.success
                            : AppColors.accent,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),

          // Stage rows
          for (int i = 0; i < stageCount; i++)
            Positioned(
              left: 0,
              top: _rowHeight * i.toDouble(),
              right: 0,
              height: _rowHeight,
              child: _buildStageRow(stages[i], i),
            ),

          // Package indicator
          if (currentStageIdx >= 0) _buildPackageIndicator(totalHeight),
        ],
      ),
    );
  }

  Widget _buildLiquidLine(int i, double totalHeight) {
    final topY = _rowHeight * i + _rowHeight * 0.5;
    final lineHeight = _rowHeight.toDouble();
    final fill = lineFills[i];

    return Positioned(
      left: _lineLeft - 1,
      top: topY,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          width: 4,
          height: lineHeight,
          child: CustomPaint(
            painter: _LiquidLinePainter(fill: fill),
          ),
        ),
      ),
    );
  }

  Widget _buildStageRow(TrackingStage stage, int idx) {
    final isActive = idx == currentStageIdx;
    final isCompleted = idx < currentStageIdx;
    final isDelivered = stage == TrackingStage.delivered && deliveryComplete;
    final scale = nodeScales[idx];
    final glow = nodeGlows[idx];

    final Color nodeColor;
    final Color glowColor;
    if (isDelivered) {
      nodeColor = AppColors.success;
      glowColor = AppColors.successGlow;
    } else if (isCompleted || isActive) {
      nodeColor = AppColors.accent;
      glowColor = AppColors.accentGlow;
    } else {
      nodeColor = AppColors.border;
      glowColor = Colors.transparent;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: _nodeSize * 2,
          height: _rowHeight,
          child: Center(
            child: Transform.scale(
              scale: (isActive || isCompleted) ? scale : 1.0,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (isActive || isCompleted)
                    Container(
                      width: _nodeSize + 14,
                      height: _nodeSize + 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: glowColor.withValues(alpha: glow * 0.3),
                      ),
                    ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeOut,
                    width: isActive
                        ? _nodeSize
                        : isCompleted
                            ? _nodeSize - 2
                            : _nodeSize - 6,
                    height: isActive
                        ? _nodeSize
                        : isCompleted
                            ? _nodeSize - 2
                            : _nodeSize - 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          (isCompleted || isActive) ? nodeColor : AppColors.bg,
                      border: Border.all(
                        color: nodeColor,
                        width: isCompleted ? 0 : 2,
                      ),
                      boxShadow: (isActive || isCompleted)
                          ? [
                              BoxShadow(
                                color: glowColor.withValues(alpha: glow * 0.6),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                            ]
                          : null,
                    ),
                    child: (isCompleted || isActive)
                        ? Icon(
                            (isDelivered || isCompleted)
                                ? Icons.check_rounded
                                : _stageIcons[stage],
                            color: Colors.white,
                            size: 11,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 300),
                style: TextStyle(
                  fontSize: isActive ? 15 : 14,
                  fontWeight:
                      isActive ? FontWeight.w700 : FontWeight.w500,
                  color: (isActive || isCompleted)
                      ? AppColors.text
                      : AppColors.subtext,
                  letterSpacing: -0.2,
                ),
                child: Text(_stageLabels[stage]!),
              ),
              const SizedBox(height: 2),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 300),
                style: TextStyle(
                  fontSize: 12,
                  color: isActive
                      ? AppColors.accent
                      : isCompleted
                          ? AppColors.subtext
                          : AppColors.border,
                ),
                child: Text(_stageSubLabels[stage]!),
              ),
            ],
          ),
        ),
        if (isCompleted || isActive)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text(
              _getTime(idx),
              style: TextStyle(
                fontSize: 11,
                color: AppColors.subtext.withValues(alpha: 0.7),
              ),
            ),
          ),
      ],
    );
  }

  String _getTime(int idx) {
    const times = ['10:32 AM', '11:15 AM', '1:48 PM', '4:22 PM', '5:47 PM'];
    return idx < times.length ? times[idx] : '';
  }

  Widget _buildPackageIndicator(double totalHeight) {
    final t = packagePos * (stageCount - 1);
    final topStageY = _rowHeight * 0.5 + t * _rowHeight;

    const xPos = _lineLeft;
    const pkgSize = 36.0;

    return Positioned(
      left: xPos - pkgSize / 2,
      top: topStageY - pkgSize / 2,
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: 0,
          sigmaY: speedBlur * 5.0,
        ),
        child: _PackageIndicatorWidget(
          trailGlow: trailGlow,
          isDelivered: deliveryComplete,
          successPulse: successPulse,
        ),
      ),
    );
  }
}

// ─────────────────────────── PACKAGE INDICATOR ────────────────────
class _PackageIndicatorWidget extends StatelessWidget {
  final double trailGlow;
  final bool isDelivered;
  final double successPulse;

  const _PackageIndicatorWidget({
    required this.trailGlow,
    required this.isDelivered,
    required this.successPulse,
  });

  @override
  Widget build(BuildContext context) {
    const size = 36.0;
    final color = isDelivered ? AppColors.success : AppColors.accent;

    return Transform.scale(
      scale: isDelivered ? successPulse : 1.0,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size + 20,
            height: size + 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  color.withValues(alpha: 0.3 * trailGlow),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Container(
            width: size + 8,
            height: size + 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.15 * trailGlow),
            ),
          ),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDelivered
                    ? [const Color(0xFF10B981), const Color(0xFF059669)]
                    : [const Color(0xFF4F46E5), const Color(0xFF6366F1)],
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.55 * trailGlow),
                  blurRadius: 16,
                  spreadRadius: 2,
                ),
                BoxShadow(
                  color: color.withValues(alpha: 0.2),
                  blurRadius: 32,
                  spreadRadius: 6,
                ),
              ],
            ),
            child: Icon(
              isDelivered ? Icons.check_rounded : Icons.inventory_2_rounded,
              color: Colors.white,
              size: 16,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── LIQUID LINE PAINTER ──────────────────
class _LiquidLinePainter extends CustomPainter {
  final double fill;

  const _LiquidLinePainter({required this.fill});

  @override
  void paint(Canvas canvas, Size size) {
    if (fill <= 0) return;

    final height = size.height * fill;

    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [AppColors.accent, AppColors.secondary],
      ).createShader(Rect.fromLTWH(0, 0, size.width, height))
      ..style = PaintingStyle.fill;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, height),
        const Radius.circular(2),
      ),
      paint,
    );

    if (fill < 1.0 && fill > 0.05) {
      final shimmerPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.65)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      canvas.drawCircle(Offset(size.width / 2, height), 4, shimmerPaint);
    }
  }

  @override
  bool shouldRepaint(_LiquidLinePainter old) => old.fill != fill;
}

// ─────────────────────────── PARTICLE PAINTER ─────────────────────
class _ParticlePainter extends CustomPainter {
  final double t;

  static final _rng = math.Random(42);
  static final List<_Particle> _particles = List.generate(
    28,
    (i) => _Particle(
      x: _rng.nextDouble(),
      y: _rng.nextDouble(),
      size: 1.5 + _rng.nextDouble() * 2.5,
      speed: 0.04 + _rng.nextDouble() * 0.08,
      phase: _rng.nextDouble(),
      opacity: 0.05 + _rng.nextDouble() * 0.12,
    ),
  );

  const _ParticlePainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;

    for (final p in _particles) {
      final y = ((p.y - p.speed * t + p.phase) % 1.0) * size.height;
      final x = p.x * size.width +
          math.sin(t * 2 * math.pi + p.phase * 6) * 15;
      final opacity = p.opacity *
          (0.6 + 0.4 * math.sin(t * 2 * math.pi * 1.3 + p.phase * 4));

      paint.color = AppColors.accent.withValues(alpha: opacity.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(x, y), p.size, paint);
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter old) => old.t != t;
}

class _Particle {
  final double x, y, size, speed, phase, opacity;
  const _Particle({
    required this.x,
    required this.y,
    required this.size,
    required this.speed,
    required this.phase,
    required this.opacity,
  });
}

// ─────────────────────────── AMBIENT BACKGROUND ───────────────────
class _AmbientBackground extends StatelessWidget {
  const _AmbientBackground();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(color: AppColors.bg),
        Positioned(
          top: -80,
          right: -60,
          child: Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AppColors.accent.withValues(alpha: 0.08),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -100,
          left: -80,
          child: Container(
            width: 320,
            height: 320,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AppColors.secondary.withValues(alpha: 0.06),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────── PACKAGE ILLUSTRATION ─────────────────
class _PackageIllustration extends StatelessWidget {
  const _PackageIllustration();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _PackageBoxPainter());
  }
}

class _PackageBoxPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    final bodyPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + 4), width: 36, height: 30),
        const Radius.circular(4),
      ),
      bodyPaint,
    );

    final lidPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy - 10), width: 40, height: 10),
        const Radius.circular(3),
      ),
      lidPaint,
    );

    final ribbonPaint = Paint()
      ..color = const Color(0xFF818CF8).withValues(alpha: 0.7)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(cx, cy - 14), Offset(cx, cy + 19), ribbonPaint);

    final bowPath = Path()
      ..moveTo(cx, cy - 11)
      ..cubicTo(cx - 8, cy - 20, cx - 14, cy - 16, cx - 8, cy - 11)
      ..moveTo(cx, cy - 11)
      ..cubicTo(cx + 8, cy - 20, cx + 14, cy - 16, cx + 8, cy - 11);
    canvas.drawPath(bowPath, ribbonPaint);
  }

  @override
  bool shouldRepaint(_PackageBoxPainter old) => false;
}

// ─────────────────────────── HELPERS ──────────────────────────────
class _CardStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _CardStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.subtext,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _SuccessChip extends StatelessWidget {
  final String label;
  const _SuccessChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.2),
          width: 0.5,
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
