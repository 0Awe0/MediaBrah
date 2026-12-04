import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';

/// A single slider row for one EQ band.
class EqBandSlider extends StatefulWidget {
  const EqBandSlider({
    super.key,
    required this.band,
    required this.min,
    required this.max,
    required this.onApplied,
  });

  final AndroidEqualizerBand band;
  final VoidCallback onApplied;
  final double min;
  final double max;

  @override
  State<EqBandSlider> createState() => _EqBandSliderState();
}

class _EqBandSliderState extends State<EqBandSlider> {
  late double _gain;
  bool _busy = false;
  String? _error;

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
          '${widget.band.centerFrequency.toStringAsFixed(0)} Hz · ${_gain.toStringAsFixed(1)} dB',
          style: const TextStyle(fontSize: 12),
        ),
        Slider(
          value: _gain.clamp(widget.min, widget.max),
          min: widget.min,
          max: widget.max,
          semanticFormatterCallback: (value) =>
              '${value.toStringAsFixed(1)} decibels',
          onChanged: _busy
              ? null
              : (v) {
                  setState(() => _gain = v);
                },
          onChangeEnd: (value) async {
            setState(() {
              _busy = true;
              _error = null;
            });
            try {
              await widget.band.setGain(value);
              widget.onApplied();
            } catch (_) {
              if (mounted) {
                setState(() {
                  _gain = widget.band.gain;
                  _error = 'Could not apply this band. Try again.';
                });
              }
            } finally {
              if (mounted) setState(() => _busy = false);
            }
          },
        ),
        if (_error != null) Text(_error!),
      ],
    );
  }
}
