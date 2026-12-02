import 'package:material_ui/material_ui.dart';

/// A single slider row for one EQ band.
class EqBandSlider extends StatefulWidget {
  const EqBandSlider({
    super.key,
    required this.band,
    required this.min,
    required this.max,
  });

  final dynamic band;
  final double min;
  final double max;

  @override
  State<EqBandSlider> createState() => _EqBandSliderState();
}

class _EqBandSliderState extends State<EqBandSlider> {
  late double _gain;

  @override
  void initState() {
    super.initState();
    _gain = (widget.band.gain as num).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${(widget.band.centerFrequency as num).toStringAsFixed(0)} Hz',
          style: const TextStyle(fontSize: 12),
        ),
        Slider(
          value: _gain.clamp(widget.min, widget.max),
          min: widget.min,
          max: widget.max,
          onChanged: (v) {
            setState(() => _gain = v);
            (widget.band as dynamic).setGain(v);
          },
        ),
      ],
    );
  }
}
