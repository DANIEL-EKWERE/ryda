import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../config/theme.dart';
import '../models/onboarding.dart';
import '../services/api_service.dart';
import '../widgets/notify.dart';
import '../widgets/ui.dart';
import 'home_screen.dart';

/// Everything a rider must give us before they can carry an order.
///
/// Reachable while the application is pending on purpose. A rejected
/// document is something the rider can replace in thirty seconds; making
/// them call the office to find out which one was wrong turns that into a
/// day. The reviewer's reason is shown verbatim against the document it
/// belongs to.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with WidgetsBindingObserver {
  final _form = GlobalKey<FormState>();
  final _plate = TextEditingController();
  final _model = TextEditingController();
  final _licence = TextEditingController();
  final _expiry = TextEditingController();
  final _address = TextEditingController();
  final _kinName = TextEditingController();
  final _kinPhone = TextEditingController();

  String _vehicle = 'motorcycle';
  OnboardingStatus? _status;
  bool _loading = true;
  bool _saving = false;
  String? _uploading;

  // Where the rider works. Required by the application, and by the review
  // desk: applications are filtered by state, so one with no state set is
  // invisible to the state rep who would otherwise approve it.
  List<GeoOption> _states = const [];
  List<GeoOption> _lgas = const [];
  GeoOption? _state;
  GeoOption? _lga;
  bool _loadingLgas = false;

  /// Re-checks the application while it is with the reviewer.
  ///
  /// The screen used to load its status once and never again, so a rider
  /// approved while looking at it stayed on "Under review" until they
  /// killed the app or signed in again. Approval is someone else's action
  /// on another machine; the app has to go and look.
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // Also re-checks when the app comes back to the foreground -- a rider
    // waiting on a decision will put the phone down, and that is the moment
    // the answer is most likely to have arrived.
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    for (final c in [_plate, _model, _licence, _expiry, _address, _kinName,
                     _kinPhone]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Poll only while there is a decision to wait for.
  void _syncPolling(OnboardingStatus status) {
    if (status.isUnderReview) {
      _poll ??= Timer.periodic(
          const Duration(seconds: 20), (_) => _refreshStatus());
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  /// Fetch the status again and act on it, quietly.
  ///
  /// Failures are swallowed: this runs on a timer, and a rider with a poor
  /// connection should not collect an error message every twenty seconds
  /// for something they did not ask for.
  Future<void> _refreshStatus() async {
    try {
      final status = await ApiService.instance.onboardingStatus();
      if (!mounted) return;
      setState(() => _status = status);
      _syncPolling(status);
      _goToDashboardIfApproved(status);
    } catch (_) {
      // Keep the screen as it is and try again on the next tick.
    }
  }

  /// Straight to the dashboard the moment the application passes.
  void _goToDashboardIfApproved(OnboardingStatus status) {
    if (!status.isApproved || !status.isVerified) return;
    _poll?.cancel();
    _poll = null;
    Notify.success(context, 'You are approved. Welcome aboard.');
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  Future<void> _load() async {
    try {
      final status = await ApiService.instance.onboardingStatus();
      final states = await ApiService.instance.states();
      if (!mounted) return;
      setState(() {
        _status = status;
        _states = states;
        _loading = false;
      });
      _fill(status, states);
      _syncPolling(status);
      // Covers the rider who was approved while the app was closed: they
      // land here from the gate and should not see this screen at all.
      _goToDashboardIfApproved(status);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      Notify.error(context, e);
    }
  }

  Future<void> _saveDetails() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final status = await ApiService.instance.saveOnboardingDetails({
        'vehicle_type': _vehicle,
        'plate_number': _plate.text.trim(),
        'vehicle_model': _model.text.trim(),
        'licence_number': _licence.text.trim(),
        'licence_expiry': _expiry.text.trim(),
        'address': _address.text.trim(),
        'next_of_kin_name': _kinName.text.trim(),
        'next_of_kin_phone': _kinPhone.text.trim(),
        'state_id': _state?.id,
        'lga_id': _lga?.id,
      });
      if (!mounted) return;
      setState(() => _status = status);
      Notify.success(context, 'Details saved');
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Put saved answers back into the form.
  ///
  /// A rider who has been rejected is being asked to correct something
  /// they wrote; they cannot do that against an empty form.
  void _fill(OnboardingStatus status, List<GeoOption> states) {
    final d = status.details;
    if (d.isEmpty) return;
    String text(String key) => d[key]?.toString() ?? '';
    _plate.text = text('plate_number');
    _model.text = text('vehicle_model');
    _licence.text = text('licence_number');
    // Sent as a full date; the field takes YYYY-MM-DD.
    final expiry = text('licence_expiry');
    _expiry.text = expiry.length >= 10 ? expiry.substring(0, 10) : expiry;
    _address.text = text('address');
    _kinName.text = text('next_of_kin_name');
    _kinPhone.text = text('next_of_kin_phone');
    final vehicle = text('vehicle_type');
    if (vehicle.isNotEmpty) _vehicle = vehicle;

    final stateId = d['state_id'];
    if (stateId is! int) return;
    GeoOption? saved;
    for (final option in states) {
      if (option.id == stateId) saved = option;
    }
    if (saved == null) return;
    // Loads the LGA list for that state, then restores the saved choice.
    final lgaId = d['lga_id'];
    _onStateChanged(saved).then((_) {
      if (!mounted || lgaId is! int) return;
      for (final option in _lgas) {
        if (option.id == lgaId) setState(() => _lga = option);
      }
    });
  }

  Future<void> _onStateChanged(GeoOption? state) async {
    setState(() {
      _state = state;
      _lga = null;
      _lgas = const [];
      _loadingLgas = state != null;
    });
    if (state == null) return;
    try {
      final lgas = await ApiService.instance.lgas(state.id);
      if (!mounted) return;
      setState(() {
        _lgas = lgas;
        _loadingLgas = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingLgas = false);
      Notify.error(context, e);
    }
  }

  Future<void> _pick(OnboardingDocument doc) async {
    // Belt and braces: the button is hidden while an application is under
    // review, but a rule worth having is not one that depends on a widget
    // being in the right state.
    final status = _status;
    if (status != null && !status.needsWork) {
      Notify.error(
          context,
          const ApiException('Your application is being reviewed, so it '
              'cannot be changed right now.'));
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Take a photo'),
              onTap: () => Navigator.of(sheet).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.of(sheet).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    // Capped rather than sent at full resolution: a modern phone camera
    // produces several megabytes per shot, which on a mobile connection
    // is the difference between an upload that finishes and one that
    // times out. 1600px is still comfortably readable for a licence.
    final picked = await ImagePicker().pickImage(
        source: source, maxWidth: 1600, imageQuality: 80);
    if (picked == null || !mounted) return;

    setState(() => _uploading = doc.kind);
    try {
      final status = await ApiService.instance
          .uploadDocument(doc.kind, File(picked.path));
      if (!mounted) return;
      setState(() => _status = status);
      Notify.success(context, '${doc.label} uploaded');
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      final status = await ApiService.instance.submitApplication();
      if (!mounted) return;
      setState(() => _status = status);
      Notify.success(context, 'Application sent for review');
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return Scaffold(
      appBar: AppBar(title: const Text('Your application')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : status == null
              ? Center(
                  child: TextButton(
                      onPressed: _load, child: const Text('Retry')))
              : RefreshIndicator(
                  color: RydaTheme.brand,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 36),
                    children: [
                      _banner(status),
                      const SizedBox(height: 16),
                      if (status.needsWork) ...[
                        _detailsCard(),
                        const SizedBox(height: 16),
                      ],
                      _documentsCard(status),
                      if (status.needsWork) ...[
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: (status.canSubmit && !_saving)
                              ? _submit
                              : null,
                          child: Text(_saving
                              ? 'Please wait...'
                              : 'Submit for review'),
                        ),
                        if (!status.canSubmit)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'Complete every field and upload all four '
                              'documents to submit.',
                              textAlign: TextAlign.center,
                              style: RydaTheme.caption
                                  .copyWith(color: context.subtle),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _banner(OnboardingStatus status) {
    late final String title;
    late final String body;
    late final Color colour;

    if (status.isApproved) {
      title = 'Approved';
      body = 'You can go online and start taking deliveries.';
      colour = RydaTheme.success;
    } else if (status.isUnderReview) {
      title = 'Under review';
      body = 'We are checking your documents. You will be told as soon as '
          'this is decided.';
      colour = RydaTheme.info;
    } else if (status.isRejected) {
      title = 'Not approved yet';
      body = status.rejectionReason?.isNotEmpty == true
          ? status.rejectionReason!
          : 'Please check the documents below and send it again.';
      colour = RydaTheme.danger;
    } else if (status.isSuspended) {
      title = 'Account suspended';
      body = 'Please contact support.';
      colour = RydaTheme.danger;
    } else {
      title = 'Finish your application';
      body = 'Fill in your details and upload four documents. A manager '
          'reviews them before you can take deliveries.';
      colour = RydaTheme.brand;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colour.withValues(alpha: .30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: RydaTheme.heading
                  .copyWith(fontSize: 15, color: colour)),
          const SizedBox(height: 4),
          Text(body,
              style: RydaTheme.body
                  .copyWith(fontSize: 12.5, color: context.subtle)),
          if (status.submittedAt != null) ...[
            const SizedBox(height: 6),
            Text('Submitted ${status.submittedAt}',
                style: RydaTheme.caption.copyWith(color: context.subtle)),
          ],
        ],
      ),
    );
  }

  Widget _detailsCard() => RCard(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your details',
                  style: RydaTheme.heading
                      .copyWith(fontSize: 15, color: context.foreground)),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _vehicle,
                decoration: const InputDecoration(labelText: 'Vehicle'),
                items: const [
                  DropdownMenuItem(
                      value: 'motorcycle', child: Text('Motorcycle')),
                  DropdownMenuItem(value: 'bicycle', child: Text('Bicycle')),
                  DropdownMenuItem(value: 'car', child: Text('Car')),
                  DropdownMenuItem(value: 'van', child: Text('Van')),
                ],
                onChanged: (v) => setState(() => _vehicle = v ?? 'motorcycle'),
              ),
              const SizedBox(height: 12),
              _field(_plate, 'Plate number', required: true),
              _field(_model, 'Make and model (optional)'),
              _field(_licence, "Driver's licence number", required: true),
              _field(_expiry, 'Licence expiry (YYYY-MM-DD)', required: true),
              _field(_address, 'Home address', required: true),
              DropdownButtonFormField<GeoOption>(
                initialValue: _state,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'State'),
                items: [
                  for (final option in _states)
                    DropdownMenuItem(
                        value: option,
                        child: Text(option.name,
                            overflow: TextOverflow.ellipsis)),
                ],
                validator: (v) => v == null ? 'Choose your state' : null,
                onChanged: _saving ? null : _onStateChanged,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<GeoOption>(
                initialValue: _lga,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Local government area',
                  helperText: _state == null
                      ? 'Choose a state first'
                      : (_loadingLgas ? 'Loading...' : null),
                ),
                items: [
                  for (final option in _lgas)
                    DropdownMenuItem(
                        value: option,
                        child: Text(option.name,
                            overflow: TextOverflow.ellipsis)),
                ],
                validator: (v) => v == null ? 'Choose your LGA' : null,
                onChanged: (_saving || _loadingLgas || _lgas.isEmpty)
                    ? null
                    : (v) => setState(() => _lga = v),
              ),
              const SizedBox(height: 12),
              _field(_kinName, 'Next of kin name', required: true),
              _field(_kinPhone, 'Next of kin phone',
                  required: true, keyboard: TextInputType.phone),
              const SizedBox(height: 6),
              OutlinedButton(
                onPressed: _saving ? null : _saveDetails,
                child: Text(_saving ? 'Saving...' : 'Save details'),
              ),
            ],
          ),
        ),
      );

  Widget _field(TextEditingController controller, String label,
          {bool required = false, TextInputType? keyboard}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          keyboardType: keyboard,
          decoration: InputDecoration(labelText: label),
          validator: required
              ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
              : null,
        ),
      );

  Widget _documentsCard(OnboardingStatus status) => RCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Documents',
                style: RydaTheme.heading
                    .copyWith(fontSize: 15, color: context.foreground)),
            const SizedBox(height: 4),
            Text('Clear photos, all four corners visible. Tap one to view it.',
                style: RydaTheme.caption.copyWith(color: context.subtle)),
            const SizedBox(height: 12),
            for (final doc in status.documents) _documentRow(status, doc),
          ],
        ),
      );

  Widget _documentRow(OnboardingStatus status, OnboardingDocument doc) {
    final busy = _uploading == doc.kind;
    // Locked unless the application is actually the rider's to change.
    //
    // needsWork is draft-or-rejected, which is exactly the window the
    // server allows edits in. This used to check only isApproved and
    // isSuspended, so while an application was under review the Upload
    // button stayed live -- it reached the server and came back 422, so
    // the rider was offered an action that could not work.
    //
    // Approved documents stay locked within a rejected application too:
    // re-uploading one that already passed sends it back for review.
    final canChange = status.needsWork && !doc.isApproved;

    IconData icon;
    Color colour;
    String caption;
    if (doc.isApproved) {
      icon = Icons.check_circle_rounded;
      colour = RydaTheme.success;
      caption = 'Approved';
    } else if (doc.isRejected) {
      icon = Icons.error_rounded;
      colour = RydaTheme.danger;
      caption = doc.rejectionReason ?? 'Rejected — please replace it';
    } else if (doc.uploaded) {
      icon = Icons.schedule_rounded;
      colour = RydaTheme.info;
      caption = 'Waiting for review';
    } else {
      icon = Icons.upload_file_rounded;
      colour = context.subtle;
      caption = 'Not uploaded';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 19, color: colour),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc.label,
                        style: RydaTheme.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: context.foreground)),
                    Text(caption,
                        style: RydaTheme.caption.copyWith(color: colour)),
                  ],
                ),
              ),
              if (canChange)
                busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : TextButton(
                        onPressed: (doc.multiple && !doc.canAddMore)
                            ? null
                            : () => _pick(doc),
                        child: Text(doc.multiple
                            ? (doc.uploaded ? 'Add' : 'Upload')
                            : (doc.uploaded ? 'Replace' : 'Upload')),
                      )
              else if (doc.files.isNotEmpty)
                TextButton(
                  onPressed: () => _preview(doc, doc.files.first),
                  child: const Text('View'),
                ),
            ],
          ),
          if (doc.files.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 29, top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final file in doc.files)
                    _thumbnail(doc, file,
                        canRemove: canChange &&
                            doc.multiple &&
                            doc.files.length > 1),
                ],
              ),
            ),
          if (doc.multiple && doc.uploaded && !doc.canAddMore)
            Padding(
              padding: const EdgeInsets.only(left: 29, top: 6),
              child: Text('Maximum of ${doc.maxFiles} reached.',
                  style: RydaTheme.caption.copyWith(color: context.subtle)),
            ),
        ],
      ),
    );
  }

  /// A tappable preview. Riders photograph these on the street and have no
  /// other way to tell a usable shot from a blurred one before a reviewer
  /// rejects it days later.
  Widget _thumbnail(OnboardingDocument doc, OnboardingFile file,
      {required bool canRemove}) {
    final url = file.url;
    Color border = context.hairline;
    if (file.isRejected) border = RydaTheme.danger;
    if (file.isApproved) border = RydaTheme.success;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: url == null ? null : () => _preview(doc, file),
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border, width: 1.5),
              color: context.surface,
            ),
            clipBehavior: Clip.antiAlias,
            child: url == null
                ? Icon(Icons.description_rounded,
                    size: 22, color: context.subtle)
                : Image.network(
                    url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, error, stack) => Icon(
                        Icons.broken_image_rounded,
                        size: 22,
                        color: context.subtle),
                    loadingBuilder: (_, child, progress) => progress == null
                        ? child
                        : const Center(
                            child: SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))),
                  ),
          ),
        ),
        if (canRemove)
          Positioned(
            top: -6,
            right: -6,
            child: GestureDetector(
              onTap: () => _remove(file),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: RydaTheme.danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.surface, width: 1.5),
                ),
                child: const Icon(Icons.close_rounded,
                    size: 13, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }

  void _preview(OnboardingDocument doc, OnboardingFile file) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialog) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        backgroundColor: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: InteractiveViewer(
                maxScale: 5,
                child: Image.network(
                  file.url!,
                  fit: BoxFit.contain,
                  errorBuilder: (_, error, stack) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('That image could not be loaded.',
                        style: TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(doc.label,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w600)),
            if (file.rejectionReason != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(file.rejectionReason!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFFCA5A5))),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: const Text('Close',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _remove(OnboardingFile file) async {
    setState(() => _saving = true);
    try {
      final status = await ApiService.instance.removeDocument(file.id);
      if (!mounted) return;
      setState(() => _status = status);
    } catch (e) {
      if (mounted) Notify.error(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
