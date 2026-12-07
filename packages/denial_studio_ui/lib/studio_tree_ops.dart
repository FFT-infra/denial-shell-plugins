/// Pure-Dart component tree mutation and drag-and-drop helpers for Studio 2.0.
///
/// Kept free of Flutter imports so tree nesting, reordering, cycle prevention,
/// and non-container guards run directly under standalone `dart`.
library;

import 'package:denial_module_engine/mod_schema.dart';

/// Drop placement relative to a target node in the component tree.
enum ModTreeDropPosition { before, inside, after }

/// Flattened representation of one tree node for hierarchical list rendering.
class ModTreeFlatEntry {
  const ModTreeFlatEntry({
    required this.node,
    required this.depth,
    required this.parentId,
    required this.indexInParent,
    this.slotLabel,
  });

  final KitModNode node;
  final int depth;
  final String? parentId;
  final int indexInParent;
  final String? slotLabel;
}

/// Whether [kind] accepts child nodes when dropped `inside`.
bool canAcceptChildNode(KitModNodeKind kind) => kind.isContainer;

/// Returns `true` when [targetId] equals [ancestor.id] or lies anywhere inside
/// [ancestor]'s subtree (`children`, `popoverContent`, or `itemTemplate`).
bool isModNodeDescendant(KitModNode ancestor, String targetId) {
  if (ancestor.id == targetId) return true;
  for (final child in ancestor.children) {
    if (isModNodeDescendant(child, targetId)) return true;
  }
  if (ancestor.popoverContent != null &&
      isModNodeDescendant(ancestor.popoverContent!, targetId)) {
    return true;
  }
  if (ancestor.itemTemplate != null &&
      isModNodeDescendant(ancestor.itemTemplate!, targetId)) {
    return true;
  }
  return false;
}

/// Flattens [root] depth-first for tree editors and breadcrumb navigation.
List<ModTreeFlatEntry> flattenModTree(KitModNode root) {
  final out = <ModTreeFlatEntry>[];
  void walk(
    KitModNode node,
    int depth,
    String? parentId,
    int index,
    String? slotLabel,
  ) {
    out.add(
      ModTreeFlatEntry(
        node: node,
        depth: depth,
        parentId: parentId,
        indexInParent: index,
        slotLabel: slotLabel,
      ),
    );
    for (var i = 0; i < node.children.length; i++) {
      walk(node.children[i], depth + 1, node.id, i, null);
    }
    if (node.popoverContent != null) {
      walk(node.popoverContent!, depth + 1, node.id, -1, 'popover');
    }
    if (node.itemTemplate != null) {
      walk(node.itemTemplate!, depth + 1, node.id, -2, 'itemTemplate');
    }
  }

  walk(root, 0, null, 0, null);
  return List<ModTreeFlatEntry>.unmodifiable(out);
}

/// Moves an existing node (`draggedId`) to [position] (`before | inside | after`)
/// relative to [targetId], returning the updated root tree.
///
/// Returns [root] unchanged when:
/// - [draggedId] equals [targetId] or [root.id]
/// - either node does not exist
/// - [targetId] is a descendant of [draggedId] (cycle prevention)
/// - [position] is [ModTreeDropPosition.inside] and target cannot accept children
/// - [position] is `before`/`after` relative to [root.id]
KitModNode moveModNodeInTree(
  KitModNode root, {
  required String draggedId,
  required String targetId,
  required ModTreeDropPosition position,
}) {
  if (draggedId.isEmpty ||
      targetId.isEmpty ||
      draggedId == targetId ||
      draggedId == root.id) {
    return root;
  }
  final dragged = root.findById(draggedId);
  final target = root.findById(targetId);
  if (dragged == null || target == null) return root;
  if (isModNodeDescendant(dragged, targetId)) return root;

  if (position == ModTreeDropPosition.inside) {
    if (!canAcceptChildNode(target.kind)) return root;
    final pruned = root.removeById(draggedId);
    return _insertInside(pruned, targetId: targetId, child: dragged);
  }

  if (targetId == root.id) return root;
  final pruned = root.removeById(draggedId);
  final parent = _findParentOfChildInList(pruned, targetId);
  if (parent == null) return root;
  return _insertSiblingInParent(
    pruned,
    parentId: parent.id,
    targetId: targetId,
    newNode: dragged,
    after: position == ModTreeDropPosition.after,
  );
}

/// Inserts a brand-new [newNode] at [position] relative to [targetId].
KitModNode insertModNodeInTree(
  KitModNode root, {
  required KitModNode newNode,
  required String targetId,
  required ModTreeDropPosition position,
}) {
  if (newNode.id.isEmpty || targetId.isEmpty) return root;
  if (root.findById(newNode.id) != null) return root;
  final target = root.findById(targetId);
  if (target == null) return root;

  if (position == ModTreeDropPosition.inside) {
    if (!canAcceptChildNode(target.kind)) return root;
    return _insertInside(root, targetId: targetId, child: newNode);
  }

  if (targetId == root.id) return root;
  final parent = _findParentOfChildInList(root, targetId);
  if (parent == null) return root;
  return _insertSiblingInParent(
    root,
    parentId: parent.id,
    targetId: targetId,
    newNode: newNode,
    after: position == ModTreeDropPosition.after,
  );
}

KitModNode _insertInside(
  KitModNode root, {
  required String targetId,
  required KitModNode child,
}) {
  return root.replaceById(targetId, (parent) {
    if (parent.kind == KitModNodeKind.popover &&
        parent.popoverContent == null) {
      return parent.copyWith(popoverContent: child);
    }
    return parent.copyWith(
      children: List<KitModNode>.unmodifiable(<KitModNode>[
        ...parent.children,
        child,
      ]),
    );
  });
}

KitModNode _insertSiblingInParent(
  KitModNode root, {
  required String parentId,
  required String targetId,
  required KitModNode newNode,
  required bool after,
}) {
  return root.replaceById(parentId, (parent) {
    final idx = parent.children.indexWhere((c) => c.id == targetId);
    if (idx < 0) return parent;
    final next = List<KitModNode>.of(parent.children);
    next.insert(after ? idx + 1 : idx, newNode);
    return parent.copyWith(children: List<KitModNode>.unmodifiable(next));
  });
}

KitModNode? _findParentOfChildInList(KitModNode current, String childId) {
  for (final child in current.children) {
    if (child.id == childId) return current;
    final deeper = _findParentOfChildInList(child, childId);
    if (deeper != null) return deeper;
  }
  if (current.popoverContent != null) {
    final deeper = _findParentOfChildInList(current.popoverContent!, childId);
    if (deeper != null) return deeper;
  }
  if (current.itemTemplate != null) {
    final deeper = _findParentOfChildInList(current.itemTemplate!, childId);
    if (deeper != null) return deeper;
  }
  return null;
}
