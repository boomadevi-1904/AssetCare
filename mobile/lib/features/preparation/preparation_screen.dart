import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/native/native_services.dart';
import 'preparation_provider.dart';
import '../inspections/inspection_form_screen.dart';

class PreparationScreen extends StatelessWidget {
  const PreparationScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final draft = context.watch<PreparationProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Inspection preparation')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Capture private evidence, then complete the inspection form to save a persistent draft or submit it.',
          ),
          if (draft.asset != null)
            FilledButton(
              onPressed: draft.busy
                  ? null
                  : () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const InspectionFormScreen(),
                      ),
                    ),
              child: const Text('Complete inspection form'),
            ),
          if (draft.asset case final asset?)
            Card(
              child: ListTile(
                title: Text(asset.name),
                subtitle: Text(
                  '${asset.assetCode}\n${asset.category}\n${asset.location}',
                ),
              ),
            ),
          Text('Asset selected: ${draft.asset != null ? 'Yes' : 'No'}'),
          Text('Photo captured: ${draft.photoPath != null ? 'Yes' : 'No'}'),
          Text('Location captured: ${draft.position != null ? 'Yes' : 'No'}'),
          if (draft.photoPath != null) ...[
            FutureBuilder(
              future: draft.readPhoto(),
              builder: (context, snapshot) => snapshot.hasData
                  ? Image.memory(
                      snapshot.data!,
                      height: 240,
                      fit: BoxFit.contain,
                    )
                  : const SizedBox(height: 100),
            ),
            Text(
              'Photo: ${draft.mimeType} · ${draft.photoSize} bytes · ${draft.capturedAt}',
            ),
            TextButton(
              onPressed: draft.busy ? null : draft.removePhoto,
              child: const Text('Remove photo'),
            ),
          ],
          FilledButton(
            onPressed: draft.busy ? null : draft.capturePhoto,
            child: Text(
              draft.photoPath == null ? 'Capture Photo' : 'Retake Photo',
            ),
          ),
          FilledButton(
            onPressed: draft.busy ? null : draft.captureLocation,
            child: const Text('Capture Location'),
          ),
          if (draft.position case final p?)
            Text(
              'Latitude: ${p.latitude}\nLongitude: ${p.longitude}\nAccuracy: ${p.accuracy} m\nCaptured: ${p.timestamp}\nApproximate location may have lower accuracy.',
            ),
          if (draft.busy) const Center(child: CircularProgressIndicator()),
          if (draft.error != null) ...[
            Text(draft.error!),
            TextButton(
              onPressed: () => PermissionService().settings(),
              child: const Text('Open Settings'),
            ),
          ],
          OutlinedButton(
            onPressed: draft.busy
                ? null
                : () async {
                    final discard = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Discard preparation?'),
                        content: const Text(
                          'This removes your private draft photo and captured location.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Discard'),
                          ),
                        ],
                      ),
                    );
                    if (discard == true) await draft.discard();
                  },
            child: const Text('Discard preparation'),
          ),
        ],
      ),
    );
  }
}
