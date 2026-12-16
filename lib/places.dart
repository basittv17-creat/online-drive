import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'gateway.dart';

LatLng coord(List p) => LatLng(p[0].toDouble(), p[1].toDouble());
String label(List? p) =>
    p == null ? '—' : p.map((n) => n.toStringAsFixed(5)).join(', ');

class Places extends StatelessWidget {
  const Places({
    super.key,
    required this.center,
    required this.points,
    this.onPin,
    required this.urdu,
  });
  final List center;
  final List<List?> points;
  final ValueChanged<List>? onPin;
  final bool urdu;
  @override
  Widget build(BuildContext context) {
    final origin = coord(center);
    final pins = <Marker>{
      for (var i = 0; i < points.length; i++)
        if (points[i] != null)
          Marker(
            markerId: MarkerId('$i'),
            position: coord(points[i]!),
            icon: BitmapDescriptor.defaultMarkerWithHue([120.0, 0.0, 220.0][i]),
            infoWindow: InfoWindow(
              title: (urdu
                  ? ['پک اپ', 'منزل', 'ڈرائیور']
                  : ['Pickup', 'Destination', 'Driver'])[i],
            ),
          ),
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 235,
        child: maps
            ? GoogleMap(
                key: ValueKey(label(center)),
                initialCameraPosition: CameraPosition(target: origin, zoom: 12),
                markers: pins,
                mapToolbarEnabled: false,
                myLocationButtonEnabled: false,
                onTap: onPin == null
                    ? null
                    : (p) => onPin!([p.latitude, p.longitude]),
              )
            : LayoutBuilder(
                builder: (context, b) {
                  final w = b.maxWidth, h = b.maxHeight;
                  return GestureDetector(
                    onTapDown: onPin == null
                        ? null
                        : (e) => onPin!([
                            origin.latitude +
                                (.5 - e.localPosition.dy / h) * .08,
                            origin.longitude +
                                (e.localPosition.dx / w - .5) * .1,
                          ]),
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        const Positioned.fill(
                          child: CustomPaint(painter: StreetGrid()),
                        ),
                        for (final pin in pins)
                          Positioned(
                            left:
                                w *
                                    (.5 +
                                        (pin.position.longitude -
                                                origin.longitude) /
                                            .1) -
                                14,
                            top:
                                h *
                                    (.5 -
                                        (pin.position.latitude -
                                                origin.latitude) /
                                            .08) -
                                28,
                            child: Icon(
                              Icons.location_pin,
                              size: 28,
                              color: [
                                Colors.green,
                                Colors.red,
                                Colors.blue,
                              ][int.parse(pin.markerId.value)],
                            ),
                          ),
                        Positioned(
                          bottom: 4,
                          left: 6,
                          child: ColoredBox(
                            color: Colors.white,
                            child: Text(
                              urdu ? '  فرضی نقشہ  ' : '  Mock map  ',
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class StreetGrid extends CustomPainter {
  const StreetGrid();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xffe8efe9), BlendMode.src);
    canvas.drawRRect(
      RRect.fromLTRBR(18, 30, 130, 100, const Radius.circular(14)),
      Paint()..color = const Color(0xffc1e3cc),
    );
    canvas.rotate(-math.pi / 14);
    final p = Paint()
      ..color = Colors.white
      ..strokeWidth = 8;
    for (double x = -100; x < size.width + 100; x += 65) {
      canvas.drawLine(Offset(x, -100), Offset(x, 500), p);
    }
    for (double y = 0; y < 500; y += 49) {
      canvas.drawLine(Offset(-100, y), Offset(size.width + 100, y), p);
    }
    canvas.drawLine(
      const Offset(-50, 40),
      Offset(size.width, 260),
      p
        ..color = const Color(0xffaddbec)
        ..strokeWidth = 16,
    );
  }

  @override
  bool shouldRepaint(StreetGrid oldDelegate) => false;
}

class DriveLogo extends CustomPainter {
  const DriveLogo();
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 100);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 8
      ..color = const Color(0xff80edb5);
    c.drawPath(
      Path()
        ..moveTo(28, 60)
        ..cubicTo(8, 37, 34, 17, 49, 39)
        ..lineTo(62, 59)
        ..cubicTo(80, 80, 96, 50, 73, 32),
      p,
    );
    c.drawCircle(const Offset(28, 60), 7, Paint()..color = Colors.white);
    c.drawPath(
      Path()
        ..moveTo(67, 26)
        ..lineTo(80, 29)
        ..lineTo(77, 43),
      p
        ..color = Colors.white
        ..strokeWidth = 5,
    );
  }

  @override
  bool shouldRepaint(DriveLogo oldDelegate) => false;
}
