import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/app_version.dart';
import '../theme/app_theme.dart';

/// Joraa-style animated Emerald Splash Screen for Daleel Al-Dawa
class SplashScreen extends StatefulWidget {
  final VoidCallback onFinished;

  const SplashScreen({super.key, required this.onFinished});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _rippleCtrl;
  late final AnimationController _floatCtrl;

  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoTilt;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _titleFade;
  late final Animation<double> _subtitleFade;
  late final Animation<Offset> _subtitleSlide;

  Timer? _navTimer;

  @override
  void initState() {
    super.initState();

    _introCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );

    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();

    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )..repeat(reverse: true);

    _logoScale = Tween<double>(begin: 0.45, end: 1.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.0, 0.62, curve: Curves.easeOutBack),
      ),
    );
    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
      ),
    );
    _logoTilt = Tween<double>(begin: -0.18, end: 0.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.0, 0.68, curve: Curves.easeOutCubic),
      ),
    );

    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.42),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.32, 0.78, curve: Curves.easeOutCubic),
      ),
    );
    _titleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.32, 0.68, curve: Curves.easeOut),
      ),
    );

    _subtitleSlide = Tween<Offset>(
      begin: const Offset(0, 0.55),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.50, 0.96, curve: Curves.easeOutCubic),
      ),
    );
    _subtitleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.50, 0.90, curve: Curves.easeOut),
      ),
    );

    _introCtrl.forward();
    _navTimer = Timer(const Duration(milliseconds: 2150), () {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage('assets/images/app_logo_circle.png'), context);
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _introCtrl.dispose();
    _rippleCtrl.dispose();
    _floatCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: AppPalette.heroGradient,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Soft floating translucent background orbs (Joraa signature!)
            AnimatedBuilder(
              animation: _floatCtrl,
              builder: (context, _) {
                final t = _floatCtrl.value;
                return Stack(
                  children: [
                    Positioned(
                      top: 75 + (t * 22),
                      left: -40 + (t * 14),
                      child: const _FloatingOrb(size: 170, alpha: 0.08),
                    ),
                    Positioned(
                      top: 190 - (t * 18),
                      right: -35 + (t * 10),
                      child: const _FloatingOrb(size: 130, alpha: 0.07),
                    ),
                    Positioned(
                      bottom: 110 + (t * 20),
                      right: 30 - (t * 12),
                      child: const _FloatingOrb(size: 95, alpha: 0.09),
                    ),
                    Positioned(
                      bottom: -45 - (t * 14),
                      left: -25 + (t * 18),
                      child: const _FloatingOrb(size: 210, alpha: 0.06),
                    ),
                  ],
                );
              },
            ),

            // Center emblem + expanding sonar ripples + Tajawal Arabic title
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 214,
                  height: 214,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _rippleCtrl,
                        builder: (context, _) {
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              _RippleCircle(progress: _rippleCtrl.value),
                              _RippleCircle(
                                progress: (_rippleCtrl.value + 0.5) % 1.0,
                              ),
                            ],
                          );
                        },
                      ),
                      AnimatedBuilder(
                        animation: Listenable.merge([_introCtrl, _floatCtrl]),
                        builder: (context, child) {
                          final gentleBob =
                              math.sin(_floatCtrl.value * math.pi) * 5.0;
                          return Transform.translate(
                            offset: Offset(0, gentleBob),
                            child: FadeTransition(
                              opacity: _logoFade,
                              child: Transform.rotate(
                                angle: _logoTilt.value,
                                child: Transform.scale(
                                  scale: _logoScale.value,
                                  child: child,
                                ),
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: 126,
                          height: 126,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF38BDF8)
                                    .withValues(alpha: 0.42),
                                blurRadius: 36,
                                spreadRadius: 4,
                              ),
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.22),
                                blurRadius: 22,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipOval(
                                child: Image.asset(
                                  'assets/images/app_logo_circle.png',
                                  fit: BoxFit.cover,
                                ),
                              ),
                              IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.42),
                                      width: 2.2,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FadeTransition(
                  opacity: _titleFade,
                  child: SlideTransition(
                    position: _titleSlide,
                    child: const Text(
                      'دليل الدواء',
                      style: TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.4,
                        height: 1.15,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FadeTransition(
                  opacity: _subtitleFade,
                  child: SlideTransition(
                    position: _subtitleSlide,
                    child: Text(
                      'رفيقك للأدوية المصرية ومواعيد علاجك',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.90),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // Bottom translucent badge (Joraa signature!)
            Positioned(
              bottom: 42,
              child: FadeTransition(
                opacity: _subtitleFade,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_user_rounded,
                        size: 16,
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'الأدوية المصرية • منبّه الجرعات • ${AppVersion.displayLabel}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: 0.92),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatingOrb extends StatelessWidget {
  const _FloatingOrb({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: alpha),
      ),
    );
  }
}

class _RippleCircle extends StatelessWidget {
  const _RippleCircle({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final size = 118 + (progress * 96);
    final opacity = (1.0 - progress).clamp(0.0, 1.0) * 0.36;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: opacity),
          width: 2.2,
        ),
      ),
    );
  }
}
