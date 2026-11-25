/// True for the internal build, made with `--dart-define=INTERNAL_BUILD=true`.
///
/// The internal build has every level unlocked and never talks to the app
/// stores: no in-app purchases and no review prompts. Store builds leave the
/// flag unset.
const bool kInternalBuild = bool.fromEnvironment('INTERNAL_BUILD');
