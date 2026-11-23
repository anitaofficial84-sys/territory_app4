/// The territory game layer (hex capture, XP, coins, kingdom) is switched off
/// for the fitness-first release. It is a plain (non-const) variable so the
/// existing game code keeps compiling and can be re-enabled later.
bool gameConceptEnabled = false;
