// Step data for the body avatar: Major Region -> Side -> Sub-region -> Fine location.

enum AvatarGender { male, female }

class BodySubRegion {
  final String label;
  final List<String> fine;
  final bool front; // shown when the front of the avatar is displayed
  final bool back; // shown when the back of the avatar is displayed
  const BodySubRegion(this.label, this.fine, {this.front = true, this.back = true});
}

class BodyRegion {
  final String id;
  final String label;
  final List<BodySubRegion> subs;
  const BodyRegion(this.id, this.label, this.subs);

  List<BodySubRegion> subsFor(bool front) =>
      subs.where((s) => front ? s.front : s.back).toList();
}

/// Ids match the region ids used in avatar_shapes.dart.
const Map<String, BodyRegion> kBodyRegions = {
  'head': BodyRegion('head', 'Head', [
    BodySubRegion('Scalp', ['Top of Head', 'Side of Head', 'Back of Head', 'Hairline']),
    BodySubRegion('Forehead', ['Upper Forehead', 'Lower Forehead', 'Temple'], back: false),
    BodySubRegion('Eye', ['Eyelid', 'Inside the Eye', 'Around the Eye', 'Behind the Eye'], back: false),
    BodySubRegion('Ear', ['Outer Ear', 'Inside the Ear', 'Behind the Ear']),
    BodySubRegion('Nose', ['Bridge', 'Tip', 'Inside the Nose', 'Side of Nose'], back: false),
    BodySubRegion('Cheek', ['Upper Cheek', 'Lower Cheek', 'Cheekbone'], back: false),
    BodySubRegion('Mouth and Jaw', ['Lips', 'Teeth and Gums', 'Tongue', 'Jaw Joint', 'Jawline'], back: false),
    BodySubRegion('Neck', ['Front of Neck', 'Side of Neck', 'Back of Neck', 'Base of Neck']),
  ]),
  'chest': BodyRegion('chest', 'Chest', [
    BodySubRegion('Collarbone', ['Near Neck', 'Middle', 'Near Shoulder']),
    BodySubRegion('Upper Chest', ['Upper Part', 'Lower Part', 'Deep Inside']),
    BodySubRegion('Mid Chest', ['Inner Side', 'Outer Side', 'Lower Part', 'Deep Inside']),
    BodySubRegion('Lower Chest (Ribs)', ['Upper Ribs', 'Middle Ribs', 'Lower Ribs']),
    BodySubRegion('Armpit', ['Front Fold', 'Centre', 'Lower Side']),
  ]),
  'abdomen': BodyRegion('abdomen', 'Abdomen', [
    BodySubRegion('Upper Abdomen', ['Under the Ribs', 'Centre (Stomach Area)', 'Near Navel']),
    BodySubRegion('Around Navel', ['Above Navel', 'Beside Navel', 'Below Navel']),
    BodySubRegion('Lower Abdomen', ['Just Below Navel', 'Middle', 'Above Hip Bone']),
    BodySubRegion('Side of Abdomen', ['Upper Side', 'Middle Side', 'Lower Side']),
  ]),
  'back': BodyRegion('back', 'Back', [
    BodySubRegion('Neck and Shoulder Line', ['Near Neck', 'Middle', 'Near Shoulder Tip']),
    BodySubRegion('Shoulder Blade', ['Upper', 'Middle', 'Lower', 'Inner Edge']),
    BodySubRegion('Upper Back', ['Between Shoulder Blades', 'Near Spine', 'Near Side', 'Deep Inside']),
    BodySubRegion('Mid Back', ['Near Spine', 'Side', 'Deep Inside']),
    BodySubRegion('Lower Back', ['Near Spine', 'Side', 'Near Hip', 'Above Tailbone', 'Deep Inside']),
  ]),
  'arm': BodyRegion('arm', 'Arm', [
    BodySubRegion('Shoulder', ['Front', 'Top', 'Back', 'Deep Inside the Joint']),
    BodySubRegion('Upper Arm', ['Upper Part', 'Middle', 'Lower Part', 'Inner Side', 'Outer Side']),
    BodySubRegion('Elbow', ['Above Elbow', 'Joint / Mid-Elbow', 'Below Elbow', 'Inside Elbow Crease', 'Behind Elbow']),
    BodySubRegion('Forearm', ['Upper Part', 'Middle', 'Lower Part', 'Inner Side', 'Outer Side']),
    BodySubRegion('Wrist', ['Palm Side', 'Back Side', 'Thumb Side', 'Little Finger Side']),
    BodySubRegion('Hand', ['Palm', 'Back of Hand', 'Base of Fingers']),
    BodySubRegion('Fingers', ['Thumb', 'Index Finger', 'Middle Finger', 'Ring Finger', 'Little Finger']),
  ]),
  'hip': BodyRegion('hip', 'Hip', [
    BodySubRegion('Hip Joint', ['Front', 'Side', 'Deep Inside']),
    BodySubRegion('Outer Hip', ['Upper Part', 'Bony Point', 'Lower Part']),
    BodySubRegion('Groin Crease', ['Upper Part', 'Lower Part'], back: false),
    BodySubRegion('Buttock', ['Upper Part', 'Middle', 'Lower Part', 'Deep Inside'], front: false),
    BodySubRegion('Tailbone', ['Top', 'Tip'], front: false),
  ]),
  'leg': BodyRegion('leg', 'Leg', [
    BodySubRegion('Thigh', ['Upper Thigh', 'Mid Thigh', 'Lower Thigh', 'Inner Thigh', 'Outer Thigh']),
    BodySubRegion('Knee', ['Above Knee', 'Joint / Mid-Knee', 'Below Knee', 'Behind Knee']),
    BodySubRegion('Shin', ['Upper Part', 'Middle', 'Lower Part', 'Inner Side', 'Outer Side'], back: false),
    BodySubRegion('Calf', ['Upper Part', 'Middle', 'Lower Part', 'Inner Side', 'Outer Side'], front: false),
    BodySubRegion('Ankle', ['Inner Ankle', 'Outer Ankle', 'Front of Ankle', 'Back (Achilles)']),
    BodySubRegion('Foot', ['Top of Foot', 'Sole', 'Heel', 'Arch', 'Ball of Foot', 'Toes']),
  ]),
};

/// False for regions that do not exist on the visible side (chest and abdomen are
/// front only, back is back only).
bool regionInView(String id, bool front) {
  if (id == 'back') return !front;
  if (id == 'chest' || id == 'abdomen') return front;
  return true;
}

/// Example: I am experiencing pain in my Right Leg -> Knee -> Below Knee
String buildBodyPrompt({
  required String side,
  required BodyRegion region,
  required String sub,
  required String fine,
}) {
  return 'I am experiencing pain in my $side ${region.label} -> $sub -> $fine';
}
