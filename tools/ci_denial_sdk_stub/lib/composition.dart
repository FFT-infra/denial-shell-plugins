/// CI-only stub of `package:denial_sdk/composition.dart` for pure-Dart test
/// resolution when the Denial runtime SDK is not installed on the runner.
library;

/// Marks a library as a Denial plugin contribution library.
final class Plugin {
  const Plugin();
}

/// Allowed number of selected implementations for an [ExtensionPoint].
enum ContributionCardinality {
  exactlyOne,
  zeroOrOne,
  zeroOrMore,
}

/// Declares a public contract that plugins can implement.
final class ExtensionPoint {
  const ExtensionPoint({required this.cardinality});

  final ContributionCardinality cardinality;
}

/// Declares that a concrete class supplies [contract].
final class Provides {
  const Provides(this.contract);

  final Type contract;
}
