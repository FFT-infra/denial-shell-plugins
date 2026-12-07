/// Pure-Dart Bar capsule grouping & ungroup helpers shared by Bar UI,
/// Live Edit Mode, and unit tests.
library;

import 'shell_surface_instance_types.dart';

/// Layout-only or singleton structural part IDs that cannot be merged inside
/// a [BarCapsuleGroupSpec].
const Set<String> barNonGroupablePartIds = <String>{
  'spacer',
  'spacer.fixed',
  'separator',
  'gap',
  'island',
};

/// Returns whether [partId] may belong to a [BarCapsuleGroupSpec].
bool isBarPartGroupable(String partId) {
  final clean = partId.trim();
  return clean.isNotEmpty && !barNonGroupablePartIds.contains(clean);
}

/// Contiguous run inside one bar zone: either a standalone part or a multi-part
/// [BarCapsuleGroupSpec] capsule run.
class BarZoneRun {
  const BarZoneRun.single(String id)
    : partId = id,
      group = null,
      members = const <String>[];

  const BarZoneRun.group({
    required BarCapsuleGroupSpec this.group,
    required this.members,
  }) : partId = null;

  final String? partId;
  final BarCapsuleGroupSpec? group;
  final List<String> members;

  bool get isGroup => group != null && members.length >= 2;
}

/// Groups contiguous members of enabled [BarCapsuleGroupSpec] entries in
/// [zoneIds] into [BarZoneRun.group] runs; remaining items stay [BarZoneRun.single].
List<BarZoneRun> groupBarZoneRuns(
  List<String> zoneIds,
  List<BarCapsuleGroupSpec> groups,
) {
  if (zoneIds.isEmpty) return const <BarZoneRun>[];

  final groupByMember = <String, BarCapsuleGroupSpec>{};
  for (final group in groups) {
    if (!group.enabled || group.members.length < 2) continue;
    for (final member in group.members) {
      if (isBarPartGroupable(member)) {
        groupByMember.putIfAbsent(member, () => group);
      }
    }
  }

  if (groupByMember.isEmpty) {
    return List<BarZoneRun>.unmodifiable(<BarZoneRun>[
      for (final id in zoneIds) BarZoneRun.single(id),
    ]);
  }

  final runs = <BarZoneRun>[];
  var index = 0;
  while (index < zoneIds.length) {
    final id = zoneIds[index];
    final group = isBarPartGroupable(id) ? groupByMember[id] : null;
    if (group == null) {
      runs.add(BarZoneRun.single(id));
      index++;
      continue;
    }

    final memberSet = group.members.toSet();
    final runMembers = <String>[id];
    var scan = index + 1;
    while (scan < zoneIds.length &&
        isBarPartGroupable(zoneIds[scan]) &&
        memberSet.contains(zoneIds[scan]) &&
        groupByMember[zoneIds[scan]]?.id == group.id) {
      runMembers.add(zoneIds[scan]);
      scan++;
    }

    if (runMembers.length >= 2) {
      runs.add(
        BarZoneRun.group(
          group: group,
          members: List<String>.unmodifiable(runMembers),
        ),
      );
      index = scan;
    } else {
      runs.add(BarZoneRun.single(id));
      index++;
    }
  }
  return List<BarZoneRun>.unmodifiable(runs);
}

/// Removes [groupId] from [groups].
List<BarCapsuleGroupSpec> ungroupBarCapsuleGroup(
  List<BarCapsuleGroupSpec> groups,
  String groupId,
) => List<BarCapsuleGroupSpec>.unmodifiable(<BarCapsuleGroupSpec>[
  for (final g in groups)
    if (g.id != groupId) g,
]);

/// Inserts or replaces [group] by `group.id` in [groups].
List<BarCapsuleGroupSpec> upsertBarCapsuleGroup(
  List<BarCapsuleGroupSpec> groups,
  BarCapsuleGroupSpec group,
) {
  final norm = group.normalized();
  if (norm.id.isEmpty) return List<BarCapsuleGroupSpec>.unmodifiable(groups);
  final next = <BarCapsuleGroupSpec>[];
  var replaced = false;
  for (final g in groups) {
    if (g.id == norm.id) {
      next.add(norm);
      replaced = true;
    } else {
      next.add(g);
    }
  }
  if (!replaced) next.add(norm);
  return List<BarCapsuleGroupSpec>.unmodifiable(next);
}

/// Removes [partId] from all capsule groups, dropping groups that fall below
/// two members.
List<BarCapsuleGroupSpec> removeBarPartFromCapsuleGroups(
  List<BarCapsuleGroupSpec> groups,
  String partId,
) {
  final out = <BarCapsuleGroupSpec>[];
  for (final g in groups) {
    final remaining = <String>[
      for (final m in g.members)
        if (m != partId) m,
    ];
    if (remaining.length >= 2) {
      out.add(g.copyWith(members: remaining));
    }
  }
  return List<BarCapsuleGroupSpec>.unmodifiable(out);
}

/// Merges [sourceId] into [targetId] (either another part ID or an existing
/// [BarCapsuleGroupSpec.id]), keeping group members contiguous inside the
/// target zone.
({
  List<String> start,
  List<String> center,
  List<String> end,
  List<BarCapsuleGroupSpec> capsuleGroups,
  BarCapsuleGroupSpec? group,
})
mergeBarPartsIntoCapsuleGroup({
  required List<String> start,
  required List<String> center,
  required List<String> end,
  required List<BarCapsuleGroupSpec> capsuleGroups,
  required String sourceId,
  required String targetId,
  int? sourceZoneIndex,
  int? sourcePartIndex,
  String? newGroupId,
}) {
  final cleanSrc = sourceId.trim();
  final cleanTarget = targetId.trim();
  if (!isBarPartGroupable(cleanSrc) || cleanTarget.isEmpty) {
    return (
      start: List<String>.unmodifiable(start),
      center: List<String>.unmodifiable(center),
      end: List<String>.unmodifiable(end),
      capsuleGroups: List<BarCapsuleGroupSpec>.unmodifiable(capsuleGroups),
      group: null,
    );
  }

  BarCapsuleGroupSpec? existingById;
  for (final g in capsuleGroups) {
    if (g.id == cleanTarget) {
      existingById = g;
      break;
    }
  }

  final anchorId = existingById != null && existingById.members.isNotEmpty
      ? existingById.members.last
      : cleanTarget;

  if (cleanSrc == anchorId || !isBarPartGroupable(anchorId)) {
    return (
      start: List<String>.unmodifiable(start),
      center: List<String>.unmodifiable(center),
      end: List<String>.unmodifiable(end),
      capsuleGroups: List<BarCapsuleGroupSpec>.unmodifiable(capsuleGroups),
      group: null,
    );
  }

  final zones = <List<String>>[
    List<String>.of(start),
    List<String>.of(center),
    List<String>.of(end),
  ];

  var targetZone = -1;
  var targetIndex = -1;
  for (var z = 0; z < 3; z++) {
    final idx = zones[z].indexOf(anchorId);
    if (idx >= 0) {
      targetZone = z;
      targetIndex = idx;
      break;
    }
  }
  if (targetZone < 0 || targetIndex < 0) {
    return (
      start: List<String>.unmodifiable(start),
      center: List<String>.unmodifiable(center),
      end: List<String>.unmodifiable(end),
      capsuleGroups: List<BarCapsuleGroupSpec>.unmodifiable(capsuleGroups),
      group: null,
    );
  }

  // Remove source from its previous slot (if present in the bar).
  if (sourceZoneIndex != null &&
      sourceZoneIndex >= 0 &&
      sourceZoneIndex < 3 &&
      sourcePartIndex != null &&
      sourcePartIndex >= 0 &&
      sourcePartIndex < zones[sourceZoneIndex].length &&
      zones[sourceZoneIndex][sourcePartIndex] == cleanSrc) {
    zones[sourceZoneIndex].removeAt(sourcePartIndex);
  } else {
    for (final z in zones) {
      if (z.remove(cleanSrc)) break;
    }
  }

  // Locate target group (either matched by ID or containing anchorId).
  BarCapsuleGroupSpec? targetGroup = existingById;
  if (targetGroup == null) {
    for (final g in capsuleGroups) {
      if (g.members.contains(anchorId)) {
        targetGroup = g;
        break;
      }
    }
  }

  // Remove source from any other group before placing into targetGroup.
  final cleanedGroups = <BarCapsuleGroupSpec>[];
  for (final g in capsuleGroups) {
    if (targetGroup != null && g.id == targetGroup.id) {
      cleanedGroups.add(g);
      continue;
    }
    final rem = <String>[
      for (final m in g.members)
        if (m != cleanSrc) m,
    ];
    if (rem.length >= 2) {
      cleanedGroups.add(g.copyWith(members: rem));
    }
  }

  final BarCapsuleGroupSpec resultGroup;
  final List<BarCapsuleGroupSpec> nextGroups;
  final targetList = zones[targetZone];

  if (targetGroup != null) {
    final nextMembers = <String>[
      for (final m in targetGroup.members)
        if (m != cleanSrc) m,
      cleanSrc,
    ];
    resultGroup = targetGroup.copyWith(members: nextMembers, enabled: true);
    nextGroups = upsertBarCapsuleGroup(cleanedGroups, resultGroup);

    final memberSet = resultGroup.members.toSet();
    var lastIdx = targetList.lastIndexWhere(memberSet.contains);
    if (lastIdx < 0) {
      lastIdx = targetList.indexOf(anchorId);
    }
    final insertAt = lastIdx >= 0 ? lastIdx + 1 : targetList.length;
    targetList.insert(insertAt.clamp(0, targetList.length), cleanSrc);
  } else {
    final takenIds = <String>{for (final g in cleanedGroups) g.id};
    final baseId = (newGroupId != null && newGroupId.trim().isNotEmpty)
        ? newGroupId.trim()
        : 'capsule_${anchorId}_$cleanSrc';
    var candidateId = baseId;
    var suffix = 2;
    while (takenIds.contains(candidateId)) {
      candidateId = '${baseId}_$suffix';
      suffix++;
    }
    resultGroup = BarCapsuleGroupSpec(
      id: candidateId,
      members: <String>[anchorId, cleanSrc],
      enabled: true,
    ).normalized();
    nextGroups = upsertBarCapsuleGroup(cleanedGroups, resultGroup);

    final anchorIdx = targetList.indexOf(anchorId);
    final insertAt = anchorIdx >= 0 ? anchorIdx + 1 : targetList.length;
    targetList.insert(insertAt.clamp(0, targetList.length), cleanSrc);
  }

  return (
    start: List<String>.unmodifiable(zones[0]),
    center: List<String>.unmodifiable(zones[1]),
    end: List<String>.unmodifiable(zones[2]),
    capsuleGroups: nextGroups,
    group: resultGroup,
  );
}
